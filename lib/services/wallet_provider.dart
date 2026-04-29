// lib/services/wallet_provider.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../adapters/nano_adapter.dart';
import '../adapters/banano_adapter.dart';
import '../adapters/lightning_adapter.dart';
import '../adapters/coin_adapter.dart';
import '../models/account.dart';
import '../models/nft.dart';
import '../models/transaction.dart';
import 'wallet_service.dart';
import 'nft_service.dart';
import 'lightning_service.dart';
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
  static const String _currencyKey = 'fiat_currency';

  WalletState state = WalletState.loading;
  String? errorMessage;
  bool isRefreshing = false;
  String? receiveStatus;
  String? lightningStatus;

  CoinSortOrder sortOrder = CoinSortOrder.byValue;
  String currentCurrency = 'USD';

  final Map<String, String> _currencySymbols = {
    'USD': '\$',
    'GBP': '£',
    'EUR': '€',
  };

  String get currentCurrencySymbol => _currencySymbols[currentCurrency] ?? '\$';

  /// Nanswap Art profile username (e.g. nans-svy). Required for reliable NaNFT API results.
  String? nanswapArtUsername;

  late final Map<String, CoinState> _coins;
  final LightningService _lightningService = LightningService();
  List<String> _manualOrder = ['XNO', 'BAN', 'SATS'];
  final Map<String, double> _prices = {};

  // --- Invoice polling state ---
  Timer? _invoicePoller;
  String? _pendingInvoiceRHash; // hex string from addinvoice response

  /// The r_hash of the invoice currently being waited on (hex).
  String? get pendingInvoiceRHash => _pendingInvoiceRHash;

  /// True when we are actively polling for an invoice payment.
  bool get isPollingInvoice => _invoicePoller != null;

  WalletProvider() {
    _coins = {
      'XNO': CoinState(
        adapter: NanoAdapter(),
        service: WalletService(NanoAdapter()),
      ),
      'BAN': CoinState(
        adapter: BananoAdapter(),
        service: WalletService(BananoAdapter()),
      ),
      'SATS': CoinState(
        adapter: LightningAdapter(),
        service: null,
      ),
    };
    _init();
  }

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
          return ai.compareTo(bi);
        });
    }
    return list;
  }

  CoinState coin(String ticker) => _coins[ticker]!;
  LightningService get lightningService => _lightningService;
  bool get lightningRunning => _lightningService.isRunning;

  Future<void> _init() async {
    state = WalletState.loading;
    notifyListeners();

    await _loadPreferences();

    bool anyHasSeed = false;
    for (final cs in _coins.values) {
      if (cs.service != null && await cs.service!.hasSeed()) {
        anyHasSeed = true;
        break;
      }
    }

    if (!anyHasSeed) {
      state = WalletState.noWallet;
      notifyListeners();
      return;
    }

    await _loadAllWallets();
    await _fetchPrices();
    state = WalletState.ready;
    notifyListeners();
  }

  /// Loads the Lightning wallet balance from LND REST API.
  /// The on-chain Taproot address is still derived for display purposes
  /// but the balance shown is the LND Lightning channel balance.
  Future<void> _loadBitcoinWallet() async {
    try {
      final mnemonic = await getMnemonic();
      if (mnemonic == null) return;

      // Derive on-chain address for display only
      final address = BitcoinService.deriveAddressFromMnemonic(mnemonic);
      _coins['SATS']!.address = address;
      notifyListeners();

      // Balance comes from LND Lightning channel, not on-chain
      final sats = await _lightningService.getBalanceSats();
      _coins['SATS']!.lightningBalanceSats = sats;
      notifyListeners();

      // Load settled invoice history for transaction list
      final history = await _lightningService.getInvoiceHistory();
      _coins['SATS']!.transactions = history;
      notifyListeners();
    } catch (e) {
      debugPrint('Lightning wallet load error: $e');
    }
  }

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
          _coins[entry.key]!.lastUsed = DateTime.parse(entry.value);
        }
      }
    }

    nanswapArtUsername = prefs.getString(_nanswapArtUsernameKey);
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

  Future<void> _loadAllWallets() async {
    // Load XNO and BAN
    for (final entry in _coins.entries) {
      final cs = entry.value;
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

    // Load Bitcoin (on-chain) separately
    await _loadBitcoinWallet();

    notifyListeners();
  }

  Future<void> _fetchPrices() async {
    try {
      debugPrint('Fetching prices in $currentCurrency...');

      // Try CoinMarketCap first
      try {
        final response = await http.get(
          Uri.parse('https://pro-api.coinmarketcap.com/v1/cryptocurrency/quotes/latest?id=1567,4704,1&convert=$currentCurrency'),
          headers: {'X-CMC_PRO_API_KEY': _cmcApiKey},
        ).timeout(const Duration(seconds: 5));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          _prices['XNO'] = data['data']['1567']['quote'][currentCurrency]['price']?.toDouble() ?? 0.0;
          _prices['BAN'] = data['data']['4704']['quote'][currentCurrency]['price']?.toDouble() ?? 0.0;
          _prices['BTC'] = data['data']['1']['quote'][currentCurrency]['price']?.toDouble() ?? 0.0;
          debugPrint('Prices from CMC ($currentCurrency): $_prices');
        }
      } catch (e) {
        debugPrint('CMC failed, trying fallback: $e');
      }

      // Fallback for Nano/Banano if CMC failed
      if (_prices['XNO'] == null || _prices['XNO'] == 0.0) {
        final nanswapResp = await http.get(Uri.parse('https://api.nanswap.com/v1/prices'));
        if (nanswapResp.statusCode == 200) {
          final data = jsonDecode(nanswapResp.body);
          _prices['XNO'] = double.tryParse(data['XNO']?.toString() ?? '0') ?? 0.0;
          _prices['BAN'] = double.tryParse(data['BAN']?.toString() ?? '0') ?? 0.0;
        }
      }

      // Update fiat values for XNO and BAN
      for (final ticker in ['XNO', 'BAN']) {
        final cs = _coins[ticker]!;
        final price = _prices[ticker] ?? 0.0;
        final balanceRaw = cs.account?.balance ?? BigInt.zero;
        final formattedStr = cs.adapter.formatBalance(balanceRaw);
        final balanceDouble = double.tryParse(formattedStr.replaceAll(',', '')) ?? 0.0;
        cs.fiatValue = balanceDouble * price;
      }

      // Update SATS fiat value
      final btcPrice = _prices['BTC'] ?? 0.0;
      final sats = _coins['SATS']!.lightningBalanceSats;
      _coins['SATS']!.fiatValue = (sats / 100000000.0) * btcPrice;

      notifyListeners();
    } catch (e) {
      debugPrint('General price fetch error: $e');
    }
  }

  Future<void> refresh({String? ticker}) async {
    isRefreshing = true;
    receiveStatus = null;
    notifyListeners();

    try {
      if (ticker == 'SATS') {
        // Refresh Lightning channel balance from LND
        final sats = await _lightningService.getBalanceSats();
        _coins['SATS']!.lightningBalanceSats = sats;
        // Refresh invoice history
        final history = await _lightningService.getInvoiceHistory();
        _coins['SATS']!.transactions = history;
        await _fetchPrices();
      } else {
        final coinsToRefresh = ticker != null
            ? [_coins[ticker]!]
            : _coins.values.where((cs) => cs.service != null).toList();

        for (final cs in coinsToRefresh) {
          if (cs.address == null) continue;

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

        // If refreshing all coins, also refresh Lightning balance from LND
        if (ticker == null) {
          final sats = await _lightningService.getBalanceSats();
          _coins['SATS']!.lightningBalanceSats = sats;
          final history = await _lightningService.getInvoiceHistory();
          _coins['SATS']!.transactions = history;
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

  /// Start polling LND every 5 seconds to detect when [rHashHex] is paid.
  /// Automatically stops and refreshes the SATS balance when SETTLED.
  /// Call [cancelInvoicePolling] if the user navigates away before payment.
  void startInvoicePolling(String rHashHex) {
    cancelInvoicePolling(); // cancel any existing poller first
    _pendingInvoiceRHash = rHashHex;
    lightningStatus = 'Waiting for payment...';
    notifyListeners();

    _invoicePoller = Timer.periodic(const Duration(seconds: 5), (_) async {
      try {
        final paid = await _lightningService.isInvoicePaid(rHashHex);
        if (paid) {
          cancelInvoicePolling();
          lightningStatus = 'Payment received!';
          notifyListeners();

          // Refresh balance and history so UI updates immediately
          final sats = await _lightningService.getBalanceSats();
          _coins['SATS']!.lightningBalanceSats = sats;
          final history = await _lightningService.getInvoiceHistory();
          _coins['SATS']!.transactions = history;
          await _fetchPrices();

          // Clear the success message after 4 seconds
          await Future.delayed(const Duration(seconds: 4));
          lightningStatus = null;
          notifyListeners();
        }
      } catch (e) {
        debugPrint('Invoice poll error: $e');
        // Don't cancel on transient errors — keep polling
      }
    });
  }

  /// Stop polling. Call this when the receive screen is closed or disposed.
  void cancelInvoicePolling() {
    _invoicePoller?.cancel();
    _invoicePoller = null;
    _pendingInvoiceRHash = null;
  }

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

  Future<void> setNanswapArtUsername(String? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null || value.trim().isEmpty) {
      await prefs.remove(_nanswapArtUsernameKey);
      nanswapArtUsername = null;
    } else {
      final t = value.trim();
      await prefs.setString(_nanswapArtUsernameKey, t);
      nanswapArtUsername = t;
    }
    notifyListeners();
  }

  Future<String?> getMnemonic() async {
    return _coins['XNO']!.service!.getMnemonic();
  }

  Future<String> send({
    required String ticker,
    required String toAddress,
    required double amount,
  }) async {
    if (ticker == 'SATS') {
      throw Exception('On-chain Bitcoin sending not yet implemented.');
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

  Future<String> generateNewSeed() async {
    final mnemonic = await _coins['XNO']!.service!.generateSeed();
    final seed = await _coins['XNO']!.service!.getSeed();
    if (seed != null) {
      await _coins['BAN']!.service!.importSeed(seed);
    }
    await _loadAllWallets();
    await _fetchPrices();
    state = WalletState.ready;
    notifyListeners();
    return mnemonic;
  }

  Future<void> importSeed(String input) async {
    await _coins['XNO']!.service!.importSeed(input);
    final seed = await _coins['XNO']!.service!.getSeed();
    if (seed != null) {
      await _coins['BAN']!.service!.importSeed(seed);
    }
    await _loadAllWallets();
    await _fetchPrices();
    state = WalletState.ready;
    notifyListeners();
  }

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
      final sats = _coins['SATS']!.lightningBalanceSats;
      return sats.toString();
    }

    final cs = _coins[ticker];
    if (cs == null || cs.account == null) return '0.000000';

    final balance = cs.account!.balance;
    if (balance == BigInt.zero) return '0.000000';
    return cs.adapter.formatBalance(balance);
  }

  String formatLightningSats() {
    final sats = _coins['SATS']!.lightningBalanceSats;
    return sats == 1 ? '1 sat' : '$sats sats';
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
