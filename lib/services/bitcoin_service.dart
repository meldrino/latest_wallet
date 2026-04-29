// lib/services/bitcoin_service.dart
import 'dart:convert';
import 'package:bip39_plus/bip39_plus.dart' as bip39;
import 'package:bitcoin_base/bitcoin_base.dart';
import 'package:blockchain_utils/bip/bip/bip44/base/bip44_base.dart';
import 'package:blockchain_utils/bip/bip/bip86/bip86.dart';
import 'package:blockchain_utils/bip/bip/conf/bip86/bip86_coins.dart';
import 'package:http/http.dart' as http;

const String _ordiscanApiKey = '9b1fcb27-3bf8-4be8-a698-f941abfc7392';

// ---------------------------------------------------------------------------
// ApiService implementation for bitcoin_base's ApiProvider
// ---------------------------------------------------------------------------

class _HttpApiService implements ApiService {
  final http.Client _client;

  _HttpApiService() : _client = http.Client();

  @override
  Future<T> get<T>(String url) async {
    final response = await _client
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 20));
    return _parse<T>(response);
  }

  @override
  Future<T> post<T>(String url,
      {Map<String, String> headers = const {'Content-Type': 'application/json'},
      Object? body}) async {
    final response = await _client
        .post(Uri.parse(url), headers: headers, body: body)
        .timeout(const Duration(seconds: 20));
    return _parse<T>(response);
  }

  T _parse<T>(http.Response response) {
    final body = response.body;
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('HTTP ${response.statusCode}: $body');
    }
    if (T == String) return body as T;
    return jsonDecode(body) as T;
  }
}

// ---------------------------------------------------------------------------
// RareSat model (unchanged)
// ---------------------------------------------------------------------------

class RareSat {
  final String satribute;
  final int count;

  RareSat({required this.satribute, required this.count});

  factory RareSat.fromJson(Map<String, dynamic> json) {
    return RareSat(
      satribute: json['satribute']?.toString() ?? 'unknown',
      count: (json['count'] as num?)?.toInt() ?? 1,
    );
  }

  String get rarityLabel {
    switch (satribute.toLowerCase()) {
      case 'mythic':
        return '🌟 Mythic';
      case 'legendary':
        return '⚡ Legendary';
      case 'epic':
        return '💎 Epic';
      case 'rare':
        return '🔥 Rare';
      case 'uncommon':
        return '✨ Uncommon';
      case 'black_uncommon':
        return '⬛ Black Uncommon';
      case 'black_rare':
        return '⬛ Black Rare';
      case 'black_epic':
        return '⬛ Black Epic';
      case 'black_legendary':
        return '⬛ Black Legendary';
      case 'nakamoto':
        return '👑 Nakamoto';
      case 'first_tx':
        return '🎯 First Transaction';
      case 'vintage':
        return '🏺 Vintage';
      case 'pizza':
        return '🍕 Pizza';
      case 'palindrome':
        return '🔄 Palindrome';
      case 'alpha':
        return '🅰️ Alpha';
      case 'omega':
        return '🅾️ Omega';
      default:
        return satribute;
    }
  }
}

// ---------------------------------------------------------------------------
// BitcoinService
// ---------------------------------------------------------------------------

class BitcoinService {
  /// Derives a Taproot (bc1p...) address and the raw private key bytes
  /// from a BIP39 mnemonic using BIP86 path m/86'/0'/0'/0/0.
  static ({String address, List<int> privateKeyBytes})
      _deriveKeysFromMnemonic(String mnemonic) {
    final seed = bip39.mnemonicToSeed(mnemonic);
    final bip86 = Bip86.fromSeed(seed, Bip86Coins.bitcoin);
    final derived = bip86.purpose.coin
        .account(0)
        .change(Bip44Changes.chainExt)
        .addressIndex(0);
    final address = derived.publicKey.toAddress;
    final privateKeyBytes = derived.privateKey.raw.toList();
    return (address: address, privateKeyBytes: privateKeyBytes);
  }

  /// Derives the Taproot address only (no private key exposure).
  static String deriveAddressFromMnemonic(String mnemonic) {
    return _deriveKeysFromMnemonic(mnemonic).address;
  }

  /// Fetches confirmed + unconfirmed on-chain balance in satoshis
  /// from mempool.space. Returns 0 on error (non-fatal).
  static Future<int> getOnChainBalanceSats(String address) async {
    try {
      final response = await http
          .get(
            Uri.parse('https://mempool.space/api/address/$address'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final chain = data['chain_stats'] as Map<String, dynamic>? ?? {};
        final mempool = data['mempool_stats'] as Map<String, dynamic>? ?? {};

        final confirmedFunded =
            (chain['funded_txo_sum'] as num?)?.toInt() ?? 0;
        final confirmedSpent = (chain['spent_txo_sum'] as num?)?.toInt() ?? 0;
        final mempoolFunded =
            (mempool['funded_txo_sum'] as num?)?.toInt() ?? 0;
        final mempoolSpent = (mempool['spent_txo_sum'] as num?)?.toInt() ?? 0;

        return (confirmedFunded - confirmedSpent) +
            (mempoolFunded - mempoolSpent);
      } else {
        return 0;
      }
    } catch (e) {
      return 0;
    }
  }

  /// Sends on-chain Bitcoin from the wallet's BIP86 Taproot address.
  ///
  /// [mnemonic]       — the wallet's BIP39 mnemonic
  /// [toAddress]      — destination Bitcoin address (any type)
  /// [amountSats]     — amount to send in satoshis
  /// [feeSats]        — fee in satoshis (caller responsible for estimation)
  ///
  /// Returns the broadcast txid on success.
  /// Throws on insufficient funds, UTXO fetch failure, or broadcast failure.
  static Future<String> sendSats({
    required String mnemonic,
    required String toAddress,
    required int amountSats,
    required int feeSats,
  }) async {
    // 1. Derive keys
    final keys = _deriveKeysFromMnemonic(mnemonic);
    final sourceAddress = keys.address;
    final privateKey = ECPrivate.fromBytes(keys.privateKeyBytes);
    final publicKey = privateKey.getPublic();

    // 2. Build provider
    final service = _HttpApiService();
    final provider = ApiProvider.fromMempool(
      BitcoinNetwork.mainnet,
      service,
    );

    // 3. Fetch UTXOs
    final p2trAddress = P2trAddress.fromAddress(
      address: sourceAddress,
      network: BitcoinNetwork.mainnet,
    );
    final ownerDetails = UtxoAddressDetails(
      publicKey: publicKey.toHex(),
      address: p2trAddress,
    );
    final utxos = await provider.getAccountUtxo(ownerDetails);

    if (utxos.isEmpty) {
      throw Exception('No UTXOs available to spend');
    }

    // 4. Check funds
    final totalAvailable = utxos.sumOfUtxosValue();
    final totalNeeded = BigInt.from(amountSats + feeSats);
    if (totalAvailable < totalNeeded) {
      throw Exception(
          'Insufficient funds: have ${totalAvailable} sats, need $totalNeeded sats');
    }

    // 5. Build outputs
    final destination = BitcoinAddress(toAddress);
    final outputs = <BitcoinOutput>[
      BitcoinOutput(
        address: destination.baseAddress,
        value: BigInt.from(amountSats),
      ),
    ];

    // Change output if needed
    final change = totalAvailable - totalNeeded;
    if (change > BigInt.zero) {
      outputs.add(BitcoinOutput(
        address: p2trAddress,
        value: change,
      ));
    }

    // 6. Build and sign transaction
    final builder = BitcoinTransactionBuilder(
      outPuts: outputs,
      fee: BigInt.from(feeSats),
      network: BitcoinNetwork.mainnet,
      utxos: utxos,
      enableRBF: true,
    );

    final transaction =
        builder.buildTransaction((trDigest, utxo, pubKey, sighash) {
      // All inputs are P2TR (BIP86 Taproot), use Schnorr signing
      return privateKey.signBip340(trDigest, sighash: sighash);
    });

    // 7. Broadcast
    final raw = transaction.serialize();
    final txid = await provider.sendRawTransaction(raw);
    return txid;
  }

  /// Estimates a reasonable fee in satoshis for a typical single-input
  /// single-output P2TR transaction using the mempool.space fee rate API.
  ///
  /// Uses the "hourFee" rate (low priority). Returns a fallback of 500 sats
  /// if the fee API fails.
  static Future<int> estimateFeeSats({int targetBlocks = 6}) async {
    try {
      final service = _HttpApiService();
      final provider = ApiProvider.fromMempool(BitcoinNetwork.mainnet, service);
      final feeRate = await provider.getNetworkFeeRate();

      // P2TR to P2TR tx is ~111 vbytes (1 input, 1 output + change)
      // Use hourFee (sat/vbyte) as low-priority estimate
      final satPerVbyte = feeRate.medium.toInt(); // medium ≈ ~1hr confirmation
      const int estimatedVbytes = 141; // typical P2TR spend vsize
      final fee = satPerVbyte * estimatedVbytes;
      return fee < 250 ? 250 : fee; // floor at 250 sats
    } catch (_) {
      return 500; // fallback
    }
  }

  /// Scans a Bitcoin address for rare sats using the Ordiscan API.
  static Future<List<RareSat>> scanForRareSats(String address) async {
    final response = await http.get(
      Uri.parse('https://api.ordiscan.com/v1/address/$address/rare-sats'),
      headers: {
        'Authorization': 'Bearer $_ordiscanApiKey',
        'Accept': 'application/json',
      },
    ).timeout(const Duration(seconds: 15));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final results = data['data'] as List<dynamic>?;
      if (results == null || results.isEmpty) return [];
      return results
          .map((r) => RareSat.fromJson(r as Map<String, dynamic>))
          .toList();
    } else if (response.statusCode == 404) {
      return [];
    } else {
      throw Exception(
          'Ordiscan error ${response.statusCode}: ${response.body}');
    }
  }
}
