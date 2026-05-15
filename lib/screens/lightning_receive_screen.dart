// lib/screens/lightning_receive_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/wallet_provider.dart';

class LightningReceiveScreen extends StatefulWidget {
  /// 'TSATS' = signet node, 'SATS' = real Lightning net node
  final String ticker;
  const LightningReceiveScreen({super.key, required this.ticker});

  @override
  State<LightningReceiveScreen> createState() => _LightningReceiveScreenState();
}

class _LightningReceiveScreenState extends State<LightningReceiveScreen> {
  final _amountController = TextEditingController();

  bool _loading = false;
  String? _bolt11;
  String? _rHashHex;
  bool _paid = false;
  String? _error;

  bool get _isTest => widget.ticker == 'TSATS';

  @override
  void dispose() {
    _amountController.dispose();
    // Cancel polling when screen is closed without payment.
    context.read<WalletProvider>().cancelInvoicePolling();
    super.dispose();
  }

  Future<void> _generateInvoice() async {
    final amountText = _amountController.text.trim();
    final int? amountSats =
        amountText.isEmpty ? null : int.tryParse(amountText);

    if (amountText.isNotEmpty && amountSats == null) {
      setState(() => _error = 'Enter a whole number of sats, or leave blank for any amount.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _bolt11 = null;
      _rHashHex = null;
      _paid = false;
    });

    try {
      final wallet = context.read<WalletProvider>();
      final svc = wallet.lightningServiceFor(widget.ticker);
      final result = await svc.createInvoiceRaw(
        amountSats: amountSats,
        description: "Andy's Wallet",
      );

      final bolt11 = result['payment_request']!;
      final rHashHex = result['r_hash_hex']!;

      setState(() {
        _bolt11 = bolt11;
        _rHashHex = rHashHex;
        _loading = false;
      });

      // Start polling the correct node.
      wallet.startInvoicePolling(rHashHex, ticker: widget.ticker);

      // Watch for payment confirmation via invoicePaid boolean — no string matching.
      wallet.addListener(_onWalletChanged);
    } catch (e) {
      setState(() {
        _error = 'Failed to create invoice: $e';
        _loading = false;
      });
    }
  }

  void _onWalletChanged() {
    // Guard: don't act if already paid or screen is gone.
    if (_paid || !mounted) return;

    final wallet = context.read<WalletProvider>();

    // Watch invoicePaid directly — avoids timing races with the status string.
    if (wallet.invoicePaid) {
      wallet.removeListener(_onWalletChanged);
      setState(() => _paid = true);
      // Pop back to the receive screen so it can refresh the balance.
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) Navigator.pop(context, true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallet = context.watch<WalletProvider>();

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: Text(
          _isTest ? 'Receive via Lightning (Signet)' : 'Receive via Lightning',
          style: const TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: _paid ? _buildPaid() : _buildMain(wallet),
      ),
    );
  }

  Widget _buildMain(WalletProvider wallet) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Signet warning — only shown for TSATS
        if (_isTest) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
            ),
            child: const Text(
              '⚠️  SIGNET TEST MODE — no real funds involved. '
              'These are worthless test sats only.',
              style: TextStyle(color: Colors.orange, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 20),
        ],

        // Amount entry
        TextField(
          controller: _amountController,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Amount (sats) — leave blank for any amount',
            labelStyle: const TextStyle(color: Colors.white54),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF9157FF)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF9157FF), width: 2),
            ),
          ),
        ),
        const SizedBox(height: 16),

        ElevatedButton.icon(
          onPressed: _loading ? null : _generateInvoice,
          icon: _loading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.bolt, size: 18),
          label: Text(_bolt11 == null ? 'Generate Invoice' : 'New Invoice'),
          style: ElevatedButton.styleFrom(
            backgroundColor: _isTest ? Colors.grey.shade600 : const Color(0xFF9157FF),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),

        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              textAlign: TextAlign.center),
        ],

        if (_bolt11 != null) ...[
          const SizedBox(height: 24),

          // QR code
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16)),
              child: QrImageView(
                data: _bolt11!,
                version: QrVersions.auto,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 20),

          // BOLT11 string (copyable)
          GestureDetector(
            onTap: () {
              Clipboard.setData(ClipboardData(text: _bolt11!));
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Invoice copied to clipboard')));
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF16213E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: const Color(0xFF9157FF).withValues(alpha: 0.4)),
              ),
              child: Text(
                _bolt11!,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white54,
                    fontFamily: 'monospace',
                    fontSize: 10),
              ),
            ),
          ),
          const SizedBox(height: 12),

          ElevatedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _bolt11!));
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Invoice copied to clipboard')));
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy Invoice'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _isTest ? Colors.grey.shade600 : const Color(0xFF9157FF),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 20),

          // Polling status
          if (wallet.lightningStatus != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF9157FF).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: const Color(0xFF9157FF).withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Color(0xFF9157FF)),
                  ),
                  const SizedBox(width: 10),
                  Text(wallet.lightningStatus!,
                      style: const TextStyle(
                          color: Color(0xFF9157FF), fontSize: 13)),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildPaid() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 80),
        const Icon(Icons.check_circle_outline,
            color: Colors.greenAccent, size: 80),
        const SizedBox(height: 24),
        const Text(
          'Payment Received!',
          textAlign: TextAlign.center,
          style: TextStyle(
              color: Colors.greenAccent,
              fontSize: 24,
              fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        const Text(
          'Your Lightning balance has been updated.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 14),
        ),
      ],
    );
  }
}
