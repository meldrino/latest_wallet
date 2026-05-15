// lib/screens/receive_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/wallet_provider.dart';
import 'faucet_screen.dart';
import 'lightning_receive_screen.dart';

class ReceiveScreen extends StatefulWidget {
  final String ticker;
  const ReceiveScreen({super.key, required this.ticker});

  @override
  State<ReceiveScreen> createState() => _ReceiveScreenState();
}

class _ReceiveScreenState extends State<ReceiveScreen> {
  bool get _isSats => widget.ticker == 'SATS';

  @override
  Widget build(BuildContext context) {
    final wallet = context.watch<WalletProvider>();
    final cs = wallet.coin(widget.ticker);
    final color = Color(int.parse(cs.adapter.color.replaceFirst('#', '0xFF')));

    if (_isSats) {
      return _buildSatsReceive(context);
    }

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: Text('Receive ${cs.adapter.ticker}',
            style: const TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _buildAddressReceive(context, cs, color),
    );
  }

  Widget _buildSatsReceive(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: const Text('Receive Sats',
            style: TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 40),
            ElevatedButton.icon(
              onPressed: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const LightningReceiveScreen(ticker: 'SATS'),
                  ),
                );
                if (result == true && mounted) {
                  context.read<WalletProvider>().refresh(ticker: 'SATS');
                }
              },
              icon: const Icon(Icons.bolt, size: 18),
              label: const Text('Receive via Lightning'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF9157FF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddressReceive(BuildContext context, dynamic cs, Color color) {
    final address = cs.address ?? '';
    final hasAddress = address.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => FaucetScreen(
                              ticker: widget.ticker, showGames: false))),
                  icon: const Icon(Icons.water_drop_outlined, size: 16),
                  label: const Text('Faucets'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: color,
                    side: BorderSide(color: color),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => FaucetScreen(
                              ticker: widget.ticker, showGames: true))),
                  icon: const Icon(Icons.sports_esports_outlined, size: 16),
                  label: const Text('Games'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: color,
                    side: BorderSide(color: color),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Your ${cs.adapter.coinName} Address',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
                const SizedBox(height: 20),
                if (!hasAddress)
                  const Center(
                      child: Padding(
                    padding: EdgeInsets.all(40),
                    child: Column(children: [
                      CircularProgressIndicator(color: Color(0xFFF7931A)),
                      SizedBox(height: 16),
                      Text('Deriving address...',
                          style: TextStyle(color: Colors.white54)),
                    ]),
                  ))
                else ...[
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16)),
                      child: QrImageView(
                          data: address,
                          version: QrVersions.auto,
                          size: 200,
                          backgroundColor: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 36),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: address));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('Address copied to clipboard')));
                    },
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16213E),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: color.withValues(alpha: 0.3)),
                      ),
                      child: Text(address,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontFamily: 'monospace',
                              fontSize: 11,
                              height: 1.6)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: address));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('Address copied to clipboard')));
                    },
                    icon: const Icon(Icons.copy),
                    label: const Text('Copy Address'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
