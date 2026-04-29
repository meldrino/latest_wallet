// lib/screens/nft_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/nft.dart';
import '../services/wallet_provider.dart';
import '../widgets/nanswap_username_sheet.dart';

class NftScreen extends StatefulWidget {
  final NaNft? initialNft;
  const NftScreen({super.key, this.initialNft});

  @override
  State<NftScreen> createState() => _NftScreenState();
}

class _NftScreenState extends State<NftScreen> {
  NaNft? _selectedNft;

  @override
  void initState() {
    super.initState();
    _selectedNft = widget.initialNft;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final wallet = context.read<WalletProvider>();
      final cs = wallet.coin('XNO');
      if (cs.nfts.isEmpty && !cs.nftsLoading) wallet.loadNfts('XNO');
    });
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
        title: const Text('NaNFT Gallery',
            style: TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.link, color: Colors.white),
            tooltip: 'Link Nanswap Art profile',
            onPressed: () {
              final w = context.read<WalletProvider>();
              showNanswapUsernameSheet(
                context,
                w,
                onSaved: () => w.loadNfts('XNO'),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.storefront_outlined, color: Colors.white),
            tooltip: 'Marketplace',
            onPressed: () async {
              final uri = Uri.parse(
                  'https://nanswap.com/art?status=listed&sort=price_asc');
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: () =>
                context.read<WalletProvider>().loadNfts('XNO'),
          ),
        ],
      ),
      body: Consumer<WalletProvider>(
        builder: (context, wallet, _) {
          final cs = wallet.coin('XNO');
          final profile = wallet.nanswapArtUsername?.trim();
          return Column(
            children: [
              Material(
                color: const Color(0xFF4A90E2).withValues(alpha: 0.12),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                            const Text(
                              'Loaded by your Nano address first',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              profile != null && profile.isNotEmpty
                                  ? 'Also merging Nanswap profile “$profile” when their API has no match for the address alone.'
                                  : 'If the gallery is empty, Nanswap’s servers may only index your collection under a profile name — add it below to merge.',
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.65),
                                  fontSize: 12,
                                  height: 1.35),
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: () {
                                  showNanswapUsernameSheet(
                                    context,
                                    wallet,
                                    onSaved: () => wallet.loadNfts('XNO'),
                                  );
                                },
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFF4A90E2),
                                  padding: EdgeInsets.zero,
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                    profile != null && profile.isNotEmpty
                                        ? 'Edit profile name'
                                        : 'Add optional profile name'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (wallet.errorMessage != null)
                Material(
                  color: Colors.orange.withValues(alpha: 0.15),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline,
                            color: Colors.orangeAccent, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            wallet.errorMessage!,
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              GestureDetector(
                onTap: () async {
                  final uri = Uri.parse(
                      'https://nanswap.com/art?status=listed&sort=price_asc');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri,
                        mode: LaunchMode.externalApplication);
                  }
                },
                child: Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16213E),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: const Color(0xFF4A90E2).withValues(alpha: 0.4)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.storefront_outlined,
                          color: Color(0xFF4A90E2), size: 18),
                      SizedBox(width: 8),
                      Text('Browse NaNFT Marketplace',
                          style: TextStyle(
                              color: Color(0xFF4A90E2),
                              fontSize: 14,
                              fontWeight: FontWeight.w600)),
                      SizedBox(width: 8),
                      Icon(Icons.open_in_new,
                          color: Color(0xFF4A90E2), size: 14),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: _buildGallery(context, wallet, cs),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildGallery(
      BuildContext context, WalletProvider wallet, CoinState cs) {
    if (cs.nftsLoading) {
      return const Center(
          child: CircularProgressIndicator(color: Color(0xFF4A90E2)));
    }
    if (cs.nfts.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.collections_outlined,
                color: Colors.white24, size: 64),
            const SizedBox(height: 16),
            const Text('No NaNFTs in this wallet',
                style: TextStyle(color: Colors.white54, fontSize: 16)),
            const SizedBox(height: 8),
            const Text('NaNFTs you own will appear here',
                style: TextStyle(color: Colors.white38, fontSize: 13)),
            const SizedBox(height: 12),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'This screen already asks Nanswap for NaNFTs tied to your Nano '
                'address. If you still see nothing, add your nanswap.com/art '
                'profile name so we can merge what their API hides from address-only queries.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white30, fontSize: 12),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () {
                showNanswapUsernameSheet(
                  context,
                  wallet,
                  onSaved: () => wallet.loadNfts('XNO'),
                );
              },
              icon: const Icon(Icons.link, size: 18),
              label: const Text('Add Nanswap Art profile name'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4A90E2),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => wallet.loadNfts('XNO'),
              child: const Text('Refresh gallery',
                  style: TextStyle(color: Colors.white54)),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.75,
      ),
      itemCount: cs.nfts.length,
      itemBuilder: (_, i) => _NftCard(
        nft: cs.nfts[i],
        onTap: () => setState(() => _selectedNft = cs.nfts[i]),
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
          border: Border.all(
              color: const Color(0xFF4A90E2).withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 3,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16)),
                child: nft.imageUrl.isNotEmpty
                    ? Image.network(
                        nft.imageUrl,
                        fit: BoxFit.cover,
                        loadingBuilder: (_, child, progress) {
                          if (progress == null) return child;
                          return const Center(
                              child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF4A90E2)));
                        },
                        errorBuilder: (_, __, ___) => Container(
                          color: const Color(0xFF0F3460),
                          child: const Icon(Icons.broken_image,
                              color: Colors.white24, size: 40),
                        ),
                      )
                    : Container(
                        color: const Color(0xFF0F3460),
                        child: const Icon(Icons.image,
                            color: Colors.white24, size: 40),
                      ),
              ),
            ),
            Expanded(
              flex: 1,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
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
                        style: const TextStyle(
                            color: Colors.white38, fontSize: 10),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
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
                      child: const Icon(Icons.image,
                          color: Colors.white24, size: 80),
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
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF4A90E2).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: const Color(0xFF4A90E2)),
                          ),
                          child: Text(
                            '#${nft.edition} / ${nft.supply}',
                            style: const TextStyle(
                                color: Color(0xFF4A90E2), fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  if (nft.collection != null) ...[
                    const SizedBox(height: 4),
                    Text(nft.collection!,
                        style: const TextStyle(
                            color: Color(0xFF4A90E2), fontSize: 14)),
                  ],
                  if (nft.mintHash.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final uri = Uri.parse(
                            'https://nanswap.com/art/assets/${nft.mintHash}',
                          );
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri,
                                mode: LaunchMode.externalApplication);
                          }
                        },
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text('View on Nanswap Art'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF4A90E2),
                          side: const BorderSide(color: Color(0xFF4A90E2)),
                          padding: const EdgeInsets.symmetric(
                              vertical: 12, horizontal: 16),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (nft.description.isNotEmpty) ...[
                    Text(nft.description,
                        style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                            height: 1.5)),
                    const SizedBox(height: 20),
                  ],
                  if (nft.attributes.isNotEmpty) ...[
                    const Text('Attributes',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: nft.attributes.entries.map((e) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF16213E),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: const Color(0xFF4A90E2)
                                    .withValues(alpha: 0.3)),
                          ),
                          child: Column(
                            children: [
                              Text(
                                  e.key.toString().toUpperCase(),
                                  style: const TextStyle(
                                      color: Colors.white38,
                                      fontSize: 10)),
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
                      style:
                          TextStyle(color: Colors.white54, fontSize: 12)),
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
