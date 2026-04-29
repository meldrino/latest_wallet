// lib/services/nft_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../adapters/coin_adapter.dart';
import '../models/nft.dart';

class NftService {
  final CoinAdapter adapter;

  NftService(this.adapter);

  /// Fetches NaNFTs using only the Nano [address].
  /// 
  /// Following the direct address lookup:
  /// https://art.nanswap.com/public/collected?address=${address}&page=0
  Future<List<NaNft>> fetchCollection(
    String address, {
    String? nanswapUsername, // Kept as optional legacy/fallback
  }) async {
    final merged = <String, NaNft>{};

    void addAll(List<NaNft> list) {
      for (final n in list) {
        final key = _dedupeKey(n);
        merged.putIfAbsent(key, () => n);
      }
    }

    // 1. Primary lookup using the Nano Address
    final byAddress = await _requestCollected({'address': address});

    if (byAddress.fatalError != null) {
      throw Exception('NaNFT API: ${byAddress.fatalError}');
    }

    if (byAddress.error == null) {
      addAll(byAddress.items);
    }

    // 2. Optional fallback to username if provided manually and address lookup was empty
    final u = nanswapUsername?.trim();
    if (merged.isEmpty && u != null && u.isNotEmpty) {
      final byUser = await _requestCollected({'username': u});
      if (byUser.error == null) {
        addAll(byUser.items);
      }
    }

    return merged.values.toList();
  }

  String _dedupeKey(NaNft n) {
    if (n.mintHash.isNotEmpty) return n.mintHash;
    return '${n.name}|${n.imageUrl}';
  }

  Future<({List<NaNft> items, String? error, String? fatalError})>
      _requestCollected(Map<String, String> query) async {
    final qp = Map<String, String>.from(query);
    qp.putIfAbsent('page', () => '0');

    final uri = Uri.parse('${adapter.nftApiBase}/collected').replace(
      queryParameters: qp,
    );

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        return (
          items: <NaNft>[],
          error: null,
          fatalError: 'HTTP ${response.statusCode}',
        );
      }

      final data = jsonDecode(response.body);

      if (data is Map && data['error'] != null) {
        return (
          items: <NaNft>[],
          error: data['error'].toString(),
          fatalError: null,
        );
      }

      List<dynamic> raw;
      if (data is List) {
        raw = data;
      } else if (data is Map && data.containsKey('data')) {
        raw = data['data'] as List;
      } else if (data is Map && data.containsKey('nfts')) {
        raw = data['nfts'] as List;
      } else {
        raw = [];
      }

      final items = raw
          .map((item) => NaNft.fromJson(item as Map<String, dynamic>))
          .toList();

      return (items: items, error: null, fatalError: null);
    } catch (e) {
      return (
        items: <NaNft>[],
        error: null,
        fatalError: e.toString(),
      );
    }
  }

  Future<NaNft?> fetchNft(String mintHash) async {
    try {
      final uri = Uri.parse('${adapter.nftApiBase}/nft/$mintHash');
      final response = await http.get(uri);
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      return NaNft.fromJson(data as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
