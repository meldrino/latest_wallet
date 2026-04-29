// lib/screens/boltz_receive_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/boltz_service.dart';
import '../services/wallet_provider.dart';

class BoltzReceiveScreen extends StatefulWidget {
  const BoltzReceiveScreen({super.key});

  @override
  State<BoltzReceiveScreen> createState() => _BoltzReceiveScreenState();
}

class _BoltzReceiveScreenState extends State<BoltzReceiveScreen> {
  static const Color _btcColor = Color(0xFFF7931A);

  final _amountController = TextEditingController();
  final _boltz = BoltzService();

  BoltzLimits? _limits;
  bool _loadingLimits = true;
  bool _creating = false;
  String? _limitsError;

  @override
  void initState() {
    super.initState();
    _fetchLimits();
    _boltz.swapState.addListener(_onSwapStateChange);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _boltz.swapState.removeListener(_onSwapStateChange);
    _boltz.dispose();
    super.dispose();
  }

  void _onSwapStateChange() {
    if (!mounted) return;
    final state = _boltz.swapState.value;
    if (state == null) return;
    setState(() {});

    if (state.status == BoltzSwapStatus.complete) {
      // Refresh wallet balance after a short delay
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          context.read<WalletProvider>().refresh(ticker: 'SATS');
        }
      });
    }
  }

  Future<void> _fetchLimits() async {
    setState(() {
      _loadingLimits = true;
      _limitsError = null;
    });
    try {
      final limits = await BoltzService.getLimits();
      if (mounted) {
        setState(() {
          _limits = limits;
          _loadingLimits = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _limitsError = 'Could not load Boltz limits: $e';
          _loadingLimits = false;
        });
      }
    }
  }

  Future<void> _generateInvoice() async {
    final amtText = _amountController.text.trim();
    final amtSats = int.tryParse(amtText);
    if (amtSats == null || amtSats <= 0) {
      _showSnack('Enter a valid amount in sats');
      return;
    }
    if (_limits != null) {
      if (amtSats < _limits!.minSats) {
        _showSnack('Minimum is ${_limits!.minSats} sats');
        return;
      }
      if (amtSats > _limits!.maxSats) {
        _showSnack('Maximum is ${_limits!.maxSats} sats');
        return;
      }
    }

    setState(() => _creating = true);
    try {
      final wallet = context.read<WalletProvider>();
      final mnemonic = await wallet.getMnemonic();
      if (mnemonic == null) throw Exception('No mnemonic available');
      final address = wallet.coin('SATS').address;
      if (address == null || address.isEmpty) throw Exception('No Bitcoin address available');

      await _boltz.createSwap(
        mnemonic: mnemonic,
        claimAddress: address,
        amountSats: amtSats,
      );
    } catch (e) {
      if (mounted) {
        _showSnack('Error: $e');
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: const Text('Receive via Lightning', style: TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final swap = _boltz.swapState.value;

    // If a swap is active, show the swap UI
    if (swap != null) {
      return _buildSwapUI(swap);
    }

    // Otherwise show the amount entry form
    return _buildAmountForm();
  }

  Widget _buildAmountForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Info banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _btcColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _btcColor.withValues(alpha: 0.3)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '⚡ Boltz Reverse Swap',
                style: TextStyle(color: _btcColor, fontWeight: FontWeight.bold, fontSize: 15),
              ),
              SizedBox(height: 6),
              Text(
                'Generates a Lightning invoice. Pay it from Wallet of Satoshi — '
                'Boltz locks BTC on-chain, and the app claims it to your bc1p address automatically.',
                style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),

        // Fee info
        if (_loadingLimits)
          const Center(child: CircularProgressIndicator(color: _btcColor))
        else if (_limitsError != null) ...[
          Text(_limitsError!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _fetchLimits,
            style: OutlinedButton.styleFrom(foregroundColor: _btcColor, side: const BorderSide(color: _btcColor)),
            child: const Text('Retry'),
          ),
        ] else if (_limits != null) ...[
          _feeRow('Min', '${_limits!.minSats} sats'),
          _feeRow('Max', '${_limits!.maxSats.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},')} sats'),
          _feeRow('Service fee', '${_limits!.feePct}%'),
          _feeRow('Miner fee (approx)', '${_limits!.minerFeeSats} sats'),
        ],
        const SizedBox(height: 24),

        // Amount input
        const Text('Amount to receive (sats)',
            style: TextStyle(color: Colors.white70, fontSize: 14)),
        const SizedBox(height: 8),
        TextField(
          controller: _amountController,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: Colors.white, fontSize: 20),
          decoration: InputDecoration(
            hintText: _limits != null ? '${_limits!.minSats}–${_limits!.maxSats}' : 'e.g. 50000',
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: const Color(0xFF16213E),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: _btcColor.withValues(alpha: 0.4)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: _btcColor.withValues(alpha: 0.3)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _btcColor),
            ),
            suffixText: 'sats',
            suffixStyle: const TextStyle(color: Colors.white54),
          ),
        ),
        const SizedBox(height: 28),

        ElevatedButton.icon(
          onPressed: (_creating || _loadingLimits || _limitsError != null)
              ? null
              : _generateInvoice,
          icon: _creating
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Icon(Icons.bolt),
          label: Text(_creating ? 'Creating swap...' : 'Generate Lightning Invoice'),
          style: ElevatedButton.styleFrom(
            backgroundColor: _btcColor,
            foregroundColor: Colors.white,
            disabledBackgroundColor: _btcColor.withValues(alpha: 0.4),
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ],
    );
  }

  Widget _feeRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 13)),
          Text(value, style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildSwapUI(BoltzSwapState swap) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Status indicator
        _buildStatusBanner(swap),
        const SizedBox(height: 24),

        // Show QR and invoice while waiting for payment
        if (swap.status == BoltzSwapStatus.created) ...[
          const Text(
            'Pay this Lightning invoice from Wallet of Satoshi:',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 16),
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(
                data: swap.invoice,
                version: QrVersions.auto,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: () {
              Clipboard.setData(ClipboardData(text: swap.invoice));
              _showSnack('Invoice copied');
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF16213E),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _btcColor.withValues(alpha: 0.3)),
              ),
              child: Text(
                '${swap.invoice.substring(0, 40)}...${swap.invoice.substring(swap.invoice.length - 10)}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54, fontFamily: 'monospace', fontSize: 11),
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: swap.invoice));
              _showSnack('Invoice copied');
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy Invoice'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _btcColor,
              side: const BorderSide(color: _btcColor),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 20),
          _feeRow('You will receive', '${swap.onchainAmountSats} sats (on-chain)'),
          _feeRow('Swap ID', swap.id),
        ],

        // Success state
        if (swap.status == BoltzSwapStatus.complete) ...[
          const SizedBox(height: 16),
          const Icon(Icons.check_circle, color: Colors.greenAccent, size: 64),
          const SizedBox(height: 16),
          Text(
            '${swap.onchainAmountSats} sats received!',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
          ),
          if (swap.claimTxId != null) ...[
            const SizedBox(height: 8),
            Text(
              'Claim TX: ${swap.claimTxId}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'monospace'),
            ),
          ],
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.greenAccent,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Done', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],

        // Failed/expired state
        if (swap.status == BoltzSwapStatus.failed || swap.status == BoltzSwapStatus.expired) ...[
          const SizedBox(height: 16),
          Text(
            swap.errorMessage ?? (swap.status == BoltzSwapStatus.expired ? 'Swap expired' : 'Swap failed'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.redAccent, fontSize: 15),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: _btcColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Try Again'),
          ),
        ],
      ],
    );
  }

  Widget _buildStatusBanner(BoltzSwapState swap) {
    final (color, icon, text) = switch (swap.status) {
      BoltzSwapStatus.created => (Colors.white24, Icons.schedule, 'Waiting for Lightning payment...'),
      BoltzSwapStatus.mempool => (Colors.blueAccent, Icons.lock_clock, 'Payment received — claiming on-chain...'),
      BoltzSwapStatus.claiming => (Colors.orange, Icons.pending, 'Broadcasting claim transaction...'),
      BoltzSwapStatus.complete => (Colors.greenAccent, Icons.check_circle, 'Complete!'),
      BoltzSwapStatus.expired => (Colors.redAccent, Icons.timer_off, 'Swap expired'),
      BoltzSwapStatus.failed => (Colors.redAccent, Icons.error_outline, 'Failed'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          if (swap.status == BoltzSwapStatus.created || swap.status == BoltzSwapStatus.claiming)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(color: _btcColor, strokeWidth: 2),
            )
          else
            Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 14))),
        ],
      ),
    );
  }
}
