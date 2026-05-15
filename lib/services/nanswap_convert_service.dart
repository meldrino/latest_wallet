// lib/services/nanswap_convert_service.dart
// DOGE-specific wrapper around the Nanswap API for DOGE->XNO or DOGE->BAN swaps.
import 'dart:convert';
import 'package:http/http.dart' as http;

class NanswapConvertOrder {
  final String id;
  final String dogeDepositAddress;
  final double expectedAmountTo;

  NanswapConvertOrder({
    required this.id,
    required this.dogeDepositAddress,
    required this.expectedAmountTo,
  });
}

class NanswapConvertService {
  static const String _baseUrl = 'https://api.nanswap.com';

  /// Returns the minimum DOGE amount accepted for a DOGE->[toCurrency] swap.
  static Future<double> getMinDoge({required String toCurrency}) async {
    final uri = Uri.parse('$_baseUrl/get-limits?from=DOGE&to=$toCurrency');
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Nanswap get-limits failed: ${response.statusCode} ${response.body}');
    }
    final data = jsonDecode(response.body);
    return double.tryParse(data['min']?.toString() ?? '0') ?? 0.0;
  }

  /// Returns estimated [toCurrency] output for [dogeAmount] DOGE input.
  static Future<double> getEstimate({
    required double dogeAmount,
    required String toCurrency,
  }) async {
    final uri = Uri.parse(
        '$_baseUrl/get-estimate?from=DOGE&to=$toCurrency&amount=$dogeAmount');
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Nanswap estimate failed: ${response.statusCode} ${response.body}');
    }
    final data = jsonDecode(response.body);
    return double.tryParse(data['amountTo']?.toString() ?? '0') ?? 0.0;
  }

  /// Creates a DOGE->[toCurrency] swap order.
  /// Returns a [NanswapConvertOrder] containing the DOGE deposit address and order ID.
  static Future<NanswapConvertOrder> createOrder({
    required double dogeAmount,
    required String toCurrency,
    required String toAddress,
  }) async {
    final uri = Uri.parse('$_baseUrl/create-order');
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'from': 'DOGE',
        'to': toCurrency,
        'amount': dogeAmount,
        'toAddress': toAddress,
      }),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Nanswap create-order failed: ${response.statusCode} ${response.body}');
    }
    final data = jsonDecode(response.body);
    final depositAddress = data['payinAddress'] as String? ?? '';
    if (depositAddress.isEmpty) {
      throw Exception('Nanswap returned empty deposit address');
    }
    return NanswapConvertOrder(
      id: data['id'] as String? ?? '',
      dogeDepositAddress: depositAddress,
      expectedAmountTo: double.tryParse(data['expectedAmountTo']?.toString() ?? '0') ?? 0.0,
    );
  }

  /// Polls order status. Returns a string such as 'waiting', 'confirming',
  /// 'exchanging', 'sending', 'finished', 'failed', or 'refunded'.
  static Future<String> getOrderStatus(String orderId) async {
    final uri = Uri.parse('$_baseUrl/get-order?id=$orderId');
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Nanswap get-order failed: ${response.statusCode} ${response.body}');
    }
    final data = jsonDecode(response.body);
    return data['status'] as String? ?? 'unknown';
  }
}
