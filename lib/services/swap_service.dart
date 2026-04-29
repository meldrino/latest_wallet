// lib/services/swap_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;

class SwapEstimate {
  final String from;
  final String to;
  final double amountFrom;
  final double amountTo;

  SwapEstimate({
    required this.from,
    required this.to,
    required this.amountFrom,
    required this.amountTo,
  });
}

class SwapOrder {
  final String id;
  final String from;
  final String to;
  final double expectedAmountFrom;
  final double expectedAmountTo;
  final String payinAddress;
  final String payoutAddress;
  final String fullLink;

  SwapOrder({
    required this.id,
    required this.from,
    required this.to,
    required this.expectedAmountFrom,
    required this.expectedAmountTo,
    required this.payinAddress,
    required this.payoutAddress,
    required this.fullLink,
  });
}

class SwapService {
  static const String _baseUrl = 'https://api.nanswap.com';

  static Future<SwapEstimate> getEstimate({
    required String from,
    required String to,
    required double amount,
  }) async {
    final uri = Uri.parse('$_baseUrl/get-estimate?from=$from&to=$to&amount=$amount');
    final response = await http.get(uri).timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception('Estimate failed: ${response.statusCode} ${response.body}');
    }

    final data = jsonDecode(response.body);
    return SwapEstimate(
      from: data['from'] ?? from,
      to: data['to'] ?? to,
      amountFrom: double.tryParse(data['amountFrom']?.toString() ?? '$amount') ?? amount,
      amountTo: double.tryParse(data['amountTo']?.toString() ?? '0') ?? 0,
    );
  }

  static Future<SwapOrder> createOrder({
    required String from,
    required String to,
    required double amount,
    required String toAddress,
    required String fromAddress,
  }) async {
    final uri = Uri.parse('$_baseUrl/create-order');
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'from': from,
        'to': to,
        'amount': amount,
        'toAddress': toAddress,
        'fromAddress': fromAddress,
      }),
    ).timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception('Order creation failed: ${response.statusCode} ${response.body}');
    }

    final data = jsonDecode(response.body);
    return SwapOrder(
      id: data['id'] ?? '',
      from: data['from'] ?? from,
      to: data['to'] ?? to,
      expectedAmountFrom: double.tryParse(data['expectedAmountFrom']?.toString() ?? '$amount') ?? amount,
      expectedAmountTo: double.tryParse(data['expectedAmountTo']?.toString() ?? '0') ?? 0,
      payinAddress: data['payinAddress'] ?? '',
      payoutAddress: data['payoutAddress'] ?? '',
      fullLink: data['fullLink'] ?? '',
    );
  }
}
