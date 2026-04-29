// lib/screens/send_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/wallet_provider.dart';

class SendScreen extends StatefulWidget {
  final String ticker;
  const SendScreen({super.key, required this.ticker});

  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  final _destinationController = TextEditingController();
  final _amountController = TextEditingController();
  bool _isSending = false;
  String? _errorMessage;
  String? _successHash;

  bool get _isLightning => widget.ticker == 'BTC';

  @override
  void dispose() {
    _destinationController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pasteAddress() async {
    final data = await Clipboard.getData('text/plain');
    if (data?.text != null) {
      setState(() {
        _destinationController.text = data!.text!.trim();
        _errorMessage = null;
      });
    }
  }

  void _setMaxAmount() {
    final wallet = context.read<WalletProvider>();
    final cs = wallet.coin(widget.ticker);
    final balance = cs.account?.balance ?? BigInt.zero;
    if (balance == BigInt.zero) return;
    
    final formatted = cs.adapter.formatBalance(balance);
    setState(() {
      _amountController.text = formatted;
      _errorMessage = null;
    });
  }

  Future<void> _confirmAndSend() async {
    final destination = _destinationController.text.trim();
    final amountStr = _amountController.text.trim();

    if (destination.isEmpty) {
      setState(() => _errorMessage = _isLightning ? 'Paste a BOLT11 invoice' : 'Enter an address');
      return;
    }

    if (!_isLightning && (amountStr.isEmpty || (double.tryParse(amountStr) ?? 0) <= 0)) {
      setState(() => _errorMessage = 'Enter a valid amount');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: const Text('Confirm Transaction', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('You are sending:', style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 4),
            Text(_isLightning ? 'Lightning Payment' : '$amountStr ${widget.ticker}',
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            const Text('To:', style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 4),
            Text(destination, style: const TextStyle(color: Colors.white60, fontSize: 11, fontFamily: 'monospace')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white38))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF4A90E2)),
            child: const Text('Confirm & Send'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      _performSend();
    }
  }

  Future<void> _performSend() async {
    setState(() {
      _isSending = true;
      _errorMessage = null;
      _successHash = null;
    });

    try {
      final wallet = context.read<WalletProvider>();
      final result = await wallet.send(
        ticker: widget.ticker,
        toAddress: _destinationController.text.trim(),
        amount: _isLightning ? 0 : double.parse(_amountController.text.trim()),
      );
      if (mounted) {
        setState(() {
          _successHash = result;
          _isSending = false;
        });
        _destinationController.clear();
        _amountController.clear();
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
    final cs = wallet.coin(widget.ticker);
    final color = Color(int.parse(cs.adapter.color.replaceFirst('#', '0xFF')));

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: Text(_isLightning ? 'Send BTC (Lightning)' : 'Send ${cs.adapter.ticker}', style: const TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const Color(0xFF16213E), borderRadius: BorderRadius.circular(12)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Available Balance', style: TextStyle(color: Colors.white54)),
                  Text(_isLightning ? wallet.formatLightningSats() : '${wallet.formatBalance(widget.ticker, cs.account?.balance)} ${cs.adapter.ticker}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_isLightning ? 'BOLT11 Invoice' : 'Recipient Address', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                TextButton.icon(
                  onPressed: _pasteAddress,
                  icon: const Icon(Icons.content_paste, size: 14),
                  label: const Text('Paste', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(foregroundColor: color, padding: EdgeInsets.zero, minimumSize: Size.zero),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _destinationController,
              style: const TextStyle(color: Colors.white, fontSize: 12),
              maxLines: _isLightning ? 4 : 1,
              decoration: InputDecoration(
                hintText: _isLightning ? 'lnbc...' : 'nano_... or ban_...',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: const Color(0xFF16213E),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 24),
            if (!_isLightning) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Amount to Send', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  TextButton(
                    onPressed: _setMaxAmount,
                    style: TextButton.styleFrom(foregroundColor: color, padding: EdgeInsets.zero, minimumSize: Size.zero),
                    child: const Text('Use Max', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  hintText: '0.00',
                  hintStyle: const TextStyle(color: Colors.white12),
                  filled: true,
                  fillColor: const Color(0xFF16213E),
                  suffixText: widget.ticker,
                  suffixStyle: const TextStyle(color: Colors.white38),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 24),
            ],
            if (_errorMessage != null)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.red.withValues(alpha: 0.3))),
                child: Text(_errorMessage!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
              ),
            if (_successHash != null)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.green.withValues(alpha: 0.3))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Transaction Successful!', style: TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(_successHash!, style: const TextStyle(color: Colors.white38, fontSize: 10, fontFamily: 'monospace')),
                  ],
                ),
              ),
            ElevatedButton(
              onPressed: _isSending ? null : _confirmAndSend,
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: _isSending
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text('Send ${widget.ticker}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}
