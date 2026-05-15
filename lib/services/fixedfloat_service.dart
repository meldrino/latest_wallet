// lib/services/fixedfloat_service.dart
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

const String _apiKey = 'g0YJnut0IOcvuMNmtDiuA0PJE4zUZcnHoV6drPmy';
const String _apiSecret = '527SqIvwt9eUGDGaJFrWBk4GgbhLbE9gmmvPB69c';
const String _baseUrl = 'https://ff.io/api/v2';

const int kFixedFloatMinSats = 15000;
const int kFixedFloatMaxSats = 20000000;

// Minimum for BTCLN->DOGE outbound direction (~1,479 sats confirmed)
const int kFixedFloatDogeMinSats = 1479;

class FixedFloatOrder {
  final String id;
  final String token;
  final String lightningInvoice;
  final double fromAmountBtc;
  final double toAmount;       // in toCcy units (DOGE or BTC)
  final String toCcy;
  final int expiresAt;
  final int secondsLeft;
  final String status;

  FixedFloatOrder({
    required this.id,
    required this.token,
    required this.lightningInvoice,
    required this.fromAmountBtc,
    required this.toAmount,
    required this.toCcy,
    required this.expiresAt,
    required this.secondsLeft,
    required this.status,
  });

  factory FixedFloatOrder.fromJson(Map<String, dynamic> data) {
    final from = data['from'] as Map<String, dynamic>;
    final to = data['to'] as Map<String, dynamic>;
    final time = data['time'] as Map<String, dynamic>;
    return FixedFloatOrder(
      id: data['id'] as String,
      token: data['token'] as String,
      lightningInvoice: from['address'] as String? ?? '',
      fromAmountBtc: double.tryParse(from['amount']?.toString() ?? '0') ?? 0.0,
      toAmount: double.tryParse(to['amount']?.toString() ?? '0') ?? 0.0,
      toCcy: to['ccy'] as String? ?? '',
      expiresAt: time['expiration'] as int? ?? 0,
      secondsLeft: time['left'] as int? ?? 0,
      status: data['status'] as String? ?? 'NEW',
    );
  }

  int get fromAmountSats => (fromAmountBtc * 100000000).round();
}

class FixedFloatService {
  static String _sign(String body) {
    final key = utf8.encode(_apiSecret);
    final msg = utf8.encode(body);
    final hmac = Hmac(sha256, key);
    return hmac.convert(msg).toString();
  }

  static Future<Map<String, dynamic>> _post(
      String endpoint, Map<String, dynamic> params) async {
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
      throw Exception(
          'FixedFloat error: ${decoded['msg']} (code ${decoded['code']})');
    }
    return decoded['data'] as Map<String, dynamic>;
  }

  /// Get a price estimate for BTCLN -> DOGE.
  /// Returns estimated DOGE amount for the given sat input.
  static Future<double> getPriceBtcLnToDoge(int amountSats) async {
    final amountBtc = amountSats / 100000000.0;
    final data = await _post('price', {
      'fromCcy': 'BTCLN',
      'toCcy': 'DOGE',
      'amount': double.parse(amountBtc.toStringAsFixed(8)),
      'direction': 'from',
      'type': 'float',
    });
    return double.tryParse(
            (data['to'] as Map<String, dynamic>)['amount']?.toString() ?? '0') ??
        0.0;
  }

  /// Create a BTCLN -> DOGE order.
  /// [amountSats] is how many sats to send.
  /// [toAddress] is the DOGE destination address.
  static Future<FixedFloatOrder> createOrderDoge({
    required int amountSats,
    required String toAddress,
  }) async {
    if (amountSats < kFixedFloatDogeMinSats) {
      throw Exception('Minimum is $kFixedFloatDogeMinSats sats for DOGE conversion');
    }
    final amountBtc = amountSats / 100000000.0;
    final data = await _post('create', {
      'fromCcy': 'BTCLN',
      'toCcy': 'DOGE',
      'amount': double.parse(amountBtc.toStringAsFixed(8)),
      'direction': 'from',
      'type': 'float',
      'toAddress': toAddress,
    });
    return FixedFloatOrder.fromJson(data);
  }

  /// Create a Lightning -> on-chain BTC swap (legacy, kept for compatibility).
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

  /// Poll order status.
  static Future<FixedFloatOrder> getOrder({
    required String id,
    required String token,
  }) async {
    final data = await _post('order', {'id': id, 'token': token});
    return FixedFloatOrder.fromJson(data);
  }
}
