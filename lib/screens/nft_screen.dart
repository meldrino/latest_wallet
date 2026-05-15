// lib/screens/nft_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/nft.dart';
import '../services/nft_service.dart';
import '../services/wallet_provider.dart';
import '../widgets/nanswap_username_sheet.dart';

class NftScreen extends StatefulWidget {
  final NaNft? initialNft;

  /// If provided, only fetches NFTs for this specific coin ticker (e.g. 'XNO' or 'BAN').
  /// If null, fetches all NaNFTs across all supported coins (home screen view).
  final String? ticker;

  const NftScreen({super.key, this.initialNft, this.ticker});

  @override
  State<NftScreen> createState() => _NftScreenState();
}

class _NftScreenState extends State<NftScreen> {
  NaNft? _selectedNft;
  List<NaNft> _nfts = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedNft = widget.initialNft;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final wallet = context.read<WalletProvider>();
      final results = await _fetchNfts(wallet);
      if (mounted) setState(() { _nfts = results; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<List<NaNft>> _fetchNfts(WalletProvider wallet) async {
    final ticker = widget.ticker;

    if (ticker != null) {
      // Single coin — fetch only for that coin's address
      final cs = wallet.coin(ticker);
      final address = cs.address ?? '';
      if (address.isEmpty || cs.adapter.nftApiBase.isEmpty) return [];
      final service = NftService(cs.adapter);
      return service.fetchCollection(
        address,
        nanswapUsername: ticker == 'XNO' ? wallet.nanswapArtUsername : null,
      );
    } else {
      // All coins — fetch XNO and BAN and merge
      final all = <String, NaNft>{};

      for (final t in ['XNO', 'BAN']) {
        try {
          final cs = wallet.coin(t);
          final address = cs.address ?? '';
          if (address.isEmpty || cs.adapter.nftApiBase.isEmpty) continue;
          final service = NftService(cs.adapter);
          final items = await service.fetchCollection(
            address,
            nanswapUsername: t == 'XNO' ? wallet.nanswapArtUsername : null,
          );
          for (final n in items) {
            final key = n.mintHash.isNotEmpty ? n.mintHash : '${n.name}|${n.imageUrl}';
            all.putIfAbsent(key, () => n);
          }
        } catch (_) {
          // Skip failed coin, continue with others
        }
      }

      return all.values.toList();
    }
  }

  String get _title {
    if (widget.ticker == 'XNO') return 'Nano NFTs';
    if (widget.ticker == 'BAN') return 'Banano NFTs';
    return 'NaNFT Gallery';
  }

  @override
  Widget build(BuildContext context) {
    if (_selectedNft != null) {
      return _NftDetailView(
        nft: _selectedNft!,
        onBack: () => setState(() => _selectedNft = null),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: Text(_title, style: const TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          if (widget.ticker == 'XNO' || widget.ticker == null)
            IconButton(
              icon: const Icon(Icons.link, color: Colors.white),
              tooltip: 'Link Nanswap Art profile',
              onPressed: () {
                final w = context.read<WalletProvider>();
                showNanswapUsernameSheet(context, w, onSaved: _load);
              },
            ),
          IconButton(
            icon: const Icon(Icons.storefront_outlined, color: Colors.white),
            tooltip: 'Marketplace',
            onPressed: () async {
              final uri = Uri.parse('https://nanswap.com/art?status=listed&sort=price_asc');
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: Consumer<WalletProvider>(
        builder: (context, wallet, _) {
          return Column(
            children: [
              // Info banner
              Material(
                color: const Color(0xFF4A90E2).withValues(alpha: 0.12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.account_balance_wallet_outlined,
                          color: Color(0xFF4A90E2), size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.ticker != null
                                  ? 'Showing NFTs for your ${widget.ticker} address'
                                  : 'Showing all NaNFTs across your Nano and Banano addresses',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13),
                            ),
                            const SizedBox(height: 4),
                            Builder(builder: (context) {
                              final profile = wallet.nanswapArtUsername?.trim();
                              return Text(
                                profile != null && profile.isNotEmpty
                                    ? 'Also merging Nanswap profile "$profile".'
                                    : 'If empty, add a Nanswap Art profile name to merge results.',
                                style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.65),
                                    fontSize: 12,
                                    height: 1.35),
                              );
                            }),
                            if (widget.ticker == 'XNO' || widget.ticker == null) ...[
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: () {
                                    showNanswapUsernameSheet(
                                      context,
                                      wallet,
                                      onSaved: _load,
                                    );
                                  },
                                  style: TextButton.styleFrom(
                                    foregroundColor: const Color(0xFF4A90E2),
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Builder(builder: (context) {
                                    final profile = wallet.nanswapArtUsername?.trim();
                                    return Text(profile != null && profile.isNotEmpty
                                        ? 'Edit profile name'
                                        : 'Add optional profile name');
                                  }),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Marketplace link
              GestureDetector(
                onTap: () async {
                  final uri = Uri.parse('https://nanswap.com/art?status=listed&sort=price_asc');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                child: Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16213E),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF4A90E2).withValues(alpha: 0.4)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.storefront_outlined, color: Color(0xFF4A90E2), size: 18),
                      SizedBox(width: 8),
                      Text('Browse NaNFT Marketplace',
                          style: TextStyle(color: Color(0xFF4A90E2), fontSize: 14)),
                    ],
                  ),
                ),
              ),

              // Content
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF4A90E2)))
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(_error!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white54)),
                            ),
                          )
                        : _nfts.isEmpty
                            ? const Center(
                                child: Text('No NFTs found',
                                    style: TextStyle(color: Colors.white38)),
                              )
                            : GridView.builder(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  childAspectRatio: 0.85,
                                ),
                                itemCount: _nfts.length,
                                itemBuilder: (_, i) => _NftCard(
                                  nft: _nfts[i],
                                  onTap: () => setState(() => _selectedNft = _nfts[i]),
                                ),
                              ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _NftCard extends StatelessWidget {
  final NaNft nft;
  final VoidCallback onTap;
  const _NftCard({required this.nft, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF16213E),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                child: nft.imageUrl.isNotEmpty
                    ? Image.network(
                        nft.imageUrl,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        errorBuilder: (_, __, ___) => Container(
                          color: const Color(0xFF0F3460),
                          child: const Icon(Icons.broken_image, color: Colors.white24, size: 40),
                        ),
                      )
                    : Container(
                        color: const Color(0xFF0F3460),
                        child: const Icon(Icons.image, color: Colors.white24, size: 40),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nft.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (nft.collection != null)
                    Text(
                      nft.collection!,
                      style: const TextStyle(color: Colors.white38, fontSize: 10),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NftDetailView extends StatelessWidget {
  final NaNft nft;
  final VoidCallback onBack;

  const _NftDetailView({required this.nft, required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: Text(nft.name,
            style: const TextStyle(color: Colors.white),
            overflow: TextOverflow.ellipsis),
        iconTheme: const IconThemeData(color: Colors.white),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: onBack,
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: nft.imageUrl.isNotEmpty
                  ? Image.network(nft.imageUrl, fit: BoxFit.cover)
                  : Container(
                      color: const Color(0xFF16213E),
                      child: const Icon(Icons.image, color: Colors.white24, size: 80),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          nft.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (nft.edition != null && nft.supply != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4A90E2).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFF4A90E2)),
                          ),
                          child: Text(
                            '#${nft.edition} / ${nft.supply}',
                            style: const TextStyle(color: Color(0xFF4A90E2), fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  if (nft.collection != null) ...[
                    const SizedBox(height: 4),
                    Text(nft.collection!,
                        style: const TextStyle(color: Color(0xFF4A90E2), fontSize: 14)),
                  ],
                  if (nft.mintHash.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final uri = Uri.parse('https://nanswap.com/art/assets/${nft.mintHash}');
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri, mode: LaunchMode.externalApplication);
                          }
                        },
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text('View on Nanswap Art'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF4A90E2),
                          side: const BorderSide(color: Color(0xFF4A90E2)),
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (nft.description.isNotEmpty) ...[
                    Text(nft.description,
                        style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5)),
                    const SizedBox(height: 20),
                  ],
                  if (nft.attributes.isNotEmpty) ...[
                    const Text('Attributes',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: nft.attributes.entries.map((e) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF16213E),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF4A90E2).withValues(alpha: 0.3)),
                          ),
                          child: Column(
                            children: [
                              Text(e.key.toString().toUpperCase(),
                                  style: const TextStyle(color: Colors.white38, fontSize: 10)),
                              const SizedBox(height: 2),
                              Text(e.value.toString(),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                  ],
                  const Text('Mint Hash',
                      style: TextStyle(color: Colors.white54, fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(nft.mintHash,
                      style: const TextStyle(
                          color: Colors.white38,
                          fontFamily: 'monospace',
                          fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
