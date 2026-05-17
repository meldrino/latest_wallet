// lib/screens/coin_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../adapters/lightning_adapter.dart';
import '../adapters/vrsc_adapter.dart';
import '../services/wallet_provider.dart';
import 'lightning_seed_screen.dart';

class CoinDetailScreen extends StatelessWidget {
  final String ticker;
  const CoinDetailScreen({super.key, required this.ticker});

  @override
  Widget build(BuildContext context) {
    return Consumer<WalletProvider>(
      builder: (context, wallet, _) {
        final cs = wallet.coinOrNull(ticker);
        if (cs == null) {
          return Scaffold(
            backgroundColor: const Color(0xFF1A1A2E),
            appBar: AppBar(
              backgroundColor: const Color(0xFF16213E),
              title: Text(ticker, style: const TextStyle(color: Colors.white)),
              iconTheme: const IconThemeData(color: Colors.white),
            ),
            body: const Center(
              child: Text('Coin not found', style: TextStyle(color: Colors.white54)),
            ),
          );
        }

        final color = Color(int.parse(cs.adapter.color.replaceFirst('#', '0xFF')));
        final isLightning = cs.adapter is LightningAdapter;
        final isVrsc = cs.adapter is VrscAdapter;

        // Find other coins sharing the same keychain
        final keychainSiblings = wallet.orderedCoins
            .where((c) =>
                c.adapter.ticker != ticker &&
                c.adapter.keychainId == cs.adapter.keychainId)
            .map((c) => c.adapter.coinName)
            .toList();

        return Scaffold(
          backgroundColor: const Color(0xFF1A1A2E),
          appBar: AppBar(
            backgroundColor: const Color(0xFF16213E),
            title: Text(cs.adapter.coinName, style: const TextStyle(color: Colors.white)),
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Coin header
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF16213E),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: color.withValues(alpha: 0.15),
                      child: Text(
                        cs.adapter.ticker.length > 3
                            ? cs.adapter.ticker.substring(0, 3)
                            : cs.adapter.ticker,
                        style: TextStyle(color: color, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(cs.adapter.coinName,
                            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                        Text(
                          wallet.formatBalance(ticker, null),
                          style: TextStyle(color: color, fontSize: 14),
                        ),
                        Text(
                          wallet.formatFiatValue(ticker),
                          style: const TextStyle(color: Colors.white38, fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Address
              if (cs.address != null)
                _InfoTile(
                  label: 'Address',
                  value: cs.address!,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: cs.address!));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Address copied'), backgroundColor: Color(0xFF00BFA5)),
                    );
                  },
                  trailing: const Icon(Icons.copy, color: Colors.white38, size: 16),
                ),

              // Keychain info
              if (!isLightning)
                _InfoTile(
                  label: 'Keychain',
                  value: keychainSiblings.isEmpty
                      ? cs.adapter.keychainLabel
                      : '${cs.adapter.keychainLabel} — shared with ${keychainSiblings.join(', ')}',
                  valueColor: const Color(0xFF69FFDA),
                ),

              const SizedBox(height: 20),
              const _SectionLabel('Actions'),

              // Export seed — all coins including Lightning
              if (!isLightning)
                _ActionButton(
                  icon: Icons.key_rounded,
                  label: isVrsc ? 'Export Private Key' : 'Export Seed',
                  color: const Color(0xFF00BFA5),
                  borderColor: const Color(0xFF00BFA5),
                  onTap: () => _exportSeed(context, wallet, isVrsc),
                ),

              // Lightning seed backup/import
              if (isLightning)
                _ActionButton(
                  icon: Icons.key_rounded,
                  label: 'Backup / Import Seed Phrase',
                  color: const Color(0xFF00BFA5),
                  borderColor: const Color(0xFF00BFA5),
                  onTap: () => _lightningSeed(context, wallet),
                ),

              const SizedBox(height: 8),

              // Remove coin
              _ActionButton(
                icon: Icons.remove_circle_outline,
                label: 'Remove Coin',
                color: Colors.redAccent,
                borderColor: Colors.redAccent,
                onTap: () => _confirmRemove(context, wallet, !isLightning),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _lightningSeed(BuildContext context, WalletProvider wallet) async {
    final hasSeed = await wallet.lightningService.hasSeed();
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LightningSeedScreen(importing: !hasSeed),
      ),
    );
  }

  Future<void> _exportSeed(BuildContext context, WalletProvider wallet, bool isVrsc) async {
    final mnemonic = await wallet.exportSeed(ticker);
    if (!context.mounted) return;

    if (mnemonic == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No seed found'), backgroundColor: Colors.red),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16213E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 24, right: 24, top: 24,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Your Seed Phrase',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              isVrsc
                  ? 'This is your VRSC private key. Keep it safe — anyone with this key can access your funds.'
                  : 'Keep this safe. Anyone with this seed can access your funds.',
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A2E),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                mnemonic,
                style: const TextStyle(
                  color: Color(0xFF69FFDA),
                  fontSize: 13,
                  fontFamily: 'monospace',
                  height: 1.6,
                ),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: mnemonic));
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Seed copied'), backgroundColor: Color(0xFF00BFA5)),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00BFA5),
                foregroundColor: const Color(0xFF1A1A2E),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.copy),
              label: const Text('Copy Seed'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done', style: TextStyle(color: Colors.white38)),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmRemove(BuildContext context, WalletProvider wallet, bool hasSeed) {
    final cs = wallet.coinOrNull(ticker);
    if (cs == null) return;
    final keychainSiblings = wallet.orderedCoins
        .where((c) =>
            c.adapter.ticker != ticker &&
            c.adapter.keychainId == cs.adapter.keychainId)
        .toList();
    final sharedKeychain = keychainSiblings.isNotEmpty;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: Text(
          'Remove ${cs.adapter.coinName}?',
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          sharedKeychain
              ? 'This will remove ${cs.adapter.coinName} from your wallet. The keychain seed will be kept because it is also used by ${keychainSiblings.map((c) => c.adapter.coinName).join(', ')}.'
              : hasSeed
                  ? 'This will remove ${cs.adapter.coinName} from your wallet. Export your seed first if you want to restore it later.'
                  : 'This will remove ${cs.adapter.coinName} from your wallet.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white38)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await wallet.removeCoin(ticker, deleteSeed: !sharedKeychain);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Remove', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;
  final VoidCallback? onTap;
  final Widget? trailing;

  const _InfoTile({
    required this.label,
    required this.value,
    this.valueColor = Colors.white70,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF16213E),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label.toUpperCase(),
              style: const TextStyle(color: Colors.white38, fontSize: 10, letterSpacing: 0.8),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: TextStyle(color: valueColor, fontSize: 12, height: 1.4),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color borderColor;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.borderColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF16213E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String title;
  const _SectionLabel(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(color: Colors.white38, fontSize: 11, letterSpacing: 1.4),
      ),
    );
  }
}
