// lib/screens/faucet_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/wallet_provider.dart';

class Faucet {
  final String name;
  final String url;
  final String description;
  final int? cooldownMinutes;

  const Faucet({
    required this.name,
    required this.url,
    required this.description,
    this.cooldownMinutes,
  });
}

const List<Faucet> kNanoFaucets = [
  Faucet(
    name: 'Nano Drop',
    url: 'https://nanodrop.io/',
    description: 'Drop limit reached for your IP',
    cooldownMinutes: 60,
  ),
  Faucet(
    name: 'NANOFaucet',
    url: 'https://nano.lol.my.id',
    description: '0.0001 NANO — Spin every 45m',
    cooldownMinutes: 45,
  ),
  Faucet(
    name: 'XNOPay Faucet',
    url: 'https://faucet.xnopay.com/',
    description: '0.00001 NANO — 1 per day',
    cooldownMinutes: 1440,
  ),
  Faucet(
    name: 'Nanswap Faucet',
    url: 'https://nanswap.com/get-free-nano',
    description: '0.0001 NANO — 1 per day',
    cooldownMinutes: 1440,
  ),
  Faucet(
    name: 'nanocafe.cc',
    url: 'https://nanocafe.cc/',
    description: 'Reliable Nano faucet',
    cooldownMinutes: 60,
  ),
  Faucet(
    name: 'Prussia Faucet',
    url: 'https://faucet.prussia.dev/nano',
    description: 'Status: Faucet Dry',
    cooldownMinutes: 60,
  ),
  Faucet(
    name: 'FreeNanoFaucet',
    url: 'https://freenanofaucet.com/',
    description: '0.000123 NANO — 1 per hour',
    cooldownMinutes: 60,
  ),
  Faucet(
    name: 'XNOXNO',
    url: 'https://xnoxno.com/treasure/',
    description: 'Treasure Hunt (Request Blocked)',
    cooldownMinutes: 1440,
  ),
  Faucet(
    name: 'Howdy Little Crypto',
    url: 'https://howdylittlecrypto.com/faucet/',
    description: 'Weekly payouts',
    cooldownMinutes: 10080,
  ),
];

const List<Faucet> kNanoGames = [
  Faucet(
    name: 'Comet Trail',
    url: 'https://xno-aurora.space/',
    description: 'Rhythm game — earn nano',
    cooldownMinutes: null,
  ),
  Faucet(
    name: 'Fishing Frenzy',
    url: 'https://xno-fishing.space/',
    description: 'Multiplayer fishing, pays nano',
    cooldownMinutes: null,
  ),
  Faucet(
    name: 'WeNano',
    url: 'https://wenano.net/',
    description: 'Location-based spots (app)',
    cooldownMinutes: null,
  ),
];

const List<Faucet> kBananoFaucets = [
  Faucet(
    name: 'BananoFaucet.cc',
    url: 'https://bananofaucet.cc/',
    description: 'Weekly Banano distribution',
    cooldownMinutes: 10080,
  ),
  Faucet(
    name: 'MonkeyTalks',
    url: 'https://monkeytalks.cc/',
    description: 'On-chain chat with faucet',
    cooldownMinutes: 240,
  ),
  Faucet(
    name: 'Nanswap Banano Faucet',
    url: 'https://nanswap.com/get-free-banano',
    description: 'Daily Banano faucet',
    cooldownMinutes: 1440,
  ),
  Faucet(
    name: 'Prussia Banano Faucet',
    url: 'https://faucet.prussia.dev/banano',
    description: 'Small amount of BAN every hour',
    cooldownMinutes: 60,
  ),
  Faucet(
    name: 'Gorilla Faucet',
    url: 'https://gorillafaucet.com/',
    description: 'Claim BAN every 24 hours',
    cooldownMinutes: 1440,
  ),
];

const List<Faucet> kBananoGames = [
  Faucet(
    name: 'Banano Runner',
    url: 'https://bananorunner.com/',
    description: 'Run and collect BAN (periodic events)',
    cooldownMinutes: null,
  ),
  Faucet(
    name: 'Black Monkey',
    url: 'https://blackmonkey.banano.cc/',
    description: 'Finding the odd monkey out',
    cooldownMinutes: null,
  ),
  Faucet(
    name: 'JungleTV',
    url: 'https://jungletv.live/',
    description: 'Watch videos, earn BAN',
    cooldownMinutes: null,
  ),
];

class FaucetScreen extends StatefulWidget {
  final String ticker;
  final bool showGames;

  const FaucetScreen({
    super.key,
    required this.ticker,
    this.showGames = false,
  });

  @override
  State<FaucetScreen> createState() => _FaucetScreenState();
}

class _FaucetScreenState extends State<FaucetScreen> {
  Map<String, DateTime> _lastVisited = {};
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _loadLastVisited();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _loadLastVisited() async {
    final prefs = await SharedPreferences.getInstance();
    final Map<String, DateTime> loaded = {};
    final allItems = [...kNanoFaucets, ...kNanoGames, ...kBananoFaucets, ...kBananoGames];
    for (final f in allItems) {
      final ts = prefs.getInt('faucet_visited_${f.name}');
      if (ts != null) {
        loaded[f.name] = DateTime.fromMillisecondsSinceEpoch(ts);
      }
    }
    if (mounted) setState(() => _lastVisited = loaded);
  }

  Future<void> _markVisited(Faucet faucet) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    await prefs.setInt('faucet_visited_${faucet.name}', now.millisecondsSinceEpoch);
    if (mounted) setState(() => _lastVisited[faucet.name] = now);
  }

  Future<void> _openFaucet(Faucet faucet) async {
    final uri = Uri.parse(faucet.url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      await _markVisited(faucet);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open ${faucet.url}')),
        );
      }
    }
  }

  String? _cooldownStatus(Faucet faucet) {
    if (faucet.cooldownMinutes == null) return null;
    final last = _lastVisited[faucet.name];
    if (last == null) return '';
    final elapsed = DateTime.now().difference(last);
    final cooldown = Duration(minutes: faucet.cooldownMinutes!);
    if (elapsed >= cooldown) return '';
    final remaining = cooldown - elapsed;
    final h = remaining.inHours;
    final m = remaining.inMinutes % 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  bool _isReady(Faucet faucet) {
    final status = _cooldownStatus(faucet);
    return status == null || status.isEmpty;
  }

  List<Faucet> get _items {
    List<Faucet> baseList;
    if (widget.ticker == 'BAN') {
      baseList = widget.showGames ? kBananoGames : kBananoFaucets;
    } else {
      baseList = widget.showGames ? kNanoGames : kNanoFaucets;
    }

    final list = List<Faucet>.from(baseList);
    list.sort((a, b) {
      final aReady = _isReady(a);
      final bReady = _isReady(b);
      if (aReady && !bReady) return -1;
      if (!aReady && bReady) return 1;
      return 0;
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final wallet = context.read<WalletProvider>();
    final cs = wallet.coin(widget.ticker);
    final address = cs.address ?? '';
    final color = Color(int.parse(cs.adapter.color.replaceFirst('#', '0xFF')));

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: Text(
          '${cs.adapter.coinName} ${widget.showGames ? 'Games' : 'Faucets'}',
          style: const TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy, color: Colors.white, size: 20),
            tooltip: 'Copy ${cs.adapter.ticker} Address',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: address));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('${cs.adapter.ticker} address copied to clipboard')),
              );
            },
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _items.length,
        itemBuilder: (_, i) => _FaucetTile(
          faucet: _items[i],
          cooldownStatus: _cooldownStatus(_items[i]),
          isReady: _isReady(_items[i]),
          color: color,
          onTap: () => _openFaucet(_items[i]),
        ),
      ),
    );
  }
}

class _FaucetTile extends StatelessWidget {
  final Faucet faucet;
  final String? cooldownStatus;
  final bool isReady;
  final Color color;
  final VoidCallback onTap;

  const _FaucetTile({
    required this.faucet,
    required this.cooldownStatus,
    required this.isReady,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF16213E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isReady
                ? color.withValues(alpha: 0.4)
                : Colors.white12,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isReady ? Colors.greenAccent : Colors.white24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    faucet.name,
                    style: TextStyle(
                      color: isReady ? Colors.white : Colors.white54,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    faucet.description,
                    style: const TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (cooldownStatus != null && cooldownStatus!.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  cooldownStatus!,
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
              )
            else
              Icon(
                Icons.open_in_new,
                color: isReady ? color : Colors.white24,
                size: 16,
              ),
          ],
        ),
      ),
    );
  }
}
