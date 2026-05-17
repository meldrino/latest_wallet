// lib/screens/lightning_seed_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/wallet_provider.dart';

class LightningSeedScreen extends StatefulWidget {
  final bool importing;
  const LightningSeedScreen({super.key, required this.importing});

  @override
  State<LightningSeedScreen> createState() => _LightningSeedScreenState();
}

class _LightningSeedScreenState extends State<LightningSeedScreen> {
  final TextEditingController _controller = TextEditingController();
  bool _saving = false;
  bool _saved = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSeed();
  }

  Future<void> _loadSeed() async {
    final wallet = context.read<WalletProvider>();
    final seed = await wallet.getLightningSeed();
    if (seed != null) {
      _controller.text = seed;
      setState(() => _saved = true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final words = _controller.text.trim();
    if (words.isEmpty) {
      setState(() => _error = 'Please enter your seed phrase');
      return;
    }
    final wordList = words.split(RegExp(r'\s+'));
    if (wordList.length != 24) {
      setState(() => _error = 'Seed phrase must be 24 words (got ${wordList.length})');
      return;
    }

    setState(() { _saving = true; _error = null; });
    try {
      final wallet = context.read<WalletProvider>();
      await wallet.saveLightningSeed(wordList.join(' '));
      if (mounted) {
        setState(() { _saving = false; _saved = true; });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Seed phrase saved securely'),
            backgroundColor: Color(0xFF00BFA5),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = 'Failed to save: $e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: Text(
          _saved ? 'Lightning Seed Phrase' : 'Import Lightning Seed',
          style: const TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: _saved
            ? [
                IconButton(
                  icon: const Icon(Icons.copy, color: Colors.white54),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _controller.text));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Copied to clipboard'), backgroundColor: Color(0xFF00BFA5)),
                    );
                  },
                )
              ]
            : null,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF16213E),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
              ),
              child: Text(
                _saved
                    ? 'Your 24-word Lightning seed phrase. Keep it safe.'
                    : 'Paste or type your 24-word Lightning seed phrase below.',
                style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
              ),
            ),

            const SizedBox(height: 20),

            Expanded(
              child: TextField(
                controller: _controller,
                readOnly: _saved,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(
                  color: Color(0xFF69FFDA),
                  fontSize: 15,
                  height: 1.8,
                  fontFamily: 'monospace',
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFF16213E),
                  hintText: _saved ? null : 'Paste your 24 words here...',
                  hintStyle: const TextStyle(color: Colors.white24),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white12),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF00BFA5)),
                  ),
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
            ],

            const SizedBox(height: 16),

            if (!_saved)
              ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00BFA5),
                  foregroundColor: const Color(0xFF1A1A2E),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1A1A2E)),
                      )
                    : const Text('Save Seed Phrase', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),

            if (_saved)
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done', style: TextStyle(color: Colors.white38)),
              ),
          ],
        ),
      ),
    );
  }
}
