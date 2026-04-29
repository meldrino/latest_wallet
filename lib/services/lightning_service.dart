// lib/services/lightning_service.dart
// LND REST API implementation
// Node: 192.168.1.199:8080 (HTTPS, self-signed cert)
// Network: signet (test) - change to mainnet when ready

import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import '../models/transaction.dart';

class LightningService {
  static const String _lndHost = '192.168.1.199';
  static const int _lndPort = 8080;

  // Admin macaroon hex - required for all authenticated requests
  static const String _macaroonHex =
      '0201036c6e6402f801030a10591df32229b77a8b9199a4bd7123bf4e'
      '1201301a160a0761646472657373120472656164120577726974651a'
      '130a04696e666f120472656164120577726974651a170a08696e766f'
      '69636573120472656164120577726974651a210a086d616361726f6f'
      '6e120867656e6572617465120472656164120577726974651a160a07'
      '6d657373616765120472656164120577726974651a170a086f666663'
      '6861696e120472656164120577726974651a160a076f6e636861696e'
      '120472656164120577726974651a140a057065657273120472656164'
      '120577726974651a180a067369676e6572120867656e657261746512'
      '0472656164000006201eedd1640d552933fd4c9a4a1304cf83b05341'
      'e8df217d30d366cd2b3a7f8ca4';

  bool _running = false;

  bool get isRunning => _running;

  // Creates an HTTP client that accepts LND's self-signed TLS certificate
  http.Client _createClient() {
    final ioClient = HttpClient()
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) => true;
    return IOClient(ioClient);
  }

  Map<String, String> get _headers => {
        'Grpc-Metadata-macaroon': _macaroonHex,
        'Content-Type': 'application/json',
      };

  Uri _uri(String path) =>
      Uri.https('$_lndHost:$_lndPort', path);

  Future<void> start(String mnemonic) async {
    // LND manages its own wallet - mnemonic not used here
    // Just verify we can reach the node
    try {
      await getNodeInfo();
      _running = true;
    } catch (e) {
      _running = false;
      rethrow;
    }
  }

  Future<void> stop() async {
    _running = false;
  }

  Future<void> sync() async {
    // LND handles sync automatically via neutrino
    // This is a no-op but kept for interface compatibility
  }

  // Returns node info - useful for checking connectivity
  Future<Map<String, dynamic>> getNodeInfo() async {
    final client = _createClient();
    try {
      final response = await client.get(
        _uri('/v1/getinfo'),
        headers: _headers,
      );
      if (response.statusCode != 200) {
        throw Exception('LND getinfo failed: ${response.statusCode}');
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  }

  // Returns the spendable Lightning channel balance in sats
  Future<int> getBalanceSats() async {
    final client = _createClient();
    try {
      final response = await client.get(
        _uri('/v1/balance/channels'),
        headers: _headers,
      );
      if (response.statusCode != 200) {
        throw Exception('LND balance failed: ${response.statusCode}');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final localBalance = data['local_balance'] as Map<String, dynamic>?;
      if (localBalance == null) return 0;
      return int.tryParse(localBalance['sat']?.toString() ?? '0') ?? 0;
    } finally {
      client.close();
    }
  }

  // Fetches settled invoices from LND and returns them as NanoTransaction
  // objects so they can be displayed in the existing TransactionTile widget.
  // Maps: hash=payment_hash, type='receive', account=memo,
  //       amount=value_sat as BigInt, localTimestamp=settle_date, confirmed=true
  Future<List<NanoTransaction>> getInvoiceHistory({int maxInvoices = 50}) async {
    final client = _createClient();
    try {
      final uri = Uri.https(
        '$_lndHost:$_lndPort',
        '/v1/invoices',
        {
          'num_max_invoices': maxInvoices.toString(),
          'reversed': 'true', // newest first
        },
      );
      final response = await client.get(uri, headers: _headers);
      if (response.statusCode != 200) {
        throw Exception('LND list invoices failed: ${response.statusCode}');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final invoices = data['invoices'] as List<dynamic>? ?? [];

      final result = <NanoTransaction>[];
      for (final inv in invoices) {
        final state = inv['state'] as String? ?? '';
        // Only show settled (paid) invoices
        if (state != 'SETTLED') continue;

        final hash = inv['payment_request'] as String? ?? '';
        final memo = inv['memo'] as String? ?? '';
        final amtSat = int.tryParse(
              inv['amt_paid_sat']?.toString() ?? '0',
            ) ??
            0;
        final settleDate = int.tryParse(
              inv['settle_date']?.toString() ?? '0',
            ) ??
            0;

        result.add(NanoTransaction(
          hash: hash,
          type: 'receive',
          account: memo.isNotEmpty ? memo : 'Lightning payment',
          amount: BigInt.from(amtSat),
          localTimestamp: settleDate,
          confirmed: true,
        ));
      }
      return result;
    } finally {
      client.close();
    }
  }

  // Creates a Lightning invoice and returns the BOLT11 payment request string
  Future<String> createInvoice({
    int? amountSats,
    String description = "Andy's Wallet",
    int expirySecs = 3600,
  }) async {
    final client = _createClient();
    try {
      final body = <String, dynamic>{
        'memo': description,
        'expiry': expirySecs.toString(),
      };
      if (amountSats != null && amountSats > 0) {
        body['value'] = amountSats.toString();
      }

      final response = await client.post(
        _uri('/v1/invoices'),
        headers: _headers,
        body: jsonEncode(body),
      );
      if (response.statusCode != 200) {
        throw Exception('LND create invoice failed: ${response.statusCode} ${response.body}');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final paymentRequest = data['payment_request'] as String?;
      if (paymentRequest == null || paymentRequest.isEmpty) {
        throw Exception('LND returned empty payment request');
      }
      return paymentRequest;
    } finally {
      client.close();
    }
  }

  // Creates a Lightning invoice and returns both the BOLT11 payment_request
  // and the r_hash as a hex string. Used by LightningReceiveScreen so it
  // can pass the r_hash to WalletProvider.startInvoicePolling().
  Future<Map<String, String>> createInvoiceRaw({
    int? amountSats,
    String description = "Andy's Wallet",
    int expirySecs = 3600,
  }) async {
    final client = _createClient();
    try {
      final body = <String, dynamic>{
        'memo': description,
        'expiry': expirySecs.toString(),
      };
      if (amountSats != null && amountSats > 0) {
        body['value'] = amountSats.toString();
      }

      final response = await client.post(
        _uri('/v1/invoices'),
        headers: _headers,
        body: jsonEncode(body),
      );
      if (response.statusCode != 200) {
        throw Exception('LND create invoice failed: ${response.statusCode} ${response.body}');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;

      final paymentRequest = data['payment_request'] as String? ?? '';
      if (paymentRequest.isEmpty) {
        throw Exception('LND returned empty payment request');
      }

      // r_hash comes back as base64 — convert to hex for polling
      final rHashBase64 = data['r_hash'] as String? ?? '';
      final rHashBytes = base64.decode(rHashBase64);
      final rHashHex = rHashBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

      return {
        'payment_request': paymentRequest,
        'r_hash_hex': rHashHex,
      };
    } finally {
      client.close();
    }
  }

  // Polls invoice status by r_hash (hex string)
  // Returns true if paid, false if still pending
  Future<bool> isInvoicePaid(String rHashHex) async {
    final client = _createClient();
    try {
      // LND REST API requires r_hash as base64url encoded
      final bytes = _hexToBytes(rHashHex);
      final rHashBase64 = base64Url.encode(bytes);

      final response = await client.get(
        _uri('/v1/invoice/$rHashBase64'),
        headers: _headers,
      );
      if (response.statusCode != 200) {
        throw Exception('LND invoice poll failed: ${response.statusCode}');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      // state: OPEN, SETTLED, CANCELED, ACCEPTED
      return data['state'] == 'SETTLED';
    } finally {
      client.close();
    }
  }

  // Sends a Lightning payment given a BOLT11 invoice string
  // Used for the FixedFloat conversion flow
  Future<String> sendPayment(String bolt11Invoice) async {
    final client = _createClient();
    try {
      final body = jsonEncode({
        'payment_request': bolt11Invoice,
      });
      final response = await client.post(
        _uri('/v1/channels/transactions'),
        headers: _headers,
        body: body,
      );
      if (response.statusCode != 200) {
        throw Exception('LND send payment failed: ${response.statusCode} ${response.body}');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['payment_error'] != null && data['payment_error'].toString().isNotEmpty) {
        throw Exception('Payment failed: ${data['payment_error']}');
      }
      return data['payment_preimage'] as String? ?? '';
    } finally {
      client.close();
    }
  }

  // Helper: convert hex string to byte list
  List<int> _hexToBytes(String hex) {
    final result = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      result.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return result;
  }
}
