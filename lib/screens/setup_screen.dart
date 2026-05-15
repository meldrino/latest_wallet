// lib/screens/setup_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/wallet_provider.dart';

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _seedController = TextEditingController();
  bool _isLoading = false;
  String? _generatedMnemonic;

  @override
  void dispose() {
    _seedController.dispose();
    super.dispose();
  }

  Future<void> _generateWallet() async {
    setState(() => _isLoading = true);
    try {
      final provider = context.read<WalletProvider>();
      final mnemonic = await provider.generateNewSeed();
      setState(() {
        _generatedMnemonic = mnemonic;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _importWallet() async {
    final input = _seedController.text.trim();
    if (input.isEmpty) return;

    setState(() => _isLoading = true);
    try {
      await context.read<WalletProvider>().importSeed(input);
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _proceedWithGeneratedSeed() async {
    setState(() => _isLoading = true);
    try {
      await context.read<WalletProvider>().importSeed(_generatedMnemonic!);
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_generatedMnemonic != null) {
      return _SeedBackupScreen(
        mnemonic: _generatedMnemonic!,
        onProceed: _proceedWithGeneratedSeed,
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 60),
              const Icon(Icons.account_balance_wallet_outlined,
                  size: 80, color: Color(0xFF00BFA5)),
              const SizedBox(height: 16),
              const Text(
                'Meldrino Wallet',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                'XNO · BAN · SATS',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF00BFA5), fontSize: 16),
              ),
              const SizedBox(height: 60),

              // Generate
              ElevatedButton(
                onPressed: _isLoading ? null : _generateWallet,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00BFA5),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Create New Wallet',
                        style: TextStyle(fontSize: 16)),
              ),
              const SizedBox(height: 16),

              // Divider
              const Row(children: [
                Expanded(child: Divider(color: Colors.white24)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('or', style: TextStyle(color: Colors.white38)),
                ),
                Expanded(child: Divider(color: Colors.white24)),
              ]),
              const SizedBox(height: 16),

              // Import
              TextField(
                controller: _seedController,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Enter 24-word seed phrase or hex seed',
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
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _isLoading ? null : _importWallet,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF00BFA5),
                  side: const BorderSide(color: Color(0xFF00BFA5)),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Import Existing Wallet',
                    style: TextStyle(fontSize: 16)),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeedBackupScreen extends StatelessWidget {
  final String mnemonic;
  final VoidCallback onProceed;

  const _SeedBackupScreen({required this.mnemonic, required this.onProceed});

  @override
  Widget build(BuildContext context) {
    final words = mnemonic.split(' ');

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: const Text('Your Seed Phrase',
            style: TextStyle(color: Colors.white)),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.key_rounded, color: Color(0xFF00BFA5), size: 48),
            const SizedBox(height: 16),
            const Text(
              'Your wallet has been created. Write down these 24 words in order — they are the only way to recover your wallet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 15),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF16213E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF00BFA5), width: 1),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: words.asMap().entries.map((e) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A2E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: const Color(0xFF00BFA5).withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      '${e.key + 1}. ${e.value}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontFamily: 'monospace'),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: mnemonic));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Seed phrase copied')),
                );
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy'),
              style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF00BFA5)),
            ),
            const Spacer(),
            ElevatedButton(
              onPressed: onProceed,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00BFA5),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text("I've saved my seed phrase — continue"),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: onProceed,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white38,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: const Text('Skip for now'),
            ),
          ],
        ),
      ),
    );
  }
}
