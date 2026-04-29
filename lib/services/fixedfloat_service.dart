// lib/services/fixedfloat_service.dart
import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

const String _apiKey = 'g0YJnut0IOcvuMNmtDiuA0PJE4zUZcnHoV6drPmy';
const String _apiSecret = '527SqIvwt9eUGDGaJFrWBk4GgbhLbE9gmmvPB69c';
const String _baseUrl = 'https://ff.io/api/v2';

// Minimum sats for BTCLN→BTC (confirmed from API: 0.00014909 BTC)
const int kFixedFloatMinSats = 15000;
const int kFixedFloatMaxSats = 20000000; // 0.2 BTC

class FixedFloatOrder {
  final String id;
  final String token;
  final String lightningInvoice; // lnbc... — show as QR
  final double fromAmountBtc;    // amount user must pay
  final double toAmountBtc;      // amount arriving on-chain
  final int expiresAt;           // unix timestamp
  final int secondsLeft;
  final String status;

  FixedFloatOrder({
    required this.id,
    required this.token,
    required this.lightningInvoice,
    required this.fromAmountBtc,
    required this.toAmountBtc,
    required this.expiresAt,
    required this.secondsLeft,
    required this.status,
  });

  factory FixedFloatOrder.fromJson(Map<String, dynamic> data) {
    return FixedFloatOrder(
      id: data['id'] as String,
      token: data['token'] as String,
      lightningInvoice: (data['from'] as Map<String, dynamic>)['address'] as String,
      fromAmountBtc: double.tryParse(
            ((data['from'] as Map<String, dynamic>)['amount'] as String? ?? '0'),
          ) ?? 0.0,
      toAmountBtc: double.tryParse(
            ((data['to'] as Map<String, dynamic>)['amount'] as String? ?? '0'),
          ) ?? 0.0,
      expiresAt: (data['time'] as Map<String, dynamic>)['expiration'] as int? ?? 0,
      secondsLeft: (data['time'] as Map<String, dynamic>)['left'] as int? ?? 0,
      status: data['status'] as String? ?? 'NEW',
    );
  }

  int get fromAmountSats => (fromAmountBtc * 100000000).round();
  int get toAmountSats => (toAmountBtc * 100000000).round();
}

class FixedFloatService {
  static String _sign(String body) {
    final key = utf8.encode(_apiSecret);
    final msg = utf8.encode(body);
    final hmac = Hmac(sha256, key);
    final digest = hmac.convert(msg);
    return digest.toString();
  }

  static Future<Map<String, dynamic>> _post(String endpoint, Map<String, dynamic> params) async {
    final body = jsonEncode(params);
    final sign = _sign(body);
    final response = await http.post(
      Uri.parse('$_baseUrl/$endpoint'),
      headers: {
        'Content-Type': 'application/json; charset=UTF-8',
        'X-API-KEY': _apiKey,
        'X-API-SIGN': sign,
      },
      body: body,
    ).timeout(const Duration(seconds: 20));

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (decoded['code'] != 0) {
      throw Exception('FixedFloat error: ${decoded['msg']} (code ${decoded['code']})');
    }
    return decoded['data'] as Map<String, dynamic>;
  }

  /// Create a Lightning → on-chain BTC swap.
  /// [amountSats] is how many sats the user will pay via Lightning.
  /// [toAddress] is the on-chain BTC destination (bc1p...).
  static Future<FixedFloatOrder> createOrder({
    required int amountSats,
    required String toAddress,
  }) async {
    if (amountSats < kFixedFloatMinSats) {
      throw Exception('Minimum is $kFixedFloatMinSats sats');
    }
    if (amountSats > kFixedFloatMaxSats) {
      throw Exception('Maximum is $kFixedFloatMaxSats sats');
    }
    final amountBtc = amountSats / 100000000.0;
    final data = await _post('create', {
      'fromCcy': 'BTCLN',
      'toCcy': 'BTC',
      'amount': double.parse(amountBtc.toStringAsFixed(8)),
      'direction': 'from',
      'type': 'float',
      'toAddress': toAddress,
    });
    return FixedFloatOrder.fromJson(data);
  }

  /// Poll order status. Returns updated order data.
  static Future<FixedFloatOrder> getOrder({
    required String id,
    required String token,
  }) async {
    final data = await _post('order', {
      'id': id,
      'token': token,
    });
    return FixedFloatOrder.fromJson(data);
  }
}
