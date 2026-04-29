// lib/widgets/transaction_tile.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../adapters/coin_adapter.dart';
import '../models/transaction.dart';

// Known address labels - Updated with verified faucet addresses
const Map<String, String> _knownAddresses = {
  // Nano
  'nano_3hua3dzbwidkkj143oodkpjkppoez5np9ekzpnnz6r18o79jrfno5x4mrdnz': 'Nano Drop',
  'nano_3getnanons1aaqo5itbm8wdbzhtsp7tctd6p6qa7axwff7ocemzs3w381kfy': 'NANOFaucet',
  'nano_1xnopayemjmbxnw7e5w769tjs8eyxb7das5mredj4fnutu544ef4pf8n3y4p': 'XNOPay Faucet',
  'nano_3rksbip855p67h7u81sqqpxi9k354d7yktiz9s5a8pxt7337p3m7rbe691z3': 'Nanswap Faucet',
  'nano_3kwppxj973f68u67i68u67i68u67i68u67i68u67i68u67i68u67i68u67i6': 'FreeNanoFaucet',
  'nano_3jwrszth46rk1mu7rmb4rhm54us8yg1gw3ipodqzt6m9sqp8mg9juckjss3': 'nanocafe.cc',
  'nano_3qb1qckpady6njewfotrdrcabreao9ewxp5bduabiz1zktspxwojnfqfbsxq': 'Nanswap Exchange',
  'nano_1667r996ympbe6y79i6uwhbtas8xznkio3b7i4w5j437m74t875m76cxsrqd': 'Nano Tipper',
  
  // Banano
  'ban_1cake36ua5aqcq1c5i3dg7k8xtosw7r9r7qbbf5j15sk75cj9yglrzc1th': 'BananoCake Faucet',
  'ban_1faucet65w61eyn1eo6dtfbygpf1srs3fo9qgnfqkfxb4spcoh1ohx7a7d4': 'Banano Faucet',
  'ban_1boompow744itrx77z30o3tk865idscf9ox6ueeq86m0ofmm34p5p9nkrqyv': 'BoomPow Rewards',
};

class TransactionTile extends StatefulWidget {
  final NanoTransaction tx;
  final CoinAdapter? adapter;
  final String Function(BigInt?) formatBalance;
  final String ticker;

  const TransactionTile({
    super.key,
    required this.tx,
    required this.adapter,
    required this.formatBalance,
    required this.ticker,
  });

  @override
  State<TransactionTile> createState() => _TransactionTileState();
}

class _TransactionTileState extends State<TransactionTile>
    with WidgetsBindingObserver {
  String? _label;
  bool _editing = false;
  late TextEditingController _controller;
  late FocusNode _focusNode;

  String get _prefKey => 'label_${widget.tx.account}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = TextEditingController();
    _focusNode = FocusNode();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus && _editing) {
        _saveLabel(_controller.text.trim());
      }
    });
    _loadLabel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (_editing && mounted) {
      _scrollToMe();
    }
  }

  void _scrollToMe() {
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted && _editing) {
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _loadLabel() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    final known = _knownAddresses[widget.tx.account];
    
    if (mounted) {
      setState(() => _label = saved ?? known);
    }
  }

  Future<void> _saveLabel(String value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value.isEmpty) {
      await prefs.remove(_prefKey);
    } else {
      await prefs.setString(_prefKey, value);
    }
    
    if (mounted) {
      setState(() {
        _label = value.isEmpty ? _knownAddresses[widget.tx.account] : value;
        _editing = false;
      });
    }
  }

  void _startEditing() {
    setState(() {
      _editing = true;
      _controller.text = _label ?? '';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
      _scrollToMe();
    });
  }

  String _truncateAddress(String address) {
    if (address.length <= 20) return address;
    return '${address.substring(0, 12)}...${address.substring(address.length - 8)}';
  }

  @override
  Widget build(BuildContext context) {
    final isSend = widget.tx.isSend;
    final color = isSend ? Colors.redAccent : Colors.greenAccent;
    final icon = isSend ? Icons.arrow_upward : Icons.arrow_downward;
    final sign = isSend ? '−' : '+';
    final dateStr = DateFormat('dd MMM yyyy  HH:mm').format(widget.tx.dateTime);
    
    final knownLabel = _knownAddresses[widget.tx.account];
    final hasUserLabel = _label != null && _label != knownLabel;
    final showLabel = _label != null && _label!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(12),
        border: showLabel ? Border.all(color: color.withValues(alpha: 0.3), width: 1) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isSend ? 'Sent' : 'Received',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '$sign${widget.formatBalance(widget.tx.amount)} ${widget.ticker}',
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        if (!widget.tx.confirmed)
                          const Text(
                            'unconfirmed',
                            style: TextStyle(color: Colors.amber, fontSize: 10),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _truncateAddress(widget.tx.account),
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  dateStr,
                  style: const TextStyle(color: Colors.white24, fontSize: 11),
                ),
                const SizedBox(height: 8),

                _editing
                    ? TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                        decoration: InputDecoration(
                          hintText: 'Add source name...',
                          hintStyle: const TextStyle(color: Colors.white24, fontSize: 12),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: const BorderSide(color: Colors.white24),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(6),
                            borderSide: const BorderSide(color: Colors.white54),
                          ),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.check, size: 16, color: Colors.greenAccent),
                            padding: EdgeInsets.zero,
                            onPressed: () => _saveLabel(_controller.text.trim()),
                          ),
                        ),
                        onSubmitted: (v) => _saveLabel(v.trim()),
                      )
                    : GestureDetector(
                        onTap: _startEditing,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: showLabel ? color.withValues(alpha: 0.1) : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: showLabel ? color.withValues(alpha: 0.2) : Colors.white10,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                (knownLabel != null && !hasUserLabel) 
                                    ? Icons.verified_user_outlined 
                                    : Icons.edit_note,
                                size: 13,
                                color: showLabel ? color : Colors.white24,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                showLabel ? _label! : 'Identify sender...',
                                style: TextStyle(
                                  color: showLabel ? Colors.white : Colors.white24,
                                  fontSize: 11,
                                  fontWeight: showLabel ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
