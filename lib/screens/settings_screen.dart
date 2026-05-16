// lib/screens/settings_screen.dart
import 'package:flutter/material.dart';
import '../widgets/nanswap_username_sheet.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/wallet_provider.dart';
import '../services/bitcoin_service.dart';
import 'manage_coins_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<WalletProvider>(
      builder: (context, wallet, _) {
        return Scaffold(
          backgroundColor: const Color(0xFF1A1A2E),
          appBar: AppBar(
            backgroundColor: const Color(0xFF16213E),
            title: const Text('Settings',
                style: TextStyle(color: Colors.white)),
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _SectionHeader('Wallet'),
              _SettingsTile(
                icon: Icons.toll_rounded,
                label: 'Manage Coins',
                subtitle: 'Add, remove or export seeds',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ManageCoinsScreen()),
                ),
              ),
              _SettingsTile(
                icon: Icons.palette_outlined,
                label: 'Nanswap Art username',
                subtitle: wallet.nanswapArtUsername?.isNotEmpty == true
                    ? 'Also merging: ${wallet.nanswapArtUsername}'
                    : 'Optional if address-only query from Nanswap is empty',
                onTap: () => showNanswapUsernameSheet(context, wallet),
              ),

              const SizedBox(height: 16),
              _SectionHeader('Bitcoin'),
              _SettingsTile(
                icon: Icons.currency_bitcoin,
                label: 'My Bitcoin Address',
                onTap: () => _showBitcoinAddress(context, wallet),
              ),
              _SettingsTile(
                icon: Icons.radar,
                label: 'Scan for Rare Sats',
                onTap: () => _scanRareSats(context, wallet),
              ),

              const SizedBox(height: 16),
              _SectionHeader('Fiat Currency'),
              _CurrencyTile(
                label: 'US Dollar',
                symbol: '\$',
                selected: wallet.currentCurrency == 'USD',
                onTap: () => wallet.setCurrency('USD'),
              ),
              _CurrencyTile(
                label: 'British Pound',
                symbol: '£',
                selected: wallet.currentCurrency == 'GBP',
                onTap: () => wallet.setCurrency('GBP'),
              ),
              _CurrencyTile(
                label: 'Euro',
                symbol: '€',
                selected: wallet.currentCurrency == 'EUR',
                onTap: () => wallet.setCurrency('EUR'),
              ),

              const SizedBox(height: 16),
              _SectionHeader('Coin Order'),
              _OrderTile(
                label: 'By Value',
                subtitle: 'Highest fiat value first',
                selected: wallet.sortOrder == CoinSortOrder.byValue,
                onTap: () => wallet.setSortOrder(CoinSortOrder.byValue),
              ),
              _OrderTile(
                label: 'Alphabetical',
                subtitle: 'A to Z',
                selected: wallet.sortOrder == CoinSortOrder.alphabetical,
                onTap: () => wallet.setSortOrder(CoinSortOrder.alphabetical),
              ),
              _OrderTile(
                label: 'Last Used',
                subtitle: 'Most recently sent or received',
                selected: wallet.sortOrder == CoinSortOrder.lastUsed,
                onTap: () => wallet.setSortOrder(CoinSortOrder.lastUsed),
              ),
              _OrderTile(
                label: 'Manual',
                subtitle: 'Drag to set your own order',
                selected: wallet.sortOrder == CoinSortOrder.manual,
                onTap: () {
                  wallet.setSortOrder(CoinSortOrder.manual);
                  _showManualOrder(context, wallet);
                },
              ),
              if (wallet.sortOrder == CoinSortOrder.manual)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextButton.icon(
                    onPressed: () => _showManualOrder(context, wallet),
                    icon: const Icon(Icons.drag_handle,
                        color: Color(0xFF4A90E2)),
                    label: const Text('Edit order',
                        style: TextStyle(color: Color(0xFF4A90E2))),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<String?> _getBitcoinAddress(WalletProvider wallet) async {
    final mnemonic = await wallet.getMnemonic();
    if (mnemonic == null) return null;
    return BitcoinService.deriveAddressFromMnemonic(mnemonic);
  }

  void _showBitcoinAddress(BuildContext context, WalletProvider wallet) async {
    final address = await _getBitcoinAddress(wallet);
    if (!context.mounted) return;
    if (address == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No seed found')),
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
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Your Bitcoin Address',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Derived from your seed using BIP44. Send sats here to make them scannable for rare sats.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A2E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.withValues(alpha: 0.5), width: 1),
              ),
              child: SelectableText(
                address,
                style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: address));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Bitcoin address copied')),
                );
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy Address'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  void _scanRareSats(BuildContext context, WalletProvider wallet) async {
    final address = await _getBitcoinAddress(wallet);
    if (!context.mounted) return;
    if (address == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No seed found')),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16213E),
      isScrollControlled: true,
      isDismissible: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RareSatScanner(address: address),
    );
  }

  void _showMnemonic(BuildContext context, WalletProvider wallet) async {
    // Build list of coins that have an exportable seed.
    // SATS uses the nano keychain mnemonic; TSATS excluded entirely.
    final exportableCoins = wallet.orderedCoins
        .where((cs) => cs.adapter.ticker != 'TSATS')
        .toList();

    if (exportableCoins.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No exportable seeds found')),
      );
      return;
    }

    // If only one coin, skip the picker
    String? chosenTicker;
    if (exportableCoins.length == 1) {
      chosenTicker = exportableCoins.first.adapter.ticker;
    } else {
      chosenTicker = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          backgroundColor: const Color(0xFF16213E),
          title: const Text('Which coin?', style: TextStyle(color: Colors.white)),
          children: exportableCoins.map((cs) {
            final color = Color(int.parse(cs.adapter.color.replaceFirst('#', '0xFF')));
            return SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, cs.adapter.ticker),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: color.withValues(alpha: 0.15),
                    child: Text(
                      cs.adapter.ticker.length > 3 ? cs.adapter.ticker.substring(0, 3) : cs.adapter.ticker,
                      style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(cs.adapter.coinName, style: const TextStyle(color: Colors.white)),
                ],
              ),
            );
          }).toList(),
        ),
      );
    }

    if (chosenTicker == null || !context.mounted) return;

    // SATS has no WalletService — use the nano keychain mnemonic instead.
    final String? seed;
    if (chosenTicker == 'SATS') {
      seed = await wallet.getMnemonic();
    } else {
      seed = await wallet.exportSeed(chosenTicker);
    }

    if (!context.mounted) return;

    if (seed == null || seed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No seed found for this coin')),
      );
      return;
    }

    final String seedValue = seed;
    final words = seedValue.split(' ');
    final displayName = chosenTicker == 'SATS'
        ? 'Lightning (nano keychain)'
        : wallet.coin(chosenTicker).adapter.coinName;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16213E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$displayName Seed Phrase',
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Keep this private. Anyone with these words controls your wallet.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A2E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF4A90E2), width: 1),
              ),
              child: words.length == 1
                  // Single token (hex key) — show as plain text
                  ? SelectableText(
                      seedValue,
                      style: const TextStyle(color: Color(0xFF69FFDA), fontSize: 13, fontFamily: 'monospace'),
                    )
                  // Mnemonic words — show as chips
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: words.asMap().entries.map((e) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF16213E),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF4A90E2).withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            '${e.key + 1}. ${e.value}',
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontFamily: 'monospace'),
                          ),
                        );
                      }).toList(),
                    ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: seedValue));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Seed phrase copied to clipboard')),
                );
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy Seed Phrase'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4A90E2),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  void _showManualOrder(BuildContext context, WalletProvider wallet) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16213E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ManualOrderSheet(wallet: wallet),
    );
  }
}

class _RareSatScanner extends StatefulWidget {
  final String address;
  const _RareSatScanner({required this.address});

  @override
  State<_RareSatScanner> createState() => _RareSatScannerState();
}

class _RareSatScannerState extends State<_RareSatScanner> {
  List<RareSat>? _results;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    try {
      final results = await BitcoinService.scanForRareSats(widget.address);
      if (mounted) setState(() { _results = results; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Rare Sat Scanner',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
            '${widget.address.substring(0, 12)}...${widget.address.substring(widget.address.length - 6)}',
            style: const TextStyle(color: Colors.white38, fontSize: 11, fontFamily: 'monospace'),
          ),
          const SizedBox(height: 24),
          if (_loading) ...[
            const Center(child: CircularProgressIndicator(color: Colors.orange)),
            const SizedBox(height: 16),
            const Center(child: Text('Scanning Bitcoin blockchain...', style: TextStyle(color: Colors.white54))),
          ] else if (_error != null) ...[
            const Icon(Icons.error_outline, color: Colors.red, size: 48),
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
          ] else if (_results!.isEmpty) ...[
            const Icon(Icons.search_off, color: Colors.white38, size: 48),
            const SizedBox(height: 16),
            const Text('No rare sats found at this address.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54)),
            const SizedBox(height: 8),
            const Text('Send sats to this address and scan again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white38, fontSize: 13)),
          ] else ...[
            const Icon(Icons.stars_rounded, color: Colors.orange, size: 48),
            const SizedBox(height: 8),
            Text('${_results!.length} rare sat type${_results!.length == 1 ? '' : 's'} found!',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.orange, fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            ..._results!.map((sat) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A2E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Text(sat.rarityLabel, style: const TextStyle(color: Colors.white, fontSize: 14)),
                  const Spacer(),
                  Text('${sat.count} sat${sat.count == 1 ? '' : 's'}',
                      style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
            )),
          ],
          const SizedBox(height: 24),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close', style: TextStyle(color: Colors.white38)),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _ManualOrderSheet extends StatefulWidget {
  final WalletProvider wallet;
  const _ManualOrderSheet({required this.wallet});

  @override
  State<_ManualOrderSheet> createState() => _ManualOrderSheetState();
}

class _ManualOrderSheetState extends State<_ManualOrderSheet> {
  late List<CoinState> _items;

  @override
  void initState() {
    super.initState();
    _items = List.from(widget.wallet.orderedCoins);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Drag to Reorder',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          ReorderableListView(
            shrinkWrap: true,
            onReorder: (oldIndex, newIndex) {
              setState(() {
                if (newIndex > oldIndex) newIndex--;
                final item = _items.removeAt(oldIndex);
                _items.insert(newIndex, item);
              });
              widget.wallet.setManualOrder(
                  _items.map((cs) => cs.adapter.ticker).toList());
            },
            children: _items.map((cs) {
              final color = Color(int.parse(
                  cs.adapter.color.replaceFirst('#', '0xFF')));
              return Container(
                key: ValueKey(cs.adapter.ticker),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A2E),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.drag_handle, color: Colors.white38, size: 20),
                    const SizedBox(width: 12),
                    Text(cs.adapter.coinName,
                        style: TextStyle(color: color, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    Text(cs.adapter.ticker,
                        style: const TextStyle(color: Colors.white38, fontSize: 12)),
                  ],
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4A90E2),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Done'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(color: Colors.white38, fontSize: 11, letterSpacing: 1.4),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.label,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF4A90E2).withValues(alpha: 0.2)),
      ),
      child: ListTile(
        leading: Icon(icon, color: const Color(0xFF4A90E2)),
        title: Text(label, style: const TextStyle(color: Colors.white)),
        subtitle: subtitle != null
            ? Text(subtitle!, style: const TextStyle(color: Colors.white38, fontSize: 12))
            : null,
        trailing: const Icon(Icons.chevron_right, color: Colors.white38),
        onTap: onTap,
      ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _OrderTile({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? const Color(0xFF4A90E2) : const Color(0xFF4A90E2).withValues(alpha: 0.2),
        ),
      ),
      child: ListTile(
        title: Text(label, style: const TextStyle(color: Colors.white)),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.white38, fontSize: 12)),
        trailing: selected
            ? const Icon(Icons.check_circle, color: Color(0xFF4A90E2))
            : const Icon(Icons.circle_outlined, color: Colors.white24),
        onTap: onTap,
      ),
    );
  }
}

class _CurrencyTile extends StatelessWidget {
  final String label;
  final String symbol;
  final bool selected;
  final VoidCallback onTap;

  const _CurrencyTile({
    required this.label,
    required this.symbol,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? const Color(0xFF4A90E2) : const Color(0xFF4A90E2).withValues(alpha: 0.2),
        ),
      ),
      child: ListTile(
        leading: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF4A90E2) : Colors.white10,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              symbol,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        title: Text(label, style: const TextStyle(color: Colors.white)),
        trailing: selected
            ? const Icon(Icons.radio_button_checked, color: Color(0xFF4A90E2))
            : const Icon(Icons.radio_button_off, color: Colors.white24),
        onTap: onTap,
      ),
    );
  }
}
