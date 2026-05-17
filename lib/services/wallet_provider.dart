// lib/services/wallet_provider.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../adapters/nano_adapter.dart';
import '../adapters/banano_adapter.dart';
import '../adapters/lightning_adapter.dart';
import '../adapters/vrsc_adapter.dart';
import '../adapters/coin_adapter.dart';
import '../models/account.dart';
import '../models/nft.dart';
import '../models/transaction.dart';
import 'wallet_service.dart';
import 'vrsc_service.dart';
import 'nft_service.dart';
import 'lightning_service.dart';
import 'lnd_auth_service.dart';
import 'bitcoin_service.dart';

enum WalletState { loading, noWallet, ready, error }

enum CoinSortOrder { byValue, alphabetical, lastUsed, manual }

class CoinState {
  final CoinAdapter adapter;
  final WalletService? service;
  Account? account;
  List<NanoTransaction> transactions;
  List<NaNft> nfts;
  bool nftsLoading;
  String? address;
  double fiatValue;
  DateTime? lastUsed;
  int lightningBalanceSats;

  CoinState({
    required this.adapter,
    this.service,
    this.account,
    this.transactions = const [],
    this.nfts = const [],
    this.nftsLoading = false,
    this.address,
    this.fiatValue = 0.0,
    this.lastUsed,
    this.lightningBalanceSats = 0,
  });
}

class WalletProvider extends ChangeNotifier {
  static const String _cmcApiKey = '4a313b309fde480583b3b238f0529d48';
  static const String _sortOrderKey = 'coin_sort_order';
  static const String _manualOrderKey = 'coin_manual_order';
  static const String _lastUsedKey = 'coin_last_used';
  static const String _nanswapArtUsernameKey = 'nanswap_art_username';
  static const String _nanswapArtEmailKey = 'nanswap_art_email';
  static const String _nanswapArtLoginTypeKey = 'nanswap_art_login_type';
  static const String _currencyKey = 'fiat_currency';
  static const String _activeCoinsKey = 'active_coins';

  WalletState state = WalletState.loading;
  String? errorMessage;
  bool isRefreshing = false;
  String? receiveStatus;
  String? lightningStatus;
  bool invoicePaid = false;
  bool lndAuthenticated = false;

  CoinSortOrder sortOrder = CoinSortOrder.byValue;
  String currentCurrency = 'USD';

  final Map<String, String> _currencySymbols = {
    'USD': '\$',
    'GBP': '£',
    'EUR': '€',
  };

  String get currentCurrencySymbol => _currencySymbols[currentCurrency] ?? '\$';

  String? nanswapArtUsername;
  String? nanswapArtEmail;
  String? nanswapArtLoginType;

  /// All coins currently active in the wallet, keyed by ticker.
  final Map<String, CoinState> _coins = {};

  /// The full catalogue of supported adapters — core coins always present.
  /// When adding EVM or other coins in future, add their adapters here.
  static List<CoinAdapter> get allSupportedAdapters => [
    NanoAdapter(),
    BananoAdapter(),
    LightningAdapter(),
    VrscAdapter(),
  ];

  final LightningService _satsService = LightningService.mainnet();

  List<String> _manualOrder = [];
  final Map<String, double> _prices = {};

  Timer? _invoicePoller;
  String? _pendingInvoiceRHash;
  String? _pollingTicker;

  String? get pendingInvoiceRHash => _pendingInvoiceRHash;
  bool get isPollingInvoice => _invoicePoller != null;

  WalletProvider() {
    _init();
  }

  // ---------------------------------------------------------------------------
  // Ordered coin list for UI
  // ---------------------------------------------------------------------------

  List<CoinState> get orderedCoins {
    final list = _coins.values.toList();
    switch (sortOrder) {
      case CoinSortOrder.byValue:
        list.sort((a, b) => b.fiatValue.compareTo(a.fiatValue));
      case CoinSortOrder.alphabetical:
        list.sort((a, b) => a.adapter.coinName.compareTo(b.adapter.coinName));
      case CoinSortOrder.lastUsed:
        list.sort((a, b) {
          if (a.lastUsed == null && b.lastUsed == null) return 0;
          if (a.lastUsed == null) return 1;
          if (b.lastUsed == null) return -1;
          return b.lastUsed!.compareTo(a.lastUsed!);
        });
      case CoinSortOrder.manual:
        list.sort((a, b) {
          final ai = _manualOrder.indexOf(a.adapter.ticker);
          final bi = _manualOrder.indexOf(b.adapter.ticker);
          final ai2 = ai == -1 ? 999 : ai;
          final bi2 = bi == -1 ? 999 : bi;
          return ai2.compareTo(bi2);
        });
    }
    return list;
  }

  CoinState? coinOrNull(String ticker) => _coins[ticker];
  CoinState coin(String ticker) => _coins[ticker]!;

  LightningService get lightningService => _satsService;
  bool get lightningRunning => _satsService.isRunning;

  /// Returns the Lightning service for the given ticker.
  /// Only SATS is supported — TSATS has been removed.
  LightningService lightningServiceFor(String ticker) => _satsService;

  // ---------------------------------------------------------------------------
  // Init
  // ---------------------------------------------------------------------------

  Future<void> _init() async {
    state = WalletState.loading;
    notifyListeners();

    await _loadPreferences();
    await _buildActiveCoins();

    if (_coins.isEmpty) {
      state = WalletState.noWallet;
      notifyListeners();
      return;
    }

    final authenticated = await LndAuthService.authenticate();
    lndAuthenticated = authenticated;
    if (!authenticated) {
      debugPrint('LND auth failed or skipped — Lightning will show zero');
    }
    notifyListeners();

    await _loadAllWallets();
    await _fetchPrices();
    state = WalletState.ready;
    notifyListeners();
  }

  /// Build _coins from whichever adapters have a seed in secure storage.
  Future<void> _buildActiveCoins() async {
    _coins.clear();
    final seenKeychains = <String>{};

    for (final adapter in allSupportedAdapters) {
      if (adapter is LightningAdapter) {
        // Lightning doesn't use a seed — it's always active if user has added it.
        final activeTickers = await _loadActiveTickers();
        if (activeTickers.contains('SATS')) {
          _coins['SATS'] = CoinState(adapter: adapter, service: null);
        }
        continue;
      }

      if (adapter is VrscAdapter) {
        final vrscSvc = VrscService();
        if (await vrscSvc.hasSeed() && await _isCoinActive('VRSC')) {
          _coins['VRSC'] = CoinState(adapter: adapter, service: null);
        }
        continue;
      }

      // For seed-based coins: check if their keychain has a seed.
      // Multiple coins sharing the same keychainId only need one check.
      final svc = WalletService(adapter);
      if (seenKeychains.contains(adapter.keychainId)) {
        // Keychain already confirmed — just add the coin.
        if (await _isCoinActive(adapter.ticker)) {
          _coins[adapter.ticker] = CoinState(adapter: adapter, service: svc);
        }
        continue;
      }

      if (await svc.hasSeed()) {
        seenKeychains.add(adapter.keychainId);
        if (await _isCoinActive(adapter.ticker)) {
          _coins[adapter.ticker] = CoinState(adapter: adapter, service: svc);
        }
      }
    }
  }

  Future<Set<String>> _loadActiveTickers() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_activeCoinsKey);
    if (list == null) {
      // First run with new system — default to XNO and BAN if their keychain exists.
      // SATS requires explicit opt-in since it needs LND.
      return {'XNO', 'BAN', 'SATS'};
    }
    return list.toSet();
  }

  Future<bool> _isCoinActive(String ticker) async {
    final active = await _loadActiveTickers();
    return active.contains(ticker);
  }

  Future<void> _saveActiveTickers() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_activeCoinsKey, _coins.keys.toList());
  }

  // ---------------------------------------------------------------------------
  // Add / remove coins
  // ---------------------------------------------------------------------------

  /// Add a coin to the wallet. For seed-based coins, provide the seed (hex or
  /// mnemonic). For Lightning (SATS), seed is ignored — LND manages its own keys.
  /// Returns the generated mnemonic for VRSC when no seed was provided, so the
  /// caller can display it to the user. Returns null for all other cases.
  Future<String?> addCoin(CoinAdapter adapter, {String? seed}) async {
    if (_coins.containsKey(adapter.ticker)) return null;

    if (adapter is LightningAdapter) {
      _coins[adapter.ticker] = CoinState(adapter: adapter, service: null);
      await _saveActiveTickers();
      await _loadBitcoinWallet();
      await _fetchPrices();
      notifyListeners();
      return null;
    }

    if (adapter is VrscAdapter) {
      final vrscSvc = VrscService();
      String? newMnemonic;
      if (seed != null && seed.trim().isNotEmpty) {
        await vrscSvc.importSeed(seed.trim());
      } else {
        newMnemonic = await vrscSvc.generateSeed();
      }
      final address = await vrscSvc.getAddress();
      _coins['VRSC'] = CoinState(
        adapter: adapter,
        service: null,
        address: address,
      );
      await _saveActiveTickers();
      await _fetchPrices();
      notifyListeners();
      return newMnemonic;
    }

    final svc = WalletService(adapter);

    if (seed != null && seed.trim().isNotEmpty) {
      await svc.importSeed(seed);
    } else {
      // Check if the keychain already has a seed (shared with another coin).
      if (!await svc.hasSeed()) {
        await svc.generateSeed();
      }
    }

    final address = await svc.getAddress();
    final account = address != null ? await svc.getAccountInfo(address) : null;
    final transactions = address != null ? await svc.getHistory(address) : <NanoTransaction>[];

    _coins[adapter.ticker] = CoinState(
      adapter: adapter,
      service: svc,
      address: address,
      account: account,
      transactions: transactions,
    );

    await _saveActiveTickers();
    await _fetchPrices();
    notifyListeners();
    return null;
  }

  /// Remove a coin from the wallet.
  /// If deleteSeed is true AND no other active coin shares the same keychain,
  /// the keychain seed is also deleted from secure storage.
  Future<void> removeCoin(String ticker, {bool deleteSeed = false}) async {
    final cs = _coins[ticker];
    if (cs == null) return;

    if (deleteSeed && cs.service != null) {
      // Only delete the keychain if no other active coin uses it.
      final keychainId = cs.adapter.keychainId;
      final otherUsesKeychain = _coins.values
          .where((c) => c.adapter.ticker != ticker)
          .any((c) => c.adapter.keychainId == keychainId);

      if (!otherUsesKeychain) {
        await cs.service!.deleteSeed();
      }
    }

    // VRSC has no WalletService — delete via VrscService directly
    if (deleteSeed && ticker == 'VRSC') {
      await VrscService().deleteSeed();
    }

    _coins.remove(ticker);
    _manualOrder.remove(ticker);
    await _saveActiveTickers();
    await _savePreferences();
    notifyListeners();
  }

  /// Export the seed for a given coin's keychain.
  /// Returns the 24-word mnemonic, or hex seed if mnemonic is unavailable.
  Future<String?> exportSeed(String ticker) async {
    if (ticker == 'SATS') {
      return await _satsService.getSeed();
    }
    if (ticker == 'VRSC') {
      return await VrscService().getMnemonic();
    }
    final cs = _coins[ticker];
    if (cs?.service == null) return null;
    return await cs!.service!.getMnemonic();
  }

  /// Save the 24-word Lightning seed phrase to secure storage.
  Future<void> saveLightningSeed(String words) async {
    await _satsService.saveSeed(words);
  }

  /// Retrieve the 24-word Lightning seed phrase from secure storage.
  Future<String?> getLightningSeed() async {
    return await _satsService.getSeed();
  }

  // ---------------------------------------------------------------------------
  // Load wallets
  // ---------------------------------------------------------------------------

  Future<void> _loadBitcoinWallet() async {
    if (!_coins.containsKey('SATS')) return;
    try {
      // Derive BTC address from the nano keychain mnemonic if available,
      // otherwise just show blank — Lightning manages its own keys via LND.
      final mnemonic = await getMnemonic();
      if (mnemonic != null) {
        final address = BitcoinService.deriveAddressFromMnemonic(mnemonic);
        _coins['SATS']!.address = address;
      }

      if (!lndAuthenticated) {
        debugPrint('Skipping Lightning balance load — not authenticated');
        return;
      }

      final sats = await _satsService.getBalanceSats();
      _coins['SATS']!.lightningBalanceSats = sats;
      final satsHistory = await _satsService.getInvoiceHistory();
      _coins['SATS']!.transactions = satsHistory;
      notifyListeners();
    } catch (e) {
      debugPrint('Lightning wallet load error: $e');
    }
  }

  Future<void> _loadAllWallets() async {
    for (final entry in _coins.entries) {
      final cs = entry.value;

      // VRSC uses VrscService directly (no WalletService)
      if (entry.key == 'VRSC') {
        try {
          final vrscSvc = VrscService();
          final address = await vrscSvc.getAddress();
          cs.address = address;
          if (address != null) {
            cs.account = Account(
              address: address,
              balance: await vrscSvc.getBalance(address),
              pending: await vrscSvc.getPendingBalance(address),
              blockCount: 0,
              representative: '',
              frontier: '',
              opened: true,
            );
            cs.transactions = await vrscSvc.getHistory(address);
          }
        } catch (e) {
          debugPrint('Error loading VRSC wallet: $e');
        }
        continue;
      }

      if (cs.service == null) continue;
      try {
        if (await cs.service!.hasSeed()) {
          final address = await cs.service!.getAddress();
          cs.address = address;
          if (address != null) {
            cs.account = await cs.service!.getAccountInfo(address);
            cs.transactions = await cs.service!.getHistory(address);
          }
        }
      } catch (e) {
        debugPrint('Error loading wallet for ${entry.key}: $e');
      }
    }
    await _loadBitcoinWallet();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Preferences
  // ---------------------------------------------------------------------------

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final sortStr = prefs.getString(_sortOrderKey);
    if (sortStr != null) {
      sortOrder = CoinSortOrder.values.firstWhere(
        (e) => e.name == sortStr,
        orElse: () => CoinSortOrder.byValue,
      );
    }
    final manualRaw = prefs.getStringList(_manualOrderKey);
    if (manualRaw != null) _manualOrder = manualRaw;

    final lastUsedRaw = prefs.getString(_lastUsedKey);
    if (lastUsedRaw != null) {
      final map = Map<String, dynamic>.from(jsonDecode(lastUsedRaw));
      for (final entry in map.entries) {
        if (_coins.containsKey(entry.key)) {
          _coins[entry.key]!.lastUsed = DateTime.parse(entry.value as String);
        }
      }
    }

    nanswapArtUsername = prefs.getString(_nanswapArtUsernameKey);
    nanswapArtEmail = prefs.getString(_nanswapArtEmailKey);
    nanswapArtLoginType = prefs.getString(_nanswapArtLoginTypeKey);
    currentCurrency = prefs.getString(_currencyKey) ?? 'USD';
  }

  Future<void> _savePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sortOrderKey, sortOrder.name);
    await prefs.setStringList(_manualOrderKey, _manualOrder);
    await prefs.setString(_currencyKey, currentCurrency);
  }

  Future<void> setCurrency(String currency) async {
    currentCurrency = currency;
    await _savePreferences();
    await _fetchPrices();
    notifyListeners();
  }

  Future<void> _saveLastUsed(String ticker) async {
    if (!_coins.containsKey(ticker)) return;
    _coins[ticker]!.lastUsed = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    final map = <String, String>{};
    for (final entry in _coins.entries) {
      if (entry.value.lastUsed != null) {
        map[entry.key] = entry.value.lastUsed!.toIso8601String();
      }
    }
    await prefs.setString(_lastUsedKey, jsonEncode(map));
  }

  // ---------------------------------------------------------------------------
  // Prices
  // ---------------------------------------------------------------------------

  Future<void> _fetchPrices() async {
    try {
      debugPrint('Fetching prices in $currentCurrency...');

      try {
        final response = await http.get(
          Uri.parse('https://pro-api.coinmarketcap.com/v1/cryptocurrency/quotes/latest?id=1567,4704,1,5765&convert=$currentCurrency'),
          headers: {'X-CMC_PRO_API_KEY': _cmcApiKey},
        ).timeout(const Duration(seconds: 5));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          _prices['XNO'] = data['data']['1567']['quote'][currentCurrency]['price']?.toDouble() ?? 0.0;
          _prices['BAN'] = data['data']['4704']['quote'][currentCurrency]['price']?.toDouble() ?? 0.0;
          _prices['BTC'] = data['data']['1']['quote'][currentCurrency]['price']?.toDouble() ?? 0.0;
          _prices['VRSC'] = data['data']['5765']?['quote'][currentCurrency]['price']?.toDouble() ?? 0.0;
          debugPrint('Prices from CMC ($currentCurrency): $_prices');
        }
      } catch (e) {
        debugPrint('CMC failed, trying fallback: $e');
      }

      if (_prices['XNO'] == null || _prices['XNO'] == 0.0) {
        final nanswapResp = await http.get(Uri.parse('https://api.nanswap.com/v1/prices'));
        if (nanswapResp.statusCode == 200) {
          final data = jsonDecode(nanswapResp.body);
          _prices['XNO'] = double.tryParse(data['XNO']?.toString() ?? '0') ?? 0.0;
          _prices['BAN'] = double.tryParse(data['BAN']?.toString() ?? '0') ?? 0.0;
        }
      }

      for (final ticker in ['XNO', 'BAN', 'VRSC']) {
        if (!_coins.containsKey(ticker)) continue;
        final cs = _coins[ticker]!;
        final price = _prices[ticker] ?? 0.0;
        final balanceRaw = cs.account?.balance ?? BigInt.zero;
        final formattedStr = cs.adapter.formatBalance(balanceRaw);
        final balanceDouble = double.tryParse(formattedStr.replaceAll(',', '')) ?? 0.0;
        cs.fiatValue = balanceDouble * price;
      }

      if (_coins.containsKey('SATS')) {
        final btcPrice = _prices['BTC'] ?? 0.0;
        final sats = _coins['SATS']!.lightningBalanceSats;
        _coins['SATS']!.fiatValue = (sats / 100000000.0) * btcPrice;
      }

      notifyListeners();
    } catch (e) {
      debugPrint('General price fetch error: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Refresh
  // ---------------------------------------------------------------------------

  Future<void> refresh({String? ticker}) async {
    isRefreshing = true;
    receiveStatus = null;
    notifyListeners();

    try {
      if (ticker == 'SATS') {
        if (!lndAuthenticated) {
          debugPrint('SATS refresh skipped — not authenticated');
        } else {
          try {
            final bal = await _satsService.getBalanceSats();
            _coins['SATS']!.lightningBalanceSats = bal;
            final history = await _satsService.getInvoiceHistory();
            _coins['SATS']!.transactions = history;
          } catch (e) {
            debugPrint('SATS refresh error: $e');
          }
          await _fetchPrices();
        }
      } else {
        final coinsToRefresh = ticker != null
            ? [_coins[ticker]].whereType<CoinState>().toList()
            : _coins.values.where((cs) => cs.service != null).toList();

        for (final cs in coinsToRefresh) {
          if (cs.address == null) continue;

          // VRSC uses VrscService directly
          if (cs.adapter is VrscAdapter) {
            try {
              final vrscSvc = VrscService();
              cs.account = Account(
                address: cs.address!,
                balance: await vrscSvc.getBalance(cs.address!),
                pending: await vrscSvc.getPendingBalance(cs.address!),
                blockCount: 0,
                representative: '',
                frontier: '',
                opened: true,
              );
              cs.transactions = await vrscSvc.getHistory(cs.address!);
              notifyListeners();
            } catch (e) {
              debugPrint('VRSC refresh error: $e');
            }
            continue;
          }

          try {
            cs.account = await cs.service!.getAccountInfo(cs.address!);
            cs.transactions = await cs.service!.getHistory(cs.address!);

            final BigInt pendingRaw = cs.account?.pending ?? BigInt.zero;
            notifyListeners();

            if (pendingRaw > BigInt.zero) {
              final pendingFormatted = cs.adapter.formatBalance(pendingRaw);
              receiveStatus = 'Receiving $pendingFormatted ${cs.adapter.ticker}...';
              notifyListeners();

              await cs.service!.receivePending(cs.address!);

              cs.account = await cs.service!.getAccountInfo(cs.address!);
              cs.transactions = await cs.service!.getHistory(cs.address!);
            }
          } catch (e) {
            receiveStatus = 'Acceptance failed: $e';
            notifyListeners();
            await Future.delayed(const Duration(seconds: 3));
          } finally {
            receiveStatus = null;
          }
        }

        if (ticker == null) {
          await _loadBitcoinWallet();
        }

        await _fetchPrices();
      }

      errorMessage = null;
    } catch (e) {
      errorMessage = 'Failed to refresh: $e';
    } finally {
      isRefreshing = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Invoice polling
  // ---------------------------------------------------------------------------

  void startInvoicePolling(String rHashHex, {String ticker = 'SATS'}) {
    cancelInvoicePolling();
    _pendingInvoiceRHash = rHashHex;
    _pollingTicker = ticker;
    invoicePaid = false;
    lightningStatus = 'Waiting for payment...';
    notifyListeners();

    _invoicePoller = Timer.periodic(const Duration(seconds: 5), (_) async {
      try {
        final paid = await _satsService.isInvoicePaid(rHashHex);
        if (paid) {
          _invoicePoller?.cancel();
          _invoicePoller = null;
          _pendingInvoiceRHash = null;
          _pollingTicker = null;

          invoicePaid = true;
          lightningStatus = 'Payment received!';
          notifyListeners();

          try {
            final bal = await _satsService.getBalanceSats();
            _coins['SATS']!.lightningBalanceSats = bal;
            final history = await _satsService.getInvoiceHistory();
            _coins['SATS']!.transactions = history;
            await _fetchPrices();
            notifyListeners();
          } catch (e) {
            debugPrint('Post-payment balance refresh error: $e');
          }

          await Future.delayed(const Duration(seconds: 4));
          lightningStatus = null;
          notifyListeners();
        }
      } catch (e) {
        debugPrint('Invoice poll error: $e');
      }
    });
  }

  void cancelInvoicePolling() {
    _invoicePoller?.cancel();
    _invoicePoller = null;
    _pendingInvoiceRHash = null;
    _pollingTicker = null;
    invoicePaid = false;
  }

  // ---------------------------------------------------------------------------
  // NFTs
  // ---------------------------------------------------------------------------

  Future<void> loadNfts(String ticker) async {
    final cs = _coins[ticker];
    if (cs == null || cs.address == null) return;
    if (cs.adapter.nftApiBase.isEmpty) return;

    cs.nftsLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      final nftService = NftService(cs.adapter);
      cs.nfts = await nftService.fetchCollection(
        cs.address!,
        nanswapUsername: nanswapArtUsername,
      );
    } catch (e) {
      errorMessage = 'Failed to load NFTs: $e';
    } finally {
      cs.nftsLoading = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Nanswap Art profile
  // ---------------------------------------------------------------------------

  Future<void> setNanswapArtUsername(String? value) async {
    await setNanswapArtAccount(value, nanswapArtLoginType, nanswapArtEmail);
  }

  Future<void> setNanswapArtAccount(String? username, String? loginType, String? email) async {
    final prefs = await SharedPreferences.getInstance();
    if (username == null || username.trim().isEmpty) {
      await prefs.remove(_nanswapArtUsernameKey);
      await prefs.remove(_nanswapArtEmailKey);
      await prefs.remove(_nanswapArtLoginTypeKey);
      nanswapArtUsername = null;
      nanswapArtEmail = null;
      nanswapArtLoginType = null;
    } else {
      await prefs.setString(_nanswapArtUsernameKey, username.trim());
      nanswapArtUsername = username.trim();
      if (email != null && email.trim().isNotEmpty) {
        await prefs.setString(_nanswapArtEmailKey, email.trim());
        nanswapArtEmail = email.trim();
      }
      if (loginType != null) {
        await prefs.setString(_nanswapArtLoginTypeKey, loginType);
        nanswapArtLoginType = loginType;
      }
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Seed management (simplified — keychain model handles sharing automatically)
  // ---------------------------------------------------------------------------

  /// Returns the mnemonic for the nano keychain (used by XNO and BAN).
  Future<String?> getMnemonic() async {
    final cs = _coins['XNO'] ?? _coins['BAN'];
    return await cs?.service?.getMnemonic();
  }

  Future<String> generateNewSeed() async {
    // Generate for the nano keychain — XNO and BAN share it automatically
    // via the same keychainId, so only one generateSeed call is needed.
    final xnoSvc = WalletService(NanoAdapter());
    final mnemonic = await xnoSvc.generateSeed();
    await _buildActiveCoins();
    await _loadAllWallets();
    await _fetchPrices();
    state = WalletState.ready;
    notifyListeners();
    return mnemonic;
  }

  Future<void> importSeed(String input) async {
    // Import to the nano keychain — covers XNO and BAN automatically.
    final xnoSvc = WalletService(NanoAdapter());
    await xnoSvc.importSeed(input);
    await _buildActiveCoins();
    await _loadAllWallets();
    await _fetchPrices();
    state = WalletState.ready;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Send
  // ---------------------------------------------------------------------------

  Future<String> send({
    required String ticker,
    required String toAddress,
    required double amount,
  }) async {
    if (ticker == 'SATS') {
      final String preimage;
      if (toAddress.toLowerCase().startsWith('lnbc')) {
        preimage = await _satsService.sendPayment(toAddress);
      } else {
        if (amount <= 0) throw Exception('Enter an amount to keysend');
        preimage = await _satsService.keysend(toAddress, amount.toInt());
      }
      await refreshBalance('SATS');
      return preimage;
    }

    final cs = _coins[ticker];
    if (cs == null || cs.address == null) throw Exception('No wallet loaded');

    final amountRaw = cs.adapter.toRaw(amount);
    final hash = await cs.service!.send(
      fromAddress: cs.address!,
      toAddress: toAddress,
      amountRaw: amountRaw,
    );
    await _saveLastUsed(ticker);
    await refresh(ticker: ticker);
    return hash;
  }

  // ---------------------------------------------------------------------------
  // Balance / format helpers
  // ---------------------------------------------------------------------------

  Future<void> deleteWallet() async {
    cancelInvoicePolling();
    for (final cs in _coins.values) {
      if (cs.service != null) await cs.service!.deleteSeed();
      cs.account = null;
      cs.transactions = [];
      cs.nfts = [];
      cs.address = null;
      cs.fiatValue = 0.0;
      cs.lightningBalanceSats = 0;
    }
    _coins.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeCoinsKey);
    state = WalletState.noWallet;
    notifyListeners();
  }

  Future<void> setSortOrder(CoinSortOrder order) async {
    sortOrder = order;
    await _savePreferences();
    notifyListeners();
  }

  Future<void> setManualOrder(List<String> tickers) async {
    _manualOrder = tickers;
    await _savePreferences();
    notifyListeners();
  }

  String formatBalance(String ticker, BigInt? raw) {
    if (ticker == 'SATS') {
      final sats = _coins[ticker]?.lightningBalanceSats ?? 0;
      return sats.toString();
    }

    final cs = _coins[ticker];
    if (cs == null || cs.account == null) return '0.00';

    final balance = cs.account!.balance;
    if (balance == BigInt.zero) return '0.00';
    return cs.adapter.formatBalance(balance);
  }

  String formatLightningSats({String ticker = 'SATS'}) {
    final sats = _coins[ticker]?.lightningBalanceSats ?? 0;
    return sats == 1 ? '1 sat' : '$sats sats';
  }

  int lightningSatsFor(String ticker) {
    return _coins[ticker]?.lightningBalanceSats ?? 0;
  }

  Future<void> refreshBalance(String ticker) async {
    if (ticker != 'SATS') return;
    if (!lndAuthenticated) return;
    try {
      final bal = await _satsService.getBalanceSats();
      _coins['SATS']!.lightningBalanceSats = bal;
      final history = await _satsService.getInvoiceHistory();
      _coins['SATS']!.transactions = history;
      await _fetchPrices();
      notifyListeners();
    } catch (e) {
      debugPrint('refreshBalance error for $ticker: $e');
    }
  }

  double? getPrice(String ticker) => _prices[ticker];

  String formatFiatValue(String ticker) {
    final cs = _coins[ticker];
    if (cs == null) return '';

    final priceKey = (ticker == 'SATS') ? 'BTC' : ticker;
    if (!_prices.containsKey(priceKey)) return '';

    final symbol = _currencySymbols[currentCurrency] ?? '\$';
    if (cs.fiatValue == 0) return '${symbol}0.00';

    if (cs.fiatValue < 0.01) {
      return '$symbol${cs.fiatValue.toStringAsFixed(4)}';
    }
    return '$symbol${cs.fiatValue.toStringAsFixed(2)}';
  }

  @override
  void dispose() {
    cancelInvoicePolling();
    super.dispose();
  }
}
