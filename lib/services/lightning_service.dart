// lib/services/lightning_service.dart
//
// LND proxy client for Andy's Wallet.
// All calls go to meldrino.com/lnd-api/ (nginx → lnd_api.py on claw Pi).
// The macaroon never leaves the Pi. JWT auth via LndAuthService.
// Named constructors preserved for compatibility with wallet_provider.dart.

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../models/transaction.dart';
import 'lnd_auth_service.dart';

class LightningService {
  // 'signet' or 'mainnet' — kept for named constructor compatibility.
  // The proxy handles both nodes; we pass the network as a query param.
  final String network;

  LightningService.signet() : network = 'signet';
  LightningService.mainnet() : network = 'mainnet';

  static const String _baseUrl = 'https://meldrino.com/lnd-api';
  static const String _seedKey = 'lnd_seed_phrase';
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  bool _running = false;
  bool get isRunning => _running;

  Future<void> start(String mnemonic) async {
    try {
      await getBalanceSats();
      _running = true;
    } catch (e) {
      _running = false;
      rethrow;
    }
  }

  Future<void> stop() async {
    _running = false;
  }

  Future<void> sync() async {}

  // ── Seed storage ────────────────────────────────────────────────────────────

  /// Save the 24-word Lightning seed phrase to secure storage.
  Future<void> saveSeed(String words) async {
    await _storage.write(key: _seedKey, value: words.trim());
  }

  /// Retrieve the 24-word Lightning seed phrase from secure storage.
  /// Returns null if not yet saved.
  Future<String?> getSeed() async {
    return await _storage.read(key: _seedKey);
  }

  /// Returns true if a seed phrase has been saved.
  Future<bool> hasSeed() async {
    final s = await _storage.read(key: _seedKey);
    return s != null && s.isNotEmpty;
  }

  /// Delete the stored seed phrase.
  Future<void> deleteSeed() async {
    await _storage.delete(key: _seedKey);
  }

  // ── HTTP helpers ────────────────────────────────────────────────────────────

  Future<Map<String, String>> _headers() async {
    final headers = await LndAuthService.getAuthHeaders();
    if (headers == null) throw Exception('Not authenticated — biometric required');
    return headers;
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final headers = await _headers();
    final separator = path.contains('?') ? '&' : '?';
    final uri = Uri.parse('$_baseUrl$path${separator}network=$network');
    final response = await http.get(uri, headers: headers)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 401) {
      await LndAuthService.clearToken();
      throw Exception('Authentication expired — please restart the app');
    }
    if (response.statusCode != 200) {
      throw Exception('LND proxy error ${response.statusCode}: ${response.body}');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['error'] != null) throw Exception(data['error']);
    return data;
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final headers = await _headers();
    body['network'] = network;
    final response = await http.post(
      Uri.parse('$_baseUrl$path'),
      headers: headers,
      body: jsonEncode(body),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode == 401) {
      await LndAuthService.clearToken();
      throw Exception('Authentication expired — please restart the app');
    }
    if (response.statusCode != 200) {
      throw Exception('LND proxy error ${response.statusCode}: ${response.body}');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['error'] != null) throw Exception(data['error']);
    return data;
  }

  // ── Balance ─────────────────────────────────────────────────────────────────

  Future<int> getBalanceSats() async {
    final data = await _get('/balance');
    return int.tryParse(data['sat']?.toString() ?? '0') ?? 0;
  }

  Future<int> getSpendableSats() async {
    final data = await _get('/spendable');
    return int.tryParse(data['sat']?.toString() ?? '0') ?? 0;
  }

  // ── Node info ───────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> getNodeInfo() async {
    return await _get('/info');
  }

  // ── Invoice history ─────────────────────────────────────────────────────────

  Future<List<NanoTransaction>> getInvoiceHistory({int maxInvoices = 50}) async {
    final data = await _get('/invoices?max=$maxInvoices');
    final invoices = data['invoices'] as List<dynamic>? ?? [];
    return invoices.reversed.map((inv) {
      final memo = inv['memo'] as String? ?? '';
      return NanoTransaction(
        hash: inv['payment_request'] as String? ?? '',
        type: 'receive',
        account: memo.isNotEmpty ? memo : 'Lightning payment',
        amount: BigInt.from(int.tryParse(inv['amt_paid_sat']?.toString() ?? '0') ?? 0),
        localTimestamp: int.tryParse(inv['settle_date']?.toString() ?? '0') ?? 0,
        confirmed: true,
      );
    }).toList();
  }

  // ── Create invoice ──────────────────────────────────────────────────────────

  Future<String> createInvoice({
    int? amountSats,
    String description = "Andy's Wallet",
    int expirySecs = 3600,
  }) async {
    final result = await createInvoiceRaw(
      amountSats: amountSats,
      description: description,
      expirySecs: expirySecs,
    );
    return result['payment_request']!;
  }

  Future<Map<String, String>> createInvoiceRaw({
    int? amountSats,
    String description = "Andy's Wallet",
    int expirySecs = 3600,
  }) async {
    final body = <String, dynamic>{
      'description': description,
      'expiry_secs': expirySecs,
    };
    if (amountSats != null && amountSats > 0) {
      body['amount_sats'] = amountSats;
    }
    final data = await _post('/invoice/create', body);
    return {
      'payment_request': data['payment_request'] as String? ?? '',
      'r_hash_hex': data['r_hash_hex'] as String? ?? '',
    };
  }

  // ── Poll invoice ────────────────────────────────────────────────────────────

  Future<bool> isInvoicePaid(String rHashHex) async {
    final data = await _get('/invoice/$rHashHex');
    return data['settled'] == true;
  }

  // ── Decode invoice ──────────────────────────────────────────────────────────

  Future<int> decodeInvoice(String payReq) async {
    final data = await _get('/invoice/decode/$payReq');
    return int.tryParse(data['num_satoshis']?.toString() ?? '0') ?? 0;
  }

  // ── Send payment ────────────────────────────────────────────────────────────

  Future<String> sendPayment(String bolt11Invoice) async {
    final amountSats = await decodeInvoice(bolt11Invoice);
    if (amountSats > 0) {
      final spendable = await getSpendableSats();
      if (amountSats > spendable) {
        throw Exception(
          'Insufficient spendable balance. '
          'Need $amountSats sats but only $spendable sats available above reserve.',
        );
      }
    }
    final data = await _post('/pay', {'payment_request': bolt11Invoice});
    return data['payment_preimage'] as String? ?? '';
  }

  // ── Keysend ─────────────────────────────────────────────────────────────────

  Future<String> keysend(String pubkey, int amountSats) async {
    final spendable = await getSpendableSats();
    if (amountSats > spendable) {
      throw Exception(
        'Insufficient spendable balance. '
        'Need $amountSats sats but only $spendable sats available above reserve.',
      );
    }
    final data = await _post('/keysend', {
      'pubkey': pubkey,
      'amount_sats': amountSats,
    });
    return data['payment_preimage'] as String? ?? '';
  }
}
