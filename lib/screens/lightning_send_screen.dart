// lib/screens/lightning_send_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/wallet_provider.dart';

class LightningSendScreen extends StatefulWidget {
  /// 'TSATS' = signet node, 'SATS' = real Lightning net node
  final String ticker;
  const LightningSendScreen({super.key, required this.ticker});

  @override
  State<LightningSendScreen> createState() => _LightningSendScreenState();
}

class _LightningSendScreenState extends State<LightningSendScreen> {
  final _destinationController = TextEditingController();
  final _amountController = TextEditingController();

  bool _isSending = false;
  bool _isDecoding = false;
  bool _isInvoice = false; // true when destination looks like a Lightning invoice
  String? _errorMessage;
  String? _successPreimage;
  int _spendableSats = 0;

  @override
  void initState() {
    super.initState();
    _fetchSpendable();
  }

  Future<void> _fetchSpendable() async {
    try {
      final wallet = context.read<WalletProvider>();
      final svc = wallet.lightningServiceFor(widget.ticker);
      final s = await svc.getSpendableSats();
      if (mounted) setState(() => _spendableSats = s);
    } catch (_) {}
  }

  bool get _isTest => widget.ticker == 'TSATS';

  static const _invoicePrefix = 'lnbc';
  static const _invoicePrefixTest = 'lntbs'; // signet prefix

  @override
  void dispose() {
    _destinationController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  bool _looksLikeInvoice(String s) {
    final lower = s.toLowerCase();
    return lower.startsWith(_invoicePrefix) || lower.startsWith(_invoicePrefixTest);
  }

  Future<void> _onDestinationChanged(String value) async {
    final trimmed = value.trim();
    if (!_looksLikeInvoice(trimmed)) {
      // Pubkey / keysend — amount field is free to edit
      setState(() {
        _isInvoice = false;
        _errorMessage = null;
      });
      return;
    }

    // Looks like an invoice — decode it to get the amount
    setState(() {
      _isInvoice = true;
      _isDecoding = true;
      _errorMessage = null;
      _amountController.clear();
    });

    try {
      final wallet = context.read<WalletProvider>();
      final svc = wallet.lightningServiceFor(widget.ticker);
      final amountSats = await svc.decodeInvoice(trimmed);
      if (mounted) {
        setState(() {
          _amountController.text = amountSats.toString();
          _isDecoding = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not decode invoice: $e';
          _isDecoding = false;
        });
      }
    }
  }

  Future<void> _pasteDestination() async {
    final data = await Clipboard.getData('text/plain');
    if (data?.text != null) {
      final text = data!.text!.trim();
      _destinationController.text = text;
      await _onDestinationChanged(text);
    }
  }

  void _setMaxAmount() {
    if (_spendableSats <= 0) return;
    setState(() {
      _amountController.text = _spendableSats.toString();
      _errorMessage = null;
    });
  }

  Future<void> _confirmAndSend() async {
    final destination = _destinationController.text.trim();
    final amountStr = _amountController.text.trim();

    if (destination.isEmpty) {
      setState(() => _errorMessage = 'Enter a Lightning invoice or node ID');
      return;
    }

    final int? amountSats = int.tryParse(amountStr);
    if (!_isInvoice && (amountSats == null || amountSats <= 0)) {
      setState(() => _errorMessage = 'Enter a valid amount in sats');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: const Text('Confirm Payment',
            style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('You are sending:',
                style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 4),
            Text(
              '${_amountController.text.trim()} sats',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Text('To:',
                style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 4),
            Text(
              destination,
              style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 11,
                  fontFamily: 'monospace'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: Colors.white38)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF9157FF)),
            child: const Text('Confirm & Send'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _performSend(destination, amountSats);
    }
  }

  Future<void> _performSend(String destination, int? amountSats) async {
    setState(() {
      _isSending = true;
      _errorMessage = null;
      _successPreimage = null;
    });

    try {
      final wallet = context.read<WalletProvider>();
      final svc = wallet.lightningServiceFor(widget.ticker);

      final String preimage;
      if (_isInvoice) {
        preimage = await svc.sendPayment(destination);
      } else {
        // Keysend to pubkey
        preimage = await svc.keysend(destination, amountSats!);
      }

      if (mounted) {
        setState(() {
          _successPreimage = preimage;
          _isSending = false;
        });
        // Trigger balance refresh
        await wallet.refreshBalance(widget.ticker);
        _destinationController.clear();
        _amountController.clear();
        setState(() => _isInvoice = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
          _isSending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallet = context.watch<WalletProvider>();
    const colour = Color(0xFF9157FF);
    final totalSats = wallet.lightningSatsFor(widget.ticker);

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: Text(
          _isTest ? 'Send Sats (Signet)' : 'Send Sats',
          style: const TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Signet warning
            if (_isTest) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: Colors.orange.withValues(alpha: 0.4)),
                ),
                child: const Text(
                  '⚠️  SIGNET TEST MODE — no real funds involved.',
                  style: TextStyle(color: Colors.orange, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Balance card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: const Color(0xFF16213E),
                  borderRadius: BorderRadius.circular(12)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Available Balance',
                      style: TextStyle(color: Colors.white54)),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '$totalSats sats total',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '$_spendableSats sats spendable',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Destination field
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Invoice or Node ID',
                    style:
                        TextStyle(color: Colors.white70, fontSize: 13)),
                TextButton.icon(
                  onPressed: _pasteDestination,
                  icon: const Icon(Icons.content_paste, size: 14),
                  label: const Text('Paste', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                      foregroundColor: colour,
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _destinationController,
              style: const TextStyle(color: Colors.white, fontSize: 12),
              maxLines: 4,
              onChanged: _onDestinationChanged,
              decoration: InputDecoration(
                hintText: 'Paste a Lightning invoice or node pubkey',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: const Color(0xFF16213E),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 24),

            // Amount field
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Amount (sats)',
                    style:
                        TextStyle(color: Colors.white70, fontSize: 13)),
                if (!_isInvoice)
                  TextButton(
                    onPressed: _setMaxAmount,
                    style: TextButton.styleFrom(
                        foregroundColor: colour,
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero),
                    child: const Text('Use Max',
                        style: TextStyle(fontSize: 12)),
                  ),
                if (_isInvoice)
                  const Text('Set by invoice',
                      style:
                          TextStyle(color: Colors.white38, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amountController,
              readOnly: _isInvoice,
              keyboardType: TextInputType.number,
              style: TextStyle(
                color: _isInvoice ? Colors.white54 : Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                hintText: _isDecoding ? 'Reading invoice...' : '0',
                hintStyle: const TextStyle(color: Colors.white12),
                filled: true,
                fillColor: const Color(0xFF16213E),
                suffixText: 'sats',
                suffixStyle: const TextStyle(color: Colors.white38),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
                suffixIcon: _isDecoding
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Color(0xFF9157FF)),
                        ),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 24),

            // Error message
            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: Colors.red.withValues(alpha: 0.3))),
                child: Text(_errorMessage!,
                    style: const TextStyle(
                        color: Colors.redAccent, fontSize: 13)),
              ),
            ],

            // Success message
            if (_successPreimage != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: Colors.green.withValues(alpha: 0.3))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Payment Sent!',
                        style: TextStyle(
                            color: Colors.greenAccent,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(_successPreimage!,
                        style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 10,
                            fontFamily: 'monospace')),
                  ],
                ),
              ),
            ],

            // Send button
            ElevatedButton(
              onPressed: (_isSending || _isDecoding) ? null : _confirmAndSend,
              style: ElevatedButton.styleFrom(
                backgroundColor: _isTest
                    ? Colors.grey.shade600
                    : const Color(0xFF9157FF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: _isSending
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Text(
                      'Send ${widget.ticker}',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
