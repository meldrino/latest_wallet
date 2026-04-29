// lib/screens/delete_wallet_screen.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/wallet_provider.dart';

class DeleteWalletScreen extends StatefulWidget {
  const DeleteWalletScreen({super.key});

  @override
  State<DeleteWalletScreen> createState() => _DeleteWalletScreenState();
}

class _DeleteWalletScreenState extends State<DeleteWalletScreen> {
  int _step = 1;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Delete Wallet', style: TextStyle(color: Colors.red)),
      ),
      body: _step == 1 ? _buildStepOne() : _buildStepTwo(),
    );
  }

  Widget _buildStepOne() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 40),
          const Icon(Icons.warning_rounded, color: Colors.red, size: 72),
          const SizedBox(height: 32),
          const Text(
            'This is probably a terrible idea.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'If you press the button below you will irreversibly delete your wallet from this device. Your funds will be gone forever unless you have backed up your seed phrase.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 15, height: 1.6),
          ),
          const Spacer(),
          ElevatedButton(
            onPressed: () => setState(() => _step = 2),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.withValues(alpha: 0.15),
              foregroundColor: Colors.red,
              side: const BorderSide(color: Colors.red),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('I want to proceed', style: TextStyle(fontSize: 16)),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white70,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            child: const Text('Take me back to safety'),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildStepTwo() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 40),
          const Icon(Icons.dangerous_rounded, color: Colors.red, size: 72),
          const SizedBox(height: 32),
          const Text(
            'Are you absolutely sure?',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.red,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'There is no undo. No recovery. No support ticket that can help you. Your seed phrase is the only way back.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 15, height: 1.6),
          ),
          const Spacer(),
          ElevatedButton(
            onPressed: () {
              context.read<WalletProvider>().deleteWallet();
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Yes, delete everything', style: TextStyle(fontSize: 16)),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white70,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            child: const Text('No, get me out of here'),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
