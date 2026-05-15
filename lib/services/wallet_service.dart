// lib/services/wallet_service.dart
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:nanodart/nanodart.dart';
import 'package:pointycastle/digests/blake2b.dart';
import '../adapters/coin_adapter.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import 'work_generator.dart';

// NOTE: bip39_plus is intentionally NOT imported here.
// Nano/Banano mnemonics use a different wordlist and scheme from BIP39 PBKDF2.
// All mnemonic operations use NanoMnemomics from nanodart (note: the library
// really is spelled "Mnemomics"), compatible with Natrium and Kalium.

class WalletService {
  final CoinAdapter adapter;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  static const String _b32Alphabet = '13456789abcdefghijkmnopqrstuwxyz';

  // Storage key is per-keychain, not per-coin.
  // XNO and BAN both use 'keychain_nano'; a future ETH coin would use 'keychain_evm'.
  String get _seedKey => 'keychain_${adapter.keychainId}';

  WalletService(this.adapter);

  // ─── Address decoding (handles ban_, nano_, xrb_ prefixes) ───────────────
  //
  // NanoAccounts.extractPublicKey in nanodart crashes on ban_ addresses.
  // This replaces it for all address-to-pubkey conversions in this file.
  String _extractPublicKey(String address) {
    final underscoreIndex = address.indexOf('_');
    if (underscoreIndex == -1) throw Exception('Invalid address: $address');
    final encoded = address.substring(underscoreIndex + 1);
    if (encoded.length < 52) throw Exception('Address too short: $address');
    final keyEncoded = encoded.substring(0, 52);

    final StringBuffer bits = StringBuffer();
    for (int i = 0; i < keyEncoded.length; i++) {
      final int index = _b32Alphabet.indexOf(keyEncoded[i]);
      if (index == -1) throw Exception('Invalid char in address: ${keyEncoded[i]}');
      bits.write(index.toRadixString(2).padLeft(5, '0'));
    }

    // 52*5=260 bits, skip first 4 padding bits → 256 bits = 32 bytes
    final String keyBits = bits.toString().substring(4);
    final StringBuffer hexStr = StringBuffer();
    for (int i = 0; i < 256; i += 8) {
      final int byte = int.parse(keyBits.substring(i, i + 8), radix: 2);
      hexStr.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return hexStr.toString().toUpperCase();
  }

  // ─── Block hash (bypasses nanodart's ban_-broken computeStateHash) ────────
  String _computeStateHash({
    required String accountPublicKey,
    required String previousHash,
    required String representativePublicKey,
    required BigInt balance,
    required String link,
  }) {
    Uint8List h(String hex) {
      hex = hex.padLeft(64, '0');
      final result = Uint8List(hex.length ~/ 2);
      for (int i = 0; i < result.length; i++) {
        result[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
      }
      return result;
    }

    final Uint8List preamble = Uint8List(32)..[31] = 6;
    final Uint8List balanceBytes = Uint8List(16);
    final String balHex = balance.toRadixString(16).padLeft(32, '0');
    for (int i = 0; i < 16; i++) {
      balanceBytes[i] = int.parse(balHex.substring(i * 2, i * 2 + 2), radix: 16);
    }

    final Blake2bDigest digest = Blake2bDigest(digestSize: 32);
    for (final chunk in [preamble, h(accountPublicKey), h(previousHash), h(representativePublicKey), balanceBytes, h(link)]) {
      digest.update(chunk, 0, chunk.length);
    }
    final Uint8List out = Uint8List(32);
    digest.doFinal(out, 0);
    return out.map((b) => b.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
  }

  // ─── Seed management ─────────────────────────────────────────────────────

  Future<String> generateSeed() async {
    final seed = NanoSeeds.generateSeed();
    await _storage.write(key: _seedKey, value: seed);
    return NanoMnemomics.seedToMnemonic(seed).join(' ');
  }

  Future<void> importSeed(String input) async {
    input = input.trim().toLowerCase();
    String hexSeed;
    final words = input.split(RegExp(r'\s+'));
    if (words.length == 24) {
      try {
        hexSeed = NanoMnemomics.mnemonicListToSeed(words).toUpperCase();
      } catch (e) {
        throw Exception('Invalid Nano/Banano mnemonic: $e');
      }
    } else {
      hexSeed = input.toUpperCase();
      if (hexSeed.length != 64) throw Exception('Seed must be 64 characters');
      if (!RegExp(r'^[0-9A-F]+$').hasMatch(hexSeed)) throw Exception('Seed must be hex');
    }
    await _storage.write(key: _seedKey, value: hexSeed);
  }

  Future<String?> getSeed() async => await _storage.read(key: _seedKey);

  Future<String?> getMnemonic() async {
    final seed = await getSeed();
    if (seed == null) return null;
    return NanoMnemomics.seedToMnemonic(seed).join(' ');
  }

  Future<bool> hasSeed() async {
    final seed = await getSeed();
    return seed != null && seed.isNotEmpty;
  }

  Future<void> deleteSeed() async => await _storage.delete(key: _seedKey);

  // ─── Key + address derivation ─────────────────────────────────────────────

  String derivePrivateKey(String seed, int index) => NanoKeys.seedToPrivate(seed, index);
  String derivePublicKey(String privateKey) => NanoKeys.createPublicKey(privateKey);

  Future<String?> getAddress() async {
    final seed = await getSeed();
    if (seed == null) return null;
    final privateKey = NanoKeys.seedToPrivate(seed, 0);
    final publicKey = NanoKeys.createPublicKey(privateKey);
    return NanoAccounts.createAccount(adapter.accountType, publicKey);
  }

  Future<void> debugPrintDerivation() async {
    final seed = await getSeed();
    if (seed == null) { print('DEBUG: No seed stored'); return; }
    final privateKey = NanoKeys.seedToPrivate(seed, 0);
    final publicKey = NanoKeys.createPublicKey(privateKey);
    final address = NanoAccounts.createAccount(adapter.accountType, publicKey);
    print('=== DERIVATION DEBUG ===');
    print('Seed:        $seed');
    print('Private key: $privateKey');
    print('Public key:  $publicKey');
    print('Address:     $address');
    print('========================');
  }

  // ─── RPC calls ────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _rpc(Map<String, dynamic> body) async {
    try {
      print('RPC Request: ${jsonEncode(body)}');
      final response = await http.post(
        Uri.parse(adapter.rpcUrl),
        headers: adapter.rpcHeaders,
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 429) throw Exception('rate_limited');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        print('RPC Response: ${response.body}');
        return decoded;
      }
      throw Exception('RPC error ${response.statusCode}: ${response.body}');
    } catch (e) {
      print('Primary RPC failed: $e. Trying fallback...');
      final response = await http.post(
        Uri.parse(adapter.fallbackRpcUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception('Fallback RPC error ${response.statusCode}: ${response.body}');
      }
      final decoded = jsonDecode(response.body);
      print('Fallback RPC Response: ${response.body}');
      return decoded;
    }
  }

  // ─── Account info ─────────────────────────────────────────────────────────

  Future<Account> getAccountInfo(String address) async {
    try {
      final infoData = await _rpc({
        'action': 'account_info',
        'account': address,
        'representative': 'true',
        'include_confirmed': 'true',
      });
      final balanceData = await _rpc({
        'action': 'account_balance',
        'account': address,
      });
      print('Balance Data for $address: $balanceData');

      final BigInt balance = BigInt.tryParse(balanceData['balance']?.toString() ?? '0') ?? BigInt.zero;
      final BigInt pending = BigInt.tryParse(
        (balanceData['pending'] ?? balanceData['receivable'] ?? '0').toString()
      ) ?? BigInt.zero;

      if (infoData.containsKey('error')) {
        return Account(address: address, balance: balance, pending: pending,
            blockCount: 0, representative: '', frontier: '', opened: false);
      }
      return Account(
        address: address,
        balance: balance,
        pending: pending,
        blockCount: int.tryParse(infoData['block_count']?.toString() ?? '0') ?? 0,
        representative: infoData['representative']?.toString() ?? '',
        frontier: infoData['frontier']?.toString() ?? '',
        opened: true,
      );
    } catch (e) {
      print('getAccountInfo error: $e');
      return Account(address: address, balance: BigInt.zero, pending: BigInt.zero,
          blockCount: 0, representative: '', frontier: '', opened: false);
    }
  }

  Future<List<NanoTransaction>> getHistory(String address) async {
    try {
      final data = await _rpc({
        'action': 'account_history',
        'account': address,
        'count': '20',
      });
      final List history = data['history'] ?? [];
      return history.map((tx) => NanoTransaction(
        hash: tx['hash']?.toString() ?? '',
        type: tx['type']?.toString() ?? '',
        account: tx['account']?.toString() ?? '',
        amount: BigInt.tryParse(tx['amount']?.toString() ?? '0') ?? BigInt.zero,
        localTimestamp: int.tryParse(tx['local_timestamp']?.toString() ?? '0') ?? 0,
        confirmed: tx['confirmed']?.toString() == 'true',
      )).toList();
    } catch (e) {
      print('getHistory error: $e');
      return [];
    }
  }

  // ─── Work generation ──────────────────────────────────────────────────────

  Future<String> generateWork(String hash, {bool isReceive = false, bool isOpen = false}) async {
    final BigInt threshold = isReceive
        ? adapter.receiveThreshold
        : adapter.sendThreshold;
    final String thresholdHex = threshold.toRadixString(16).padLeft(16, '0');

    print('--- WORK GENERATION ---');
    print('Action: ${isReceive ? (isOpen ? "OPEN" : "RECEIVE") : "SEND"}');
    print('Hash (work source): $hash');
    print('Threshold: $thresholdHex');

    // Remote work servers — Nano only. Banano goes straight to local PoW
    // since public Banano work servers are unreliable or rate-limited.
    final List<Map<String, dynamic>> workServers =
      adapter.accountType == NanoAccountType.BANANO
        ? []  // No remote servers — local PoW is fast enough on device
        : [
            {'url': 'https://rpc.nano.to', 'headers': <String, String>{'Content-Type': 'application/json'}},
            {'url': 'https://natriumapi.appditto.com/proxy', 'headers': <String, String>{'Content-Type': 'application/json'}},
          ];

    for (final server in workServers) {
      try {
        print('Attempting remote work: ${server['url']}');
        final response = await http.post(
          Uri.parse(server['url'] as String),
          headers: server['headers'] as Map<String, String>,
          body: jsonEncode({'action': 'work_generate', 'hash': hash, 'difficulty': thresholdHex}),
        ).timeout(const Duration(seconds: 30));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final work = data['work']?.toString();
          if (work != null && work.length == 16) {
            print('Remote work SUCCESS from ${server['url']}: $work');
            return work;
          }
          print('Bad work response: ${response.body}');
        } else {
          print('Server declined: HTTP ${response.statusCode}');
        }
      } catch (e) {
        print('Server error: $e');
      }
    }

    print('Generating work locally using Dart WorkGenerator...');
    final localWork = await WorkGenerator.generate(hash, threshold: threshold);
    print('Local work SUCCESS: $localWork');
    return localWork;
  }

  // ─── Send ─────────────────────────────────────────────────────────────────

  Future<String> send({
    required String fromAddress,
    required String toAddress,
    required BigInt amountRaw,
  }) async {
    if (!NanoAccounts.isValid(adapter.accountType, toAddress)) {
      throw Exception('Invalid destination address');
    }
    final seed = await getSeed();
    if (seed == null) throw Exception('No wallet loaded');

    final info = await getAccountInfo(fromAddress);
    if (!info.opened) throw Exception('Account not yet opened (no balance)');
    if (info.balance < amountRaw) throw Exception('Insufficient balance');

    final privateKey = derivePrivateKey(seed, 0);
    final publicKey = NanoKeys.createPublicKey(privateKey);
    final newBalance = info.balance - amountRaw;
    final rep = info.representative.isNotEmpty ? info.representative : adapter.defaultRepresentative;

    final hash = _computeStateHash(
      accountPublicKey: publicKey,
      previousHash: info.frontier,
      representativePublicKey: _extractPublicKey(rep),
      balance: newBalance,
      link: _extractPublicKey(toAddress),
    );

    final signature = NanoSignatures.signBlock(hash, privateKey);
    final work = await generateWork(info.frontier, isReceive: false);

    final result = await _rpc({
      'action': 'process',
      'json_block': true,
      'subtype': 'send',
      'block': {
        'type': 'state',
        'account': fromAddress,
        'previous': info.frontier,
        'representative': rep,
        'balance': newBalance.toString(),
        'link': _extractPublicKey(toAddress),
        'link_as_account': toAddress,
        'signature': signature,
        'work': work,
      },
    });

    final resultHash = result['hash'];
    if (resultHash == null) throw Exception('Broadcast failed: ${result['error'] ?? 'unknown'}');
    return resultHash.toString();
  }

  // ─── Receive pending ──────────────────────────────────────────────────────

  Future<void> receivePending(String address) async {
    final seed = await getSeed();
    if (seed == null) return;

    final privateKey = NanoKeys.seedToPrivate(seed, 0);
    final publicKey = NanoKeys.createPublicKey(privateKey);

    final pendingResponse = await _rpc({
      'action': 'accounts_pending',
      'accounts': [address],
      'count': '20',
      'threshold': '1',
      'source': 'true',
      'amount': 'true',
    });

    final Map<String, dynamic>? blocksData = pendingResponse['blocks'];
    if (blocksData == null || blocksData[address] == null) {
      print('No pending blocks found for $address');
      return;
    }
    final accountBlocks = blocksData[address];
    if (accountBlocks is! Map || accountBlocks.isEmpty) {
      print('Pending blocks for $address is empty or not a map');
      return;
    }

    final info = await getAccountInfo(address);
    var currentFrontier = info.frontier;
    var currentBalance = info.balance;
    var currentRep = info.representative.isNotEmpty
        ? info.representative
        : adapter.defaultRepresentative;
    var isOpened = info.opened;

    final String repPublicKey = _extractPublicKey(currentRep);
    print('Rep: $currentRep');
    print('Rep public key: $repPublicKey');

    for (final entry in accountBlocks.entries) {
      try {
        final blockHash = entry.key;
        final entryValue = entry.value;
        final String amountStr = (entryValue is Map ? entryValue['amount'] : entryValue)?.toString() ?? '0';
        final amount = BigInt.tryParse(amountStr) ?? BigInt.zero;
        if (amount == BigInt.zero) continue;

        final newBalance = currentBalance + amount;
        final String previousHash = isOpened ? currentFrontier : '0' * 64;
        final String workSource = isOpened ? currentFrontier : publicKey;

        final String work = await generateWork(workSource, isReceive: true, isOpen: !isOpened);

        print('Computing state hash...');
        final String hash = _computeStateHash(
          accountPublicKey: publicKey,
          previousHash: previousHash,
          representativePublicKey: repPublicKey,
          balance: newBalance,
          link: blockHash,
        );
        print('Hash: $hash');

        final String signature = NanoSignatures.signBlock(hash, privateKey);
        print('Signature: $signature');

        final Map<String, dynamic> block = {
          'type': 'state',
          'account': address,
          'previous': previousHash,
          'representative': currentRep,
          'balance': newBalance.toString(),
          'link': blockHash,
          'signature': signature,
          'work': work,
        };

        print('Broadcasting ${isOpened ? "RECEIVE" : "OPEN"} block for send: $blockHash');
        print('Block: ${jsonEncode(block)}');

        final processResult = await _rpc({
          'action': 'process',
          'json_block': true,
          'subtype': isOpened ? 'receive' : 'open',
          'block': block,
        });

        if (processResult.containsKey('error')) {
          print('--- NODE REJECTED BLOCK ---');
          print('Error: ${processResult['error']}');
          print('Block was: ${jsonEncode(block)}');
          break;
        }

        final resultHash = processResult['hash'];
        if (resultHash != null) {
          print('SUCCESS! New frontier: $resultHash');
          currentFrontier = resultHash.toString();
          currentBalance = newBalance;
          isOpened = true;
        }

      } catch (e, stack) {
        print('--- EXCEPTION IN BLOCK LOOP ---');
        print('Error: $e');
        print('Stack: $stack');
        break;
      }
    }
  }
}
