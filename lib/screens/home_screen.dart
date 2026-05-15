// lib/screens/home_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/wallet_provider.dart';
import 'coin_screen.dart';
import 'settings_screen.dart';
import 'nft_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<WalletProvider>(
      builder: (context, wallet, _) {
        double totalValue = 0;
        for (final cs in wallet.orderedCoins) {
          totalValue += cs.fiatValue;
        }

        return Scaffold(
          backgroundColor: const Color(0xFF1A1A2E),
          appBar: AppBar(
            backgroundColor: const Color(0xFF16213E),
            elevation: 0,
            title: const Text('Meldrino Wallet',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            actions: [
              IconButton(
                icon: const Icon(Icons.collections_outlined, color: Colors.white70),
                tooltip: 'NFTs',
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const NftScreen())),
              ),
              IconButton(
                icon: const Icon(Icons.settings_outlined, color: Colors.white70),
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen())),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => wallet.refresh(),
            color: const Color(0xFF4A90E2),
            backgroundColor: const Color(0xFF16213E),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Total Balance Card
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16213E),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Total Balance',
                        style: TextStyle(color: Colors.white54, fontSize: 14),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        totalValue == 0
                            ? '${wallet.currentCurrencySymbol}0.00'
                            : totalValue < 0.01
                                ? '${wallet.currentCurrencySymbol}${totalValue.toStringAsFixed(4)}'
                                : '${wallet.currentCurrencySymbol}${totalValue.toStringAsFixed(2)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Receive Status (if any)
                if (wallet.receiveStatus != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: wallet.receiveStatus!.startsWith('Receive error')
                            ? Colors.red.withValues(alpha: 0.15)
                            : const Color(0xFF4A90E2).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white54),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              wallet.receiveStatus!,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Section Title
                const Text(
                  'Your Assets',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),

                // Assets List
                ...wallet.orderedCoins.map((cs) => _CoinCard(
                      coinState: cs,
                      wallet: wallet,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CoinScreen(ticker: cs.adapter.ticker),
                        ),
                      ),
                    )),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CoinCard extends StatelessWidget {
  final CoinState coinState;
  final WalletProvider wallet;
  final VoidCallback onTap;

  const _CoinCard({
    required this.coinState,
    required this.wallet,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final adapter = coinState.adapter;
    final ticker = adapter.ticker;
    final balance = wallet.formatBalance(ticker, coinState.account?.balance);
    final fiat = wallet.formatFiatValue(ticker);
    final color = Color(int.parse(adapter.color.replaceFirst('#', '0xFF')));

    String iconPath = 'assets/icon.png';
    if (ticker == 'XNO' || ticker == 'NANO') iconPath = 'assets/nano.png';
    else if (ticker == 'BAN') iconPath = 'assets/banano.png';
    else if (ticker == 'SATS') iconPath = 'assets/sats.png';
    else if (ticker == 'TSATS') iconPath = 'assets/sats.png';
    else if (ticker == 'VRSC') iconPath = 'assets/vrsc.png';

    return Hero(
      tag: 'coin_$ticker',
      child: Material(
        color: Colors.transparent,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF16213E),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                  child: ClipOval(
                    child: ColorFiltered(
                      colorFilter: ticker == 'TSATS'
                          ? const ColorFilter.matrix(<double>[
                              0.2126, 0.7152, 0.0722, 0, 0,
                              0.2126, 0.7152, 0.0722, 0, 0,
                              0.2126, 0.7152, 0.0722, 0, 0,
                              0,      0,      0,      1, 0,
                            ])
                          : const ColorFilter.mode(
                              Colors.transparent, BlendMode.dst),
                      child: Image.asset(
                        iconPath,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) => Center(
                          child: Text(
                            ticker[0],
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 20,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        adapter.coinName,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        fiat.isNotEmpty ? fiat : '\$0.00',
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      balance,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (coinState.account != null &&
                        coinState.account!.pending > BigInt.zero)
                      Text(
                        '+ ${wallet.formatBalance(ticker, coinState.account!.pending)} pending',
                        style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                            fontStyle: FontStyle.italic),
                      ),
                    Text(
                      ticker,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right, color: Colors.white54, size: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
