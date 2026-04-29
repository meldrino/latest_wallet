// lib/screens/swap_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/wallet_provider.dart';
import '../services/swap_service.dart';

class SwapScreen extends StatefulWidget {
  final String fromTicker;

  const SwapScreen({super.key, required this.fromTicker});

  @override
  State<SwapScreen> createState() => _SwapScreenState();
}

class _SwapScreenState extends State<SwapScreen> {
  final _amountController = TextEditingController();
  final _focusNode = FocusNode();

  String get _toTicker => widget.fromTicker == 'XNO' ? 'BAN' : 'XNO';

  SwapEstimate? _estimate;
  bool _loadingEstimate = false;
  bool _swapping = false;
  String? _errorMessage;
  String? _successLink;

  @override
  void dispose() {
    _amountController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _fetchEstimate(double amount) async {
    if (amount <= 0) {
      setState(() { _estimate = null; });
      return;
    }
    setState(() { _loadingEstimate = true; _errorMessage = null; });
    try {
      final est = await SwapService.getEstimate(
        from: widget.fromTicker,
        to: _toTicker,
        amount: amount,
      );
      setState(() { _estimate = est; });
    } catch (e) {
      setState(() { _errorMessage = 'Could not get estimate: $e'; });
    } finally {
      setState(() { _loadingEstimate = false; });
    }
  }

  void _setAll() {
    final wallet = context.read<WalletProvider>();
    final cs = wallet.coin(widget.fromTicker);
    final balance = cs.account?.balance ?? BigInt.zero;
    if (balance == BigInt.zero) return;
    final formatted = cs.adapter.formatBalance(balance);
    _amountController.text = formatted;
    _fetchEstimate(double.tryParse(formatted) ?? 0);
  }

  Future<void> _executeSwap() async {
    final amountText = _amountController.text.trim();
    final amount = double.tryParse(amountText);
    if (amount == null || amount <= 0) {
      setState(() { _errorMessage = 'Enter a valid amount'; });
      return;
    }

    final wallet = context.read<WalletProvider>();
    final fromCs = wallet.coin(widget.fromTicker);
    final toCs = wallet.coin(_toTicker);

    final fromAddress = fromCs.address;
    final toAddress = toCs.address;

    if (fromAddress == null || toAddress == null) {
      setState(() { _errorMessage = 'Wallet addresses not available'; });
      return;
    }

    // Check balance
    final balance = fromCs.account?.balance ?? BigInt.zero;
    final amountRaw = fromCs.adapter.toRaw(amount);
    if (amountRaw > balance) {
      setState(() { _errorMessage = 'Insufficient balance'; });
      return;
    }

    // Confirm dialog
    final estimate = _estimate;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: const Text('Confirm Swap', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Text('You are sending', style: TextStyle(color: Colors.white38, fontSize: 13)),
            const SizedBox(height: 6),
            Text(
              '$amount ${widget.fromTicker}',
              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            const Icon(Icons.arrow_downward, color: Colors.white24, size: 20),
            const SizedBox(height: 8),
            const Text('You will receive approximately', style: TextStyle(color: Colors.white38, fontSize: 13)),
            const SizedBox(height: 6),
            Text(
              '${estimate?.amountTo.toStringAsFixed(4) ?? '?'} $_toTicker',
              style: const TextStyle(color: Colors.greenAccent, fontSize: 22, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            const Text(
              'This cannot be undone.',
              style: TextStyle(color: Colors.redAccent, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white38)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4A90E2), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Swap'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() { _swapping = true; _errorMessage = null; });

    try {
      // Create the order to get the payin address
      final order = await SwapService.createOrder(
        from: widget.fromTicker,
        to: _toTicker,
        amount: amount,
        toAddress: toAddress,
        fromAddress: fromAddress,
      );

      // Send funds to Nanswap's payin address
      await wallet.send(
        ticker: widget.fromTicker,
        toAddress: order.payinAddress,
        amount: amount,
      );

      setState(() { _successLink = order.fullLink; });
    } catch (e) {
      setState(() { _errorMessage = 'Swap failed: $e'; });
    } finally {
      setState(() { _swapping = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallet = context.watch<WalletProvider>();
    final fromCs = wallet.coin(widget.fromTicker);
    final color = Color(int.parse(fromCs.adapter.color.replaceFirst('#', '0xFF')));
    final balance = fromCs.account?.balance ?? BigInt.zero;
    final balanceFormatted = fromCs.adapter.formatBalance(balance);

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: Text(
          'Swap ${widget.fromTicker} → $_toTicker',
          style: const TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _successLink != null
          ? _SuccessView(
              fromTicker: widget.fromTicker,
              toTicker: _toTicker,
              link: _successLink!,
              onDone: () => Navigator.pop(context),
            )
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Balance indicator
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16213E),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: color.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Available',
                          style: const TextStyle(color: Colors.white38, fontSize: 13),
                        ),
                        Text(
                          '$balanceFormatted ${widget.fromTicker}',
                          style: TextStyle(color: color, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Amount input
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _amountController,
                          focusNode: _focusNode,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(color: Colors.white, fontSize: 20),
                          decoration: InputDecoration(
                            hintText: '0.00',
                            hintStyle: const TextStyle(color: Colors.white24),
                            labelText: 'Amount (${widget.fromTicker})',
                            labelStyle: const TextStyle(color: Colors.white38),
                            filled: true,
                            fillColor: const Color(0xFF16213E),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: color.withValues(alpha: 0.3)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: color.withValues(alpha: 0.3)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: color),
                            ),
                          ),
                          onChanged: (val) {
                            final amount = double.tryParse(val);
                            if (amount != null && amount > 0) {
                              _fetchEstimate(amount);
                            } else {
                              setState(() { _estimate = null; });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: color.withValues(alpha: 0.2),
                          foregroundColor: color,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _setAll,
                        child: const Text('All'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Estimate display
                  if (_loadingEstimate)
                    const Center(child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white38))
                  else if (_estimate != null)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16213E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('You receive ~', style: TextStyle(color: Colors.white38)),
                          Text(
                            '${_estimate!.amountTo.toStringAsFixed(4)} $_toTicker',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _errorMessage!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                      textAlign: TextAlign.center,
                    ),
                  ],

                  const Spacer(),

                  // Swap button
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: color,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _swapping ? null : _executeSwap,
                      child: _swapping
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              'Swap ${widget.fromTicker} → $_toTicker',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Powered by Nanswap',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white24, fontSize: 11),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
    );
  }
}

class _SuccessView extends StatelessWidget {
  final String fromTicker;
  final String toTicker;
  final String link;
  final VoidCallback onDone;

  const _SuccessView({
    required this.fromTicker,
    required this.toTicker,
    required this.link,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.check_circle_outline, color: Colors.greenAccent, size: 80),
          const SizedBox(height: 24),
          const Text(
            'Swap Initiated!',
            style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            'Your $fromTicker has been sent to Nanswap. $toTicker will arrive in your wallet shortly.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 32),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF16213E),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: onDone,
            child: const Text('Done', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
