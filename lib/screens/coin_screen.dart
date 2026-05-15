// lib/screens/coin_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/wallet_provider.dart';
import '../widgets/transaction_tile.dart';
import 'send_screen.dart';
import 'lightning_send_screen.dart';
import 'convert_screen.dart';
import 'receive_screen.dart';
import 'nft_screen.dart';
import 'swap_screen.dart';
import 'collectibles_screen.dart';
import 'ban_nft_screen.dart';
import 'ban_nft_screen.dart';

class CoinScreen extends StatefulWidget {
  final String ticker;
  const CoinScreen({super.key, required this.ticker});

  @override
  State<CoinScreen> createState() => _CoinScreenState();
}

class _CoinScreenState extends State<CoinScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<WalletProvider>(
      builder: (context, wallet, _) {
        final cs = wallet.coin(widget.ticker);
        final adapter = cs.adapter;
        final color = Color(int.parse(adapter.color.replaceFirst('#', '0xFF')));

        return Scaffold(
          backgroundColor: const Color(0xFF1A1A2E),
          body: Hero(
            tag: 'coin_${widget.ticker}',
            child: Material(
              color: Colors.transparent,
              child: NestedScrollView(
                headerSliverBuilder: (context, innerBoxIsScrolled) {
                  return [
                    SliverAppBar(
                      backgroundColor: const Color(0xFF16213E),
                      expandedHeight: 280,
                      pinned: true,
                      elevation: 0,
                      flexibleSpace: FlexibleSpaceBar(
                        background: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [color, color.withValues(alpha: 0.6)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: SafeArea(
                            child: _BalanceHeader(wallet: wallet, cs: cs, color: color),
                          ),
                        ),
                        title: Text(
                          innerBoxIsScrolled ? adapter.coinName : '',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                        centerTitle: true,
                      ),
                      actions: [
                        IconButton(
                          icon: wallet.isRefreshing
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.refresh, color: Colors.white),
                          onPressed: wallet.isRefreshing ? null : () => wallet.refresh(ticker: widget.ticker),
                        ),
                      ],
                    ),
                    SliverToBoxAdapter(
                      child: _ActionButtons(ticker: widget.ticker, color: color),
                    ),
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _SliverAppBarDelegate(
                        TabBar(
                          controller: _tabController,
                          indicatorColor: color,
                          labelColor: Colors.white,
                          unselectedLabelColor: Colors.white38,
                          indicatorWeight: 3,
                          tabs: const [
                            Tab(text: 'History'),
                            Tab(text: 'Info'),
                          ],
                        ),
                      ),
                    ),
                  ];
                },
                body: TabBarView(
                  controller: _tabController,
                  children: [
                    _TransactionList(wallet: wallet, ticker: widget.ticker),
                    _CoinInfo(ticker: widget.ticker),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BalanceHeader extends StatelessWidget {
  final WalletProvider wallet;
  final CoinState cs;
  final Color color;

  const _BalanceHeader({required this.wallet, required this.cs, required this.color});

  @override
  Widget build(BuildContext context) {
    final ticker = cs.adapter.ticker;
    final balance = wallet.formatBalance(ticker, cs.account?.balance);
    final fiat = wallet.formatFiatValue(ticker);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 60, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            cs.adapter.coinName,
            style: const TextStyle(color: Colors.white70, fontSize: 16),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$balance $ticker',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (fiat.isNotEmpty)
            Text(
              fiat,
              style: const TextStyle(color: Colors.white70, fontSize: 18),
            ),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: () {
              Clipboard.setData(ClipboardData(text: cs.address ?? ''));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Address copied')));
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      cs.address ?? '',
                      style: const TextStyle(color: Colors.white70, fontSize: 11, fontFamily: 'monospace'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.copy, color: Colors.white70, size: 14),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButtons extends StatelessWidget {
  final String ticker;
  final Color color;
  const _ActionButtons({required this.ticker, required this.color});

  @override
  Widget build(BuildContext context) {
    // TSATS has no collectibles button — only 3 buttons
    final bool isTsats = ticker == 'TSATS';
    final bool isSats = ticker == 'SATS';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Row(
        children: [
          _CircleAction(
            icon: Icons.send_rounded,
            label: 'Send',
            color: color,
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => (ticker == 'SATS' || ticker == 'TSATS')
                  ? LightningSendScreen(ticker: ticker)
                  : SendScreen(ticker: ticker),
            )),
          ),
          _CircleAction(
            icon: Icons.account_balance_wallet_rounded,
            label: 'Receive',
            color: color,
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => ReceiveScreen(ticker: ticker),
            )),
          ),
          _CircleAction(
            icon: Icons.swap_horiz_rounded,
            label: 'Swap',
            color: color,
            onTap: (ticker == 'XNO' || ticker == 'BAN')
                ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => SwapScreen(fromTicker: ticker)))
                : (ticker == 'SATS' || ticker == 'TSATS')
                    ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => ConvertScreen(ticker: ticker)))
                    : () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Swap not available for this coin'))),
          ),
          // 4th button: varies by coin
          if (isSats)
            _CircleAction(
              icon: Icons.auto_awesome,
              label: 'Collectibles',
              color: color,
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => const CollectiblesScreen(),
              )),
            )
          else if (ticker == 'XNO')
            _CircleAction(
              icon: Icons.grid_view_rounded,
              label: 'NFTs',
              color: color,
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => NftScreen(ticker: ticker),
              )),
            )
          else if (ticker == 'BAN')
            _CircleAction(
              icon: Icons.grid_view_rounded,
              label: 'NFTs',
              color: color,
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => const BanNftScreen(),
              )),
            )
          // TSATS: no 4th button — leave the row with 3 items
        ],
      ),
    );
  }
}

class _CircleAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _CircleAction({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFF16213E),
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.2)),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _CoinInfo extends StatelessWidget {
  final String ticker;
  const _CoinInfo({required this.ticker});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('Coin info coming soon',
          style: TextStyle(color: Colors.white38)),
    );
  }
}

class _TransactionList extends StatelessWidget {
  final WalletProvider wallet;
  final String ticker;
  const _TransactionList({required this.wallet, required this.ticker});

  @override
  Widget build(BuildContext context) {
    final cs = wallet.coin(ticker);
    if (wallet.isRefreshing && cs.transactions.isEmpty) return const Center(child: CircularProgressIndicator(color: Color(0xFF4A90E2)));
    if (cs.transactions.isEmpty) return const Center(child: Text('No transactions yet', style: TextStyle(color: Colors.white38)));

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: cs.transactions.length,
      itemBuilder: (_, i) => TransactionTile(
        tx: cs.transactions[i],
        adapter: cs.adapter,
        formatBalance: (raw) => wallet.formatBalance(ticker, raw),
        ticker: ticker,
      ),
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  _SliverAppBarDelegate(this._tabBar);
  final TabBar _tabBar;
  @override
  double get minExtent => _tabBar.preferredSize.height;
  @override
  double get maxExtent => _tabBar.preferredSize.height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(color: const Color(0xFF1A1A2E), child: _tabBar);
  }
  @override
  bool shouldRebuild(_SliverAppBarDelegate oldDelegate) => false;
}
