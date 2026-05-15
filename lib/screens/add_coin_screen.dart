// lib/screens/add_coin_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../adapters/coin_adapter.dart';
import '../adapters/lightning_adapter.dart';
import '../adapters/vrsc_adapter.dart';
import '../services/wallet_provider.dart';

class AddCoinScreen extends StatefulWidget {
  const AddCoinScreen({super.key});

  @override
  State<AddCoinScreen> createState() => _AddCoinScreenState();
}

class _AddCoinScreenState extends State<AddCoinScreen> {
  CoinAdapter? _selectedAdapter;
  bool _importMode = false;
  bool _loading = false;
  final _seedController = TextEditingController();

  @override
  void dispose() {
    _seedController.dispose();
    super.dispose();
  }

  List<CoinAdapter> _availableAdapters(WalletProvider wallet) {
    return WalletProvider.allSupportedAdapters
        .where((a) => !wallet.orderedCoins.any((cs) => cs.adapter.ticker == a.ticker))
        .toList();
  }

  bool _sharesKeychain(CoinAdapter adapter, WalletProvider wallet) {
    return wallet.orderedCoins
        .any((cs) => cs.adapter.keychainId == adapter.keychainId);
  }

  Future<void> _addCoin(WalletProvider wallet) async {
    if (_selectedAdapter == null) return;
    setState(() => _loading = true);
    try {
      final seed = _importMode ? _seedController.text.trim() : null;
      final newMnemonic = await wallet.addCoin(_selectedAdapter!, seed: seed);
      if (mounted) {
        Navigator.pop(context);
        if (newMnemonic != null) {
          // Show the generated mnemonic before dismissing
          await showDialog(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => _MnemonicBackupDialog(
              coinName: _selectedAdapter!.coinName,
              mnemonic: newMnemonic,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${_selectedAdapter!.coinName} added'),
              backgroundColor: const Color(0xFF00BFA5),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<WalletProvider>(
      builder: (context, wallet, _) {
        final available = _availableAdapters(wallet);
        return Scaffold(
          backgroundColor: const Color(0xFF1A1A2E),
          appBar: AppBar(
            backgroundColor: const Color(0xFF16213E),
            title: const Text('Add Coin', style: TextStyle(color: Colors.white)),
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const _SectionLabel('Choose Coin'),
              if (available.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'All supported coins are already in your wallet.',
                      style: TextStyle(color: Colors.white54),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else ...[
                ...available.map((adapter) {
                  final color = Color(int.parse(adapter.color.replaceFirst('#', '0xFF')));
                  final selected = _selectedAdapter?.ticker == adapter.ticker;
                  final sharesKeychain = _sharesKeychain(adapter, wallet);
                  return GestureDetector(
                    onTap: () => setState(() {
                      _selectedAdapter = adapter;
                      // If this coin shares a keychain with an existing coin,
                      // pre-select generate mode since the seed already exists.
                      if (sharesKeychain) _importMode = false;
                    }),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16213E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? const Color(0xFF00BFA5) : color.withValues(alpha: 0.25),
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.15),
                          child: Text(
                            adapter.ticker.length > 3 ? adapter.ticker.substring(0, 3) : adapter.ticker,
                            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Text(adapter.coinName, style: const TextStyle(color: Colors.white)),
                        subtitle: Text(
                          sharesKeychain
                              ? 'Uses existing ${adapter.keychainLabel} keychain'
                              : adapter is LightningAdapter
                                  ? 'Managed by LND node'
                                  : 'Needs its own seed — ${adapter.keychainLabel}',
                          style: TextStyle(
                            color: sharesKeychain ? const Color(0xFF69FFDA) : Colors.white38,
                            fontSize: 12,
                          ),
                        ),
                        trailing: selected
                            ? const Icon(Icons.check_circle, color: Color(0xFF00BFA5))
                            : const Icon(Icons.circle_outlined, color: Colors.white24),
                      ),
                    ),
                  );
                }),

                if (_selectedAdapter != null) ...[
                  const SizedBox(height: 16),
                  const _SectionLabel('Setup'),

                  // If the coin shares a keychain, no seed setup needed.
                  if (_sharesKeychain(_selectedAdapter!, wallet))
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16213E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF69FFDA).withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.link, color: Color(0xFF69FFDA), size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'This coin shares the ${_selectedAdapter!.keychainLabel} keychain already in your wallet. No seed needed.',
                              style: const TextStyle(color: Color(0xFF69FFDA), fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (_selectedAdapter is LightningAdapter)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16213E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFF7931A).withValues(alpha: 0.4)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.bolt, color: Color(0xFFF7931A), size: 20),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Lightning is managed by your LND node. No seed entry needed.',
                              style: TextStyle(color: Colors.white70, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    _SetupOption(
                      icon: Icons.auto_awesome,
                      title: 'Generate new seed',
                      subtitle: 'Creates a fresh wallet for this coin',
                      selected: !_importMode,
                      onTap: () => setState(() => _importMode = false),
                    ),
                    const SizedBox(height: 8),
                    _SetupOption(
                      icon: Icons.upload_outlined,
                      title: 'Import existing seed',
                      subtitle: _selectedAdapter is VrscAdapter
                          ? 'Enter your 24-word mnemonic or hex private key'
                          : 'Restore from another wallet',
                      selected: _importMode,
                      onTap: () => setState(() => _importMode = true),
                    ),
                    if (_importMode) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: _seedController,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontFamily: 'monospace'),
                        decoration: InputDecoration(
                          hintText: _selectedAdapter is VrscAdapter
                              ? '24-word mnemonic or 64-char hex private key'
                              : 'Hex seed or 24-word mnemonic',
                          hintStyle: const TextStyle(color: Colors.white38),
                          filled: true,
                          fillColor: const Color(0xFF16213E),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.all(16),
                        ),
                        maxLines: 3,
                      ),
                    ],
                  ],

                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _loading ? null : () => _addCoin(wallet),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00BFA5),
                      foregroundColor: const Color(0xFF1A1A2E),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _loading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1A1A2E)),
                          )
                        : const Text('Add Coin', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _SetupOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _SetupOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF16213E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFF00BFA5) : Colors.white12,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: selected ? const Color(0xFF00BFA5) : Colors.white38, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontWeight: FontWeight.w500,
                  )),
                  Text(subtitle, style: const TextStyle(color: Colors.white38, fontSize: 12)),
                ],
              ),
            ),
            if (selected)
              const Icon(Icons.check_circle, color: Color(0xFF00BFA5), size: 20),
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

class _MnemonicBackupDialog extends StatelessWidget {
  final String coinName;
  final String mnemonic;
  const _MnemonicBackupDialog({required this.coinName, required this.mnemonic});

  @override
  Widget build(BuildContext context) {
    final words = mnemonic.split(' ');
    return Dialog(
      backgroundColor: const Color(0xFF16213E),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$coinName — Write This Down',
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'These 24 words are your seed phrase. Write them down and keep them safe. You will not see them again.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A2E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF00BFA5), width: 1),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: words.asMap().entries.map((e) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16213E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF00BFA5).withValues(alpha: 0.4)),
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
                Clipboard.setData(ClipboardData(text: mnemonic));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Seed phrase copied')),
                );
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy Seed Phrase'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00BFA5),
                foregroundColor: const Color(0xFF1A1A2E),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('I have written it down', style: TextStyle(color: Colors.white38)),
            ),
          ],
        ),
      ),
    );
  }
}
