// lib/models/nft.dart
class NaNft {
  final String mintHash;
  final String name;
  final String description;
  final String imageUrl;
  final String? externalUrl;
  final Map<String, dynamic> attributes;
  final String? collection;
  final String? creator;
  final int? supply;
  final int? edition;

  const NaNft({
    required this.mintHash,
    required this.name,
    required this.description,
    required this.imageUrl,
    this.externalUrl,
    required this.attributes,
    this.collection,
    this.creator,
    this.supply,
    this.edition,
  });

  factory NaNft.fromJson(Map<String, dynamic> json) {
    // Handle various possible field names from the Nanswap Art API
    final String hash = json['mint_hash'] ??
        json['mintHash'] ??
        json['hash'] ??
        json['id'] ??
        json['_id'] ??
        json['asset'] ??
        json['token_id'] ??
        '';

    return NaNft(
      mintHash: hash,
      name: json['name'] ?? json['title'] ?? 'Unnamed NaNFT',
      description: json['description'] ?? '',
      imageUrl: _resolveImageUrl(json),
      externalUrl: json['external_url'] ?? json['externalUrl'],
      attributes: json['attributes'] is Map
          ? Map<String, dynamic>.from(json['attributes'])
          : {},
      collection: json['collection']?.toString() ??
          (json['collectionId'] is Map
              ? (json['collectionId'] as Map)['name']?.toString()
              : (json['collection_name'] ?? json['collectionName'])?.toString()),
      creator: json['creator'] ?? json['artist'] ?? json['owner'],
      supply: json['supply'] != null ? int.tryParse(json['supply'].toString()) : null,
      edition: json['edition'] != null ? int.tryParse(json['edition'].toString()) : null,
    );
  }

  static String _resolveImageUrl(Map<String, dynamic> json) {
    final raw = json['image'] ??
        json['image_url'] ??
        json['imageUrl'] ??
        json['thumbnail'] ??
        json['location'] ??
        json['placeholderLocation'] ??
        json['content_url'] ??
        '';
    if (raw.toString().startsWith('http')) return raw.toString();
    if (raw.toString().startsWith('ipfs://')) {
      return raw.toString().replaceFirst('ipfs://', 'https://ipfs.io/ipfs/');
    }
    return raw.toString();
  }
}
