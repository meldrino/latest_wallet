// lib/main.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'services/wallet_provider.dart';
import 'screens/home_screen.dart';
import 'screens/setup_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NanoWalletApp());
}

class NanoWalletApp extends StatelessWidget {
  const NanoWalletApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => WalletProvider(),
      child: MaterialApp(
        title: 'NanoWallet',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.dark(
            primary: const Color(0xFF4A90E2),
            surface: const Color(0xFF1A1A2E),
          ),
          scaffoldBackgroundColor: const Color(0xFF1A1A2E),
          fontFamily: 'sans-serif',
        ),
        home: const _RootRouter(),
      ),
    );
  }
}

class _RootRouter extends StatelessWidget {
  const _RootRouter();

  @override
  Widget build(BuildContext context) {
    return Consumer<WalletProvider>(
      builder: (context, wallet, _) {
        switch (wallet.state) {
          case WalletState.loading:
            return const Scaffold(
              backgroundColor: Color(0xFF1A1A2E),
              body: Center(
                child: CircularProgressIndicator(color: Color(0xFF4A90E2)),
              ),
            );
          case WalletState.noWallet:
            return const SetupScreen();
          case WalletState.ready:
            return const HomeScreen();
          case WalletState.error:
            return Scaffold(
              backgroundColor: const Color(0xFF1A1A2E),
              body: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline,
                        color: Colors.red, size: 48),
                    const SizedBox(height: 16),
                    Text(wallet.errorMessage ?? 'Unknown error',
                        style: const TextStyle(color: Colors.white70)),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => wallet.refresh(),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
        }
      },
    );
  }
}
