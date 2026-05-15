// lib/services/vrsc_service.dart
//
// VerusCoin (VRSC) wallet service.
// Address derivation: secp256k1 private key → SHA256 → RIPEMD160 → Base58Check
// with Komodo/VRSC version bytes [0x3C, 0xBE] → R-address.
// Balance/history: Electrum protocol over SSL TCP to electrum1.elxr.net:50002.
// Signing: standard Bitcoin ECDSA (secp256k1).
//
// VRSC uses the same address format as Komodo (two-byte version prefix),
// which is why addresses start with 'R' rather than '1' (Bitcoin) or 'D' (Dogecoin).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as dart_math;
import 'dart:typed_data';
import 'package:bip39_plus/bip39_plus.dart' as bip39;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pointycastle/digests/ripemd160.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/ecc/api.dart';
import 'package:pointycastle/ecc/curves/secp256k1.dart';
import 'package:pointycastle/api.dart';
import '../models/transaction.dart';

class VrscService {
  static const String _seedKey = 'keychain_vrsc';
  static const String _electrumHost1 = 'electrum1.elxr.net';
  static const String _electrumHost2 = 'electrum2.elxr.net';
  static const int _electrumPort = 50002; // SSL

  // VRSC/Komodo P2PKH version bytes: produces R-addresses
  static const List<int> _vrscVersionBytes = [0x3C, 0xBE];
  static const List<int> _vrscWifPrefix = [0xBC];

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final ECDomainParameters _ecParams = ECCurve_secp256k1();

  // ── Base58 ────────────────────────────────────────────────────────────────

  static const String _base58Alphabet =
      '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';

  String _base58Encode(Uint8List bytes) {
    // Count leading zero bytes
    int leadingZeros = 0;
    for (final b in bytes) {
      if (b == 0) {
        leadingZeros++;
      } else {
        break;
      }
    }

    // Convert bytes to big integer
    BigInt num = BigInt.zero;
    for (final b in bytes) {
      num = num * BigInt.from(256) + BigInt.from(b);
    }

    // Convert to base58
    final result = <String>[];
    final base = BigInt.from(58);
    while (num > BigInt.zero) {
      final rem = num % base;
      num = num ~/ base;
      result.add(_base58Alphabet[rem.toInt()]);
    }

    // Add leading '1's for leading zero bytes
    for (int i = 0; i < leadingZeros; i++) {
      result.add('1');
    }

    return result.reversed.join();
  }

  Uint8List _sha256(Uint8List input) {
    final digest = SHA256Digest();
    return digest.process(input);
  }

  Uint8List _ripemd160(Uint8List input) {
    final digest = RIPEMD160Digest();
    return digest.process(input);
  }

  String _base58CheckEncode(List<int> versionBytes, Uint8List payload) {
    // version bytes + payload
    final versioned = Uint8List(versionBytes.length + payload.length);
    versioned.setAll(0, versionBytes);
    versioned.setAll(versionBytes.length, payload);

    // double SHA256 checksum
    final checksum = _sha256(_sha256(versioned)).sublist(0, 4);

    // version + payload + checksum
    final full = Uint8List(versioned.length + 4);
    full.setAll(0, versioned);
    full.setAll(versioned.length, checksum);

    return _base58Encode(full);
  }

  // ── Key & address derivation ──────────────────────────────────────────────

  /// Derive compressed public key from hex private key using secp256k1.
  Uint8List _privateKeyToPublicKey(String privateKeyHex) {
    final privateKeyBytes = _hexToBytes(privateKeyHex);
    final privateKeyBigInt = _bytesToBigInt(privateKeyBytes);
    final point = _ecParams.G * privateKeyBigInt;
    if (point == null) throw Exception('Invalid private key');

    // Compressed public key: 33 bytes
    final x = _bigIntToBytes(point.x!.toBigInteger()!, 32);
    final prefix = (point.y!.toBigInteger()! % BigInt.two == BigInt.zero)
        ? 0x02
        : 0x03;
    final compressed = Uint8List(33);
    compressed[0] = prefix;
    compressed.setAll(1, x);
    return compressed;
  }

  /// Derive VRSC R-address from compressed public key.
  String _publicKeyToAddress(Uint8List compressedPublicKey) {
    final sha = _sha256(compressedPublicKey);
    final hash160 = _ripemd160(sha);
    return _base58CheckEncode(_vrscVersionBytes, hash160);
  }

  /// Derive VRSC address from hex private key.
  String privateKeyToAddress(String privateKeyHex) {
    final pubKey = _privateKeyToPublicKey(privateKeyHex);
    return _publicKeyToAddress(pubKey);
  }

  // ── Seed / key management ─────────────────────────────────────────────────
  //
  // Storage: BIP39 mnemonic (24 words) stored in keychain_vrsc.
  // Private key is derived as the first 32 bytes of the BIP39 seed (PBKDF2 output).
  // Import accepts either a 24-word mnemonic or a 64-char hex private key.
  // If hex is imported it is stored as-is with prefix 'HEX:' for detection.

  Future<bool> hasSeed() async {
    final val = await _storage.read(key: _seedKey);
    return val != null && val.isNotEmpty;
  }

  Future<void> importSeed(String input) async {
    input = input.trim();
    // Detect mnemonic vs raw hex
    if (input.length == 64 && RegExp(r'^[0-9A-Fa-f]+$').hasMatch(input)) {
      // Raw hex private key — store with prefix
      await _storage.write(key: _seedKey, value: 'HEX:${input.toUpperCase()}');
    } else {
      // Treat as mnemonic
      if (!bip39.validateMnemonic(input)) {
        throw Exception('Invalid mnemonic phrase');
      }
      await _storage.write(key: _seedKey, value: input.toLowerCase());
    }
  }

  Future<String> generateSeed() async {
    final mnemonic = bip39.generateMnemonic(strength: 256); // 24 words
    await _storage.write(key: _seedKey, value: mnemonic);
    return mnemonic;
  }

  /// Returns the mnemonic (or raw hex with HEX: prefix stripped) for display.
  Future<String?> getMnemonic() async {
    final val = await _storage.read(key: _seedKey);
    if (val == null) return null;
    if (val.startsWith('HEX:')) return val.substring(4); // show raw hex
    return val; // mnemonic words
  }

  /// Derives the 32-byte private key hex from stored mnemonic or raw hex.
  Future<String?> getPrivateKey() async {
    final val = await _storage.read(key: _seedKey);
    if (val == null) return null;
    if (val.startsWith('HEX:')) return val.substring(4);
    // Derive from BIP39 seed — use first 32 bytes
    final seed = bip39.mnemonicToSeed(val); // 64 bytes
    final keyBytes = seed.sublist(0, 32);
    // Ensure valid secp256k1 key
    final n = _ecParams.n;
    BigInt keyInt = _bytesToBigInt(Uint8List.fromList(keyBytes));
    if (keyInt == BigInt.zero || keyInt >= n) {
      // Extremely unlikely — use bytes 1..33 as fallback
      final fallback = seed.sublist(1, 33);
      keyInt = _bytesToBigInt(Uint8List.fromList(fallback));
    }
    return keyInt.toRadixString(16).padLeft(64, '0').toUpperCase();
  }

  Future<void> deleteSeed() async => await _storage.delete(key: _seedKey);

  Future<String?> getAddress() async {
    final key = await getPrivateKey();
    if (key == null) return null;
    return privateKeyToAddress(key);
  }

  // ── Electrum client ───────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _electrumCall(
      String method, List<dynamic> params) async {
    // Try primary then fallback
    for (final host in [_electrumHost1, _electrumHost2]) {
      try {
        return await _electrumCallHost(host, method, params);
      } catch (e) {
        debugPrint('VRSC Electrum $host failed: $e');
      }
    }
    throw Exception('All Electrum servers failed for $method');
  }

  Future<Map<String, dynamic>> _electrumCallHost(
      String host, String method, List<dynamic> params) async {
    final socket = await SecureSocket.connect(
      host,
      _electrumPort,
      onBadCertificate: (_) => true, // community servers use self-signed certs
      timeout: const Duration(seconds: 15),
    );

    try {
      final id = DateTime.now().millisecondsSinceEpoch;
      final request = jsonEncode({
        'id': id,
        'method': method,
        'params': params,
      }) + '\n';

      socket.write(request);
      await socket.flush();

      final completer = Completer<Map<String, dynamic>>();
      final buffer = StringBuffer();

      final subscription = socket.cast<List<int>>().transform(utf8.decoder).listen(
        (data) {
          buffer.write(data);
          final str = buffer.toString();
          if (str.contains('\n')) {
            final line = str.split('\n').first.trim();
            if (line.isNotEmpty) {
              try {
                final decoded = jsonDecode(line) as Map<String, dynamic>;
                if (!completer.isCompleted) completer.complete(decoded);
              } catch (_) {}
            }
          }
        },
        onError: (e) {
          if (!completer.isCompleted) completer.completeError(e);
        },
      );

      final result = await completer.future.timeout(const Duration(seconds: 15));
      await subscription.cancel();
      return result;
    } finally {
      await socket.close();
    }
  }

  /// Convert address to Electrum script hash (reversed SHA256 of P2PKH script).
  String _addressToScriptHash(String address) {
    // Decode base58check, get hash160 (20 bytes after 2 version bytes, before 4 checksum bytes)
    final decoded = _base58Decode(address);
    final hash160 = decoded.sublist(2, 22);

    // P2PKH script: OP_DUP OP_HASH160 <hash160> OP_EQUALVERIFY OP_CHECKSIG
    final script = Uint8List(25);
    script[0] = 0x76; // OP_DUP
    script[1] = 0xa9; // OP_HASH160
    script[2] = 0x14; // push 20 bytes
    script.setAll(3, hash160);
    script[23] = 0x88; // OP_EQUALVERIFY
    script[24] = 0xac; // OP_CHECKSIG

    // SHA256 of script, reversed
    final hash = _sha256(script);
    final reversed = Uint8List.fromList(hash.reversed.toList());
    return _bytesToHex(reversed);
  }

  Uint8List _base58Decode(String input) {
    BigInt num = BigInt.zero;
    for (final char in input.runes) {
      final charStr = String.fromCharCode(char);
      final index = _base58Alphabet.indexOf(charStr);
      if (index == -1) throw Exception('Invalid base58 character: $charStr');
      num = num * BigInt.from(58) + BigInt.from(index);
    }

    // Count leading '1's
    int leadingOnes = 0;
    for (final char in input.runes) {
      if (String.fromCharCode(char) == '1') {
        leadingOnes++;
      } else {
        break;
      }
    }

    // Convert to bytes
    final bytes = <int>[];
    while (num > BigInt.zero) {
      bytes.add((num % BigInt.from(256)).toInt());
      num = num ~/ BigInt.from(256);
    }
    for (int i = 0; i < leadingOnes; i++) {
      bytes.add(0);
    }
    return Uint8List.fromList(bytes.reversed.toList());
  }

  // ── Balance & history ─────────────────────────────────────────────────────

  Future<BigInt> getBalance(String address) async {
    final scriptHash = _addressToScriptHash(address);
    final response = await _electrumCall(
        'blockchain.scripthash.get_balance', [scriptHash]);
    if (response['error'] != null) {
      throw Exception('Electrum error: ${response['error']}');
    }
    final result = response['result'] as Map<String, dynamic>;
    final confirmed = BigInt.from(result['confirmed'] as int? ?? 0);
    final unconfirmed = BigInt.from(result['unconfirmed'] as int? ?? 0);
    return confirmed + (unconfirmed > BigInt.zero ? unconfirmed : BigInt.zero);
  }

  Future<BigInt> getPendingBalance(String address) async {
    final scriptHash = _addressToScriptHash(address);
    final response = await _electrumCall(
        'blockchain.scripthash.get_balance', [scriptHash]);
    if (response['error'] != null) return BigInt.zero;
    final result = response['result'] as Map<String, dynamic>;
    final unconfirmed = result['unconfirmed'] as int? ?? 0;
    return unconfirmed > 0 ? BigInt.from(unconfirmed) : BigInt.zero;
  }

  Future<List<NanoTransaction>> getHistory(String address) async {
    try {
      final scriptHash = _addressToScriptHash(address);
      final response = await _electrumCall(
          'blockchain.scripthash.get_history', [scriptHash]);
      if (response['error'] != null) return [];

      final history = response['result'] as List<dynamic>? ?? [];

      // Fetch each transaction for amount/type info
      final transactions = <NanoTransaction>[];
      for (final item in history.reversed.take(20)) {
        try {
          final txHash = item['tx_hash'] as String;
          final height = item['height'] as int? ?? 0;
          final txResponse = await _electrumCall(
              'blockchain.transaction.get', [txHash, true]);
          if (txResponse['error'] != null) continue;

          final tx = txResponse['result'] as Map<String, dynamic>;
          final time = tx['time'] as int? ?? 0;

          // Find outputs to our address to determine amount and direction
          int satoshis = 0;
          bool isReceive = false;

          final vout = tx['vout'] as List<dynamic>? ?? [];
          for (final output in vout) {
            final scriptPubKey =
                output['scriptPubKey'] as Map<String, dynamic>?;
            final addresses =
                scriptPubKey?['addresses'] as List<dynamic>? ?? [];
            if (addresses.any((a) => a.toString() == address)) {
              final value = output['value'];
              satoshis = ((value is double ? value : (value as int).toDouble()) *
                      100000000)
                  .round();
              isReceive = true;
              break;
            }
          }

          if (!isReceive) {
            // It's a send — sum inputs from our address
            final vin = tx['vin'] as List<dynamic>? ?? [];
            for (final input in vin) {
              final addr = input['address'] as String?;
              if (addr == address) {
                final value = input['value'];
                if (value != null) {
                  satoshis += ((value is double
                              ? value
                              : (value as int).toDouble()) *
                          100000000)
                      .round();
                }
              }
            }
          }

          transactions.add(NanoTransaction(
            hash: txHash,
            type: isReceive ? 'receive' : 'send',
            account: address,
            amount: BigInt.from(satoshis.abs()),
            localTimestamp: time > 0 ? time : height,
            confirmed: height > 0,
          ));
        } catch (e) {
          debugPrint('VRSC tx fetch error: $e');
        }
      }
      return transactions;
    } catch (e) {
      debugPrint('VRSC getHistory error: $e');
      return [];
    }
  }

  // ── Send ──────────────────────────────────────────────────────────────────

  Future<String> send({
    required String fromAddress,
    required String toAddress,
    required BigInt amountSatoshis,
  }) async {
    // For now throw — full UTXO-based sending requires fetching UTXOs,
    // constructing and signing a raw transaction, which is a larger piece of work.
    // The address generation and balance display works without this.
    // TODO: implement UTXO fetch, transaction construction and broadcast.
    throw UnimplementedError(
        'VRSC send not yet implemented — receive and balance display only for now');
  }

  // ── Utility ───────────────────────────────────────────────────────────────

  Uint8List _hexToBytes(String hex) {
    hex = hex.replaceAll(' ', '');
    if (hex.length % 2 != 0) hex = '0$hex';
    final result = Uint8List(hex.length ~/ 2);
    for (int i = 0; i < result.length; i++) {
      result[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return result;
  }

  String _bytesToHex(Uint8List bytes) {
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  BigInt _bytesToBigInt(Uint8List bytes) {
    BigInt result = BigInt.zero;
    for (final b in bytes) {
      result = result * BigInt.from(256) + BigInt.from(b);
    }
    return result;
  }

  Uint8List _bigIntToBytes(BigInt num, int length) {
    final hex = num.toRadixString(16).padLeft(length * 2, '0');
    return _hexToBytes(hex);
  }
}

