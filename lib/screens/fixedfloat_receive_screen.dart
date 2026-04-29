// lib/screens/fixedfloat_receive_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/fixedfloat_service.dart';

class FixedFloatReceiveScreen extends StatefulWidget {
  final String btcAddress;

  const FixedFloatReceiveScreen({super.key, required this.btcAddress});

  @override
  State<FixedFloatReceiveScreen> createState() => _FixedFloatReceiveScreenState();
}

class _FixedFloatReceiveScreenState extends State<FixedFloatReceiveScreen> {
  final _amountController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  FixedFloatOrder? _order;
  String _status = '';
  bool _loading = false;
  bool _done = false;
  bool _expired = false;
  Timer? _pollTimer;
  Timer? _countdownTimer;
  int _secondsLeft = 0;

  @override
  void dispose() {
    _amountController.dispose();
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _createOrder() async {
    if (!_formKey.currentState!.validate()) return;
    final sats = int.tryParse(_amountController.text.trim());
    if (sats == null) return;

    setState(() {
      _loading = true;
      _status = 'Creating order...';
      _order = null;
      _done = false;
      _expired = false;
    });

    try {
      final order = await FixedFloatService.createOrder(
        amountSats: sats,
        toAddress: widget.btcAddress,
      );
      setState(() {
        _order = order;
        _secondsLeft = order.secondsLeft;
        _loading = false;
        _status = 'Waiting for payment...';
      });
      _startCountdown();
      _startPolling(order.id, order.token);
    } catch (e) {
      setState(() {
        _loading = false;
        _status = 'Error: $e';
      });
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_secondsLeft <= 0) {
        _countdownTimer?.cancel();
        if (!_done) {
          setState(() {
            _expired = true;
            _status = 'Order expired.';
          });
          _pollTimer?.cancel();
        }
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _startPolling(String id, String token) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) async {
      try {
        final updated = await FixedFloatService.getOrder(id: id, token: token);
        setState(() => _status = _statusMessage(updated.status));
        if (updated.status == 'DONE') {
          _pollTimer?.cancel();
          _countdownTimer?.cancel();
          setState(() {
            _done = true;
            _order = updated;
          });
        } else if (updated.status == 'EXPIRED') {
          _pollTimer?.cancel();
          _countdownTimer?.cancel();
          setState(() {
            _expired = true;
            _status = 'Order expired.';
          });
        }
      } catch (_) {
        // Keep polling silently on transient errors
      }
    });
  }

  String _statusMessage(String status) {
    switch (status) {
      case 'NEW': return 'Waiting for payment...';
      case 'PENDING': return 'Payment received, waiting for confirmation...';
      case 'EXCHANGE': return 'Confirmed, exchanging...';
      case 'WITHDRAW': return 'Sending BTC on-chain...';
      case 'DONE': return 'Done! BTC received on-chain.';
      case 'EXPIRED': return 'Order expired.';
      case 'EMERGENCY': return 'Emergency — check FixedFloat order ${_order?.id}';
      default: return status;
    }
  }

  String _formatCountdown() {
    final m = _secondsLeft ~/ 60;
    final s = _secondsLeft % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied to clipboard')),
    );
  }

  @override
  Widget build(BuildContext context) {
    const btcOrange = Color(0xFFF7931A);

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: const Text('Receive via Lightning', style: TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: _order == null ? _buildAmountEntry(btcOrange) : _buildOrderView(btcOrange),
      ),
    );
  }

  Widget _buildAmountEntry(Color color) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: const Text(
              'Pay a Lightning invoice from Wallet of Satoshi. '
              'FixedFloat will send the equivalent BTC to your on-chain address.\n\n'
              'Minimum: 15,000 sats   Maximum: 20,000,000 sats\n'
              'Fee: ~0.5% + network fee',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Amount (sats)',
              labelStyle: const TextStyle(color: Colors.white54),
              suffixText: 'sats',
              suffixStyle: const TextStyle(color: Colors.white54),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: color.withValues(alpha: 0.5)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: color),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.red),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.red),
              ),
            ),
            validator: (v) {
              final n = int.tryParse(v?.trim() ?? '');
              if (n == null) return 'Enter a number';
              if (n < kFixedFloatMinSats) return 'Minimum is $kFixedFloatMinSats sats';
              if (n > kFixedFloatMaxSats) return 'Maximum is $kFixedFloatMaxSats sats';
              return null;
            },
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _loading ? null : _createOrder,
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _loading
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Generate Lightning Invoice', style: TextStyle(fontSize: 16)),
          ),
          if (_status.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(_status, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54)),
          ],
        ],
      ),
    );
  }

  Widget _buildOrderView(Color color) {
    final order = _order!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Status bar
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _done
                ? Colors.green.withValues(alpha: 0.15)
                : _expired
                    ? Colors.red.withValues(alpha: 0.15)
                    : color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _done
                  ? Colors.green.withValues(alpha: 0.4)
                  : _expired
                      ? Colors.red.withValues(alpha: 0.4)
                      : color.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              if (_done)
                const Icon(Icons.check_circle, color: Colors.green, size: 20)
              else if (_expired)
                const Icon(Icons.error_outline, color: Colors.red, size: 20)
              else
                SizedBox(
                  width: 20, height: 20,
                  child: CircularProgressIndicator(color: color, strokeWidth: 2),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(_status, style: TextStyle(
                  color: _done ? Colors.green : _expired ? Colors.red : Colors.white70,
                  fontSize: 13,
                )),
              ),
              if (!_done && !_expired)
                Text(_formatCountdown(), style: TextStyle(color: color, fontFamily: 'monospace', fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(height: 20),

        if (_done) ...[
          Center(
            child: Column(
              children: [
                const Icon(Icons.check_circle_outline, color: Colors.green, size: 64),
                const SizedBox(height: 12),
                Text(
                  '${order.toAmountSats} sats received on-chain',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text('Order ID: ${order.id}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 32),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
        ] else if (_expired) ...[
          Center(
            child: Column(
              children: [
                const Icon(Icons.timer_off_outlined, color: Colors.red, size: 64),
                const SizedBox(height: 12),
                const Text('Order expired', style: TextStyle(color: Colors.white, fontSize: 18)),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => setState(() {
                    _order = null;
                    _expired = false;
                    _status = '';
                  }),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 32),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Try Again'),
                ),
              ],
            ),
          ),
        ] else ...[
          // Amount info
          Row(
            children: [
              Expanded(
                child: _infoCard('You pay', '${order.fromAmountSats} sats', 'via Lightning', color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _infoCard('You receive', '~${order.toAmountSats} sats', 'on-chain BTC', Colors.green),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // QR code
          const Text('Pay this Lightning invoice:', textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 12),
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: QrImageView(
                data: order.lightningInvoice,
                version: QrVersions.auto,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Invoice text
          GestureDetector(
            onTap: () => _copyToClipboard(order.lightningInvoice, 'Lightning invoice'),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF16213E),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: color.withValues(alpha: 0.3)),
              ),
              child: Text(
                order.lightningInvoice,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60, fontFamily: 'monospace', fontSize: 10),
              ),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () => _copyToClipboard(order.lightningInvoice, 'Lightning invoice'),
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copy Invoice'),
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Order ID: ${order.id}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
        ],
      ],
    );
  }

  Widget _infoCard(String label, String value, String sub, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.bold)),
          Text(sub, style: const TextStyle(color: Colors.white38, fontSize: 10)),
        ],
      ),
    );
  }
}
