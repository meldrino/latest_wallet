// lib/screens/convert_screen.dart
// Converts SATS → DOGE (via FixedFloat BTCLN→DOGE) → XNO or BAN (via Nanswap)
// The Lightning invoice from FixedFloat is paid automatically from the node.
// DOGE never touches the wallet — it goes directly from FixedFloat to Nanswap.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/wallet_provider.dart';
import '../services/fixedfloat_service.dart';
import '../services/nanswap_convert_service.dart';

class ConvertScreen extends StatefulWidget {
  /// Must be 'SATS' or 'TSATS'
  final String ticker;
  const ConvertScreen({super.key, required this.ticker});

  @override
  State<ConvertScreen> createState() => _ConvertScreenState();
}

class _ConvertScreenState extends State<ConvertScreen> {
  final _amountController = TextEditingController();

  String _toCurrency = 'XNO'; // XNO or BAN

  bool get _isTest => widget.ticker == 'TSATS';
  bool _quoting = false;
  double? _dogeEstimate;
  double? _nanoEstimate;
  String? _quoteError;
  Timer? _debounce;

  // Execution state
  bool _converting = false;
  String? _convertError;
  _ConvertStep _step = _ConvertStep.idle;
  String? _ffOrderId;
  String? _ffOrderToken;
  String? _nanswapOrderId;
  Timer? _pollTimer;

  // -1 means load failed, 0 means not yet loaded or genuinely zero
  int _spendableSats = 0;
  bool _loadError = false;
  String? _loadErrorMessage;
  double _minDoge = 12.13; // fallback, fetched on init

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _debounce?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final wallet = context.read<WalletProvider>();
    final svc = wallet.lightningServiceFor(widget.ticker);
    try {
      debugPrint('ConvertScreen: calling getSpendableSats() on ${widget.ticker}...');
      final spendable = await svc.getSpendableSats();
      debugPrint('ConvertScreen: getSpendableSats() returned $spendable');
      final minDoge = await NanswapConvertService.getMinDoge(toCurrency: _toCurrency);
      debugPrint('ConvertScreen: getMinDoge() returned $minDoge');
      if (mounted) {
        setState(() {
          _spendableSats = spendable;
          _minDoge = minDoge;
          _loadError = false;
          _loadErrorMessage = null;
        });
      }
    } catch (e) {
      debugPrint('ConvertScreen _loadInitialData ERROR: $e');
      if (mounted) {
        setState(() {
          _loadError = true;
          _loadErrorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _onAmountChanged(String val) {
    _debounce?.cancel();
    final sats = int.tryParse(val.trim());
    if (sats == null || sats <= 0) {
      setState(() {
        _dogeEstimate = null;
        _nanoEstimate = null;
        _quoteError = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 800), () => _fetchQuote(sats));
  }

  Future<void> _fetchQuote(int sats) async {
    setState(() {
      _quoting = true;
      _quoteError = null;
      _dogeEstimate = null;
      _nanoEstimate = null;
    });
    try {
      debugPrint('ConvertScreen: fetching FF quote for $sats sats...');
      final doge = await FixedFloatService.getPriceBtcLnToDoge(sats);
      debugPrint('ConvertScreen: FF quote = $doge DOGE');
      if (doge <= 0) throw Exception('FixedFloat returned zero DOGE');

      debugPrint('ConvertScreen: fetching Nanswap estimate for $doge DOGE → $_toCurrency...');
      final nano = await NanswapConvertService.getEstimate(
        dogeAmount: doge,
        toCurrency: _toCurrency,
      );
      debugPrint('ConvertScreen: Nanswap estimate = $nano $_toCurrency');

      if (mounted) {
        setState(() {
          _dogeEstimate = doge;
          _nanoEstimate = nano;
          _quoting = false;
        });
      }
    } catch (e) {
      debugPrint('ConvertScreen _fetchQuote ERROR: $e');
      if (mounted) {
        setState(() {
          _quoteError = e.toString().replaceFirst('Exception: ', '');
          _quoting = false;
        });
      }
    }
  }

  void _setMax() {
    if (_spendableSats <= 0) return;
    _amountController.text = _spendableSats.toString();
    _fetchQuote(_spendableSats);
  }

  Future<void> _confirmAndConvert() async {
    final sats = int.tryParse(_amountController.text.trim());
    if (sats == null || sats <= 0) {
      setState(() => _convertError = 'Enter a valid amount');
      return;
    }
    if (sats > _spendableSats) {
      setState(() => _convertError = 'Insufficient spendable balance');
      return;
    }
    if (_dogeEstimate == null || _nanoEstimate == null) {
      setState(() => _convertError = 'Get a quote first');
      return;
    }
    if (_dogeEstimate! < _minDoge) {
      setState(() => _convertError =
          'Too small: minimum is ${_minDoge.toStringAsFixed(2)} DOGE. Try more sats.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF16213E),
        title: const Text('Confirm Convert',
            style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const Text('You are sending',
                style: TextStyle(color: Colors.white38, fontSize: 13)),
            const SizedBox(height: 6),
            Text('$sats sats',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            const Icon(Icons.arrow_downward, color: Colors.white24, size: 20),
            const SizedBox(height: 4),
            Text('via DOGE (${_dogeEstimate!.toStringAsFixed(4)} DOGE)',
                style:
                    const TextStyle(color: Colors.white38, fontSize: 12)),
            const SizedBox(height: 8),
            const Icon(Icons.arrow_downward, color: Colors.white24, size: 20),
            const SizedBox(height: 8),
            const Text('You will receive approximately',
                style: TextStyle(color: Colors.white38, fontSize: 13)),
            const SizedBox(height: 6),
            Text(
              '${_nanoEstimate!.toStringAsFixed(4)} $_toCurrency',
              style: const TextStyle(
                  color: Colors.greenAccent,
                  fontSize: 22,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Text('This cannot be undone.',
                style: TextStyle(color: Colors.redAccent, fontSize: 12)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel',
                style: TextStyle(color: Colors.white38)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF9157FF),
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Convert'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await _executeConvert(sats);
  }

  Future<void> _executeConvert(int sats) async {
    final wallet = context.read<WalletProvider>();
    final lnSvc = wallet.lightningServiceFor(widget.ticker);

    setState(() {
      _converting = true;
      _convertError = null;
      _step = _ConvertStep.creatingNanswap;
    });

    try {
      // Step 1: Get user's destination address
      final cs = wallet.coin(_toCurrency);
      final toAddress = cs.address;
      debugPrint('ConvertScreen: destination $_toCurrency address = $toAddress');
      if (toAddress == null || toAddress.isEmpty) {
        throw Exception('$_toCurrency wallet address not available');
      }

      // Step 2: Create Nanswap order to get a unique DOGE deposit address
      setState(() => _step = _ConvertStep.creatingNanswap);
      debugPrint('ConvertScreen: creating Nanswap order ${_dogeEstimate!} DOGE → $_toCurrency...');
      final nanswapOrder = await NanswapConvertService.createOrder(
        dogeAmount: _dogeEstimate!,
        toCurrency: _toCurrency,
        toAddress: toAddress,
      );
      debugPrint('ConvertScreen: Nanswap order ID = ${nanswapOrder.id}');
      debugPrint('ConvertScreen: Nanswap DOGE deposit address = ${nanswapOrder.dogeDepositAddress}');
      if (nanswapOrder.dogeDepositAddress.isEmpty) {
        throw Exception('Nanswap returned empty DOGE deposit address');
      }
      _nanswapOrderId = nanswapOrder.id;
      if (mounted) setState(() {}); // trigger rebuild to show order IDs

      // Step 3: Create FixedFloat BTCLN→DOGE order using Nanswap's DOGE address
      setState(() => _step = _ConvertStep.creatingFixedFloat);
      debugPrint('ConvertScreen: creating FF order $sats sats → DOGE at ${nanswapOrder.dogeDepositAddress}...');
      final ffOrder = await FixedFloatService.createOrderDoge(
        amountSats: sats,
        toAddress: nanswapOrder.dogeDepositAddress,
      );
      _ffOrderId = ffOrder.id;
      _ffOrderToken = ffOrder.token;
      debugPrint('ConvertScreen: FF order ID = ${ffOrder.id}');
      debugPrint('ConvertScreen: FF order token = ${ffOrder.token}');
      debugPrint('ConvertScreen: FF Lightning invoice = ${ffOrder.lightningInvoice}');
      if (mounted) setState(() {}); // trigger rebuild to show order IDs

      // Step 4: Pay the FixedFloat Lightning invoice from our node
      setState(() => _step = _ConvertStep.payingInvoice);
      debugPrint('ConvertScreen: paying Lightning invoice...');
      await lnSvc.sendPayment(ffOrder.lightningInvoice);
      debugPrint('ConvertScreen: Lightning invoice paid successfully');

      // Step 5: Poll for completion
      setState(() => _step = _ConvertStep.waitingFixedFloat);
      _startPolling();
    } catch (e) {
      debugPrint('ConvertScreen _executeConvert ERROR: $e');
      if (mounted) {
        setState(() {
          _convertError = e.toString().replaceFirst('Exception: ', '');
          _converting = false;
          _step = _ConvertStep.idle;
        });
      }
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (_ffOrderId == null || _ffOrderToken == null) return;
      try {
        // Poll FixedFloat
        if (_step == _ConvertStep.waitingFixedFloat ||
            _step == _ConvertStep.waitingNanswap) {
          final ffOrder = await FixedFloatService.getOrder(
            id: _ffOrderId!,
            token: _ffOrderToken!,
          );
          debugPrint('ConvertScreen poll: FF status = ${ffOrder.status}');
          if (ffOrder.status == 'DONE' || ffOrder.status == 'WITHDRAW') {
            if (mounted) setState(() => _step = _ConvertStep.waitingNanswap);
          } else if (ffOrder.status == 'EXPIRED' ||
              ffOrder.status == 'EMERGENCY') {
            _pollTimer?.cancel();
            if (mounted) {
              setState(() {
                _convertError =
                    'FixedFloat order ${ffOrder.status.toLowerCase()}. FF order ID: $_ffOrderId';
                _converting = false;
                _step = _ConvertStep.idle;
              });
            }
            return;
          }
        }

        // Poll Nanswap
        if (_step == _ConvertStep.waitingNanswap && _nanswapOrderId != null) {
          final status = await NanswapConvertService.getOrderStatus(_nanswapOrderId!);
          debugPrint('ConvertScreen poll: Nanswap status = $status');
          if (status == 'finished') {
            _pollTimer?.cancel();
            if (mounted) {
              setState(() => _step = _ConvertStep.done);
              await context.read<WalletProvider>().refresh(ticker: _toCurrency);
            }
          } else if (status == 'failed' || status == 'refunded') {
            _pollTimer?.cancel();
            if (mounted) {
              setState(() {
                _convertError = 'Nanswap swap $status. Nanswap order ID: $_nanswapOrderId';
                _converting = false;
                _step = _ConvertStep.idle;
              });
            }
          }
        }
      } catch (e) {
        debugPrint('ConvertScreen poll ERROR: $e');
        // Keep polling silently on transient errors
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF16213E),
        title: Text(
          _isTest ? 'Convert Sats (Signet)' : 'Convert Sats',
          style: const TextStyle(color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _step == _ConvertStep.done
          ? _buildDone()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Signet warning
                  if (_isTest) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: Colors.orange.withValues(alpha: 0.4)),
                      ),
                      child: const Text(
                        '⚠️  SIGNET TEST MODE — no real funds involved.',
                        style: TextStyle(color: Colors.orange, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Balance card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: const Color(0xFF16213E),
                        borderRadius: BorderRadius.circular(12)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Spendable Balance',
                                style: TextStyle(color: Colors.white54)),
                            _loadError
                                ? const Text('Load failed',
                                    style: TextStyle(
                                        color: Colors.redAccent,
                                        fontWeight: FontWeight.bold))
                                : Text('$_spendableSats sats',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold)),
                          ],
                        ),
                        if (_loadError && _loadErrorMessage != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _loadErrorMessage!,
                            style: const TextStyle(
                                color: Colors.redAccent, fontSize: 11),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _loadInitialData,
                            style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFF9157FF),
                                padding: EdgeInsets.zero,
                                minimumSize: Size.zero),
                            child: const Text('Retry',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Destination currency selector
                  const Text('Convert to',
                      style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _CurrencyChip(
                        label: 'XNO',
                        selected: _toCurrency == 'XNO',
                        onTap: () {
                          setState(() => _toCurrency = 'XNO');
                          final sats =
                              int.tryParse(_amountController.text.trim());
                          if (sats != null && sats > 0) _fetchQuote(sats);
                        },
                      ),
                      const SizedBox(width: 12),
                      _CurrencyChip(
                        label: 'BAN',
                        selected: _toCurrency == 'BAN',
                        onTap: () {
                          setState(() => _toCurrency = 'BAN');
                          final sats =
                              int.tryParse(_amountController.text.trim());
                          if (sats != null && sats > 0) _fetchQuote(sats);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Amount input
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Amount (sats)',
                          style:
                              TextStyle(color: Colors.white70, fontSize: 13)),
                      TextButton(
                        onPressed: _setMax,
                        style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF9157FF),
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero),
                        child: const Text('Use Max',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _amountController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold),
                    onChanged: _onAmountChanged,
                    decoration: InputDecoration(
                      hintText: '0',
                      hintStyle: const TextStyle(color: Colors.white12),
                      filled: true,
                      fillColor: const Color(0xFF16213E),
                      suffixText: 'sats',
                      suffixStyle: const TextStyle(color: Colors.white38),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Quote display
                  if (_quoting)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF9157FF)),
                      ),
                    )
                  else if (_quoteError != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: Colors.red.withValues(alpha: 0.3))),
                      child: Text(_quoteError!,
                          style: const TextStyle(
                              color: Colors.redAccent, fontSize: 13)),
                    )
                  else if (_dogeEstimate != null && _nanoEstimate != null) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                          color: const Color(0xFF16213E),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white12)),
                      child: Column(
                        children: [
                          _QuoteRow(
                            label: 'via DOGE',
                            value:
                                '${_dogeEstimate!.toStringAsFixed(4)} DOGE',
                            color: Colors.white54,
                          ),
                          const Divider(color: Colors.white12, height: 20),
                          _QuoteRow(
                            label: 'You receive ~',
                            value:
                                '${_nanoEstimate!.toStringAsFixed(4)} $_toCurrency',
                            color: Colors.greenAccent,
                            bold: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Rate via FixedFloat + Nanswap · 0.5% + network fees',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white24, fontSize: 11),
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Order IDs (shown once available, helpful for tracking)
                  if (_nanswapOrderId != null || _ffOrderId != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white12)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Order IDs',
                              style: TextStyle(
                                  color: Colors.white38, fontSize: 11)),
                          const SizedBox(height: 6),
                          if (_ffOrderId != null)
                            Text('FF: $_ffOrderId',
                                style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                    fontFamily: 'monospace')),
                          if (_nanswapOrderId != null)
                            Text('Nanswap: $_nanswapOrderId',
                                style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                    fontFamily: 'monospace')),
                        ],
                      ),
                    ),
                  ],

                  // Convert error
                  if (_convertError != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: Colors.red.withValues(alpha: 0.3))),
                      child: Text(_convertError!,
                          style: const TextStyle(
                              color: Colors.redAccent, fontSize: 13)),
                    ),
                  ],

                  // Progress indicator when converting
                  if (_converting && _step != _ConvertStep.idle) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                          color:
                              const Color(0xFF9157FF).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: const Color(0xFF9157FF)
                                  .withValues(alpha: 0.3))),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF9157FF)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(_stepMessage(_step),
                                style: const TextStyle(
                                    color: Color(0xFF9157FF), fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Convert button
                  ElevatedButton(
                    onPressed: _converting ? null : _confirmAndConvert,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isTest
                          ? Colors.grey.shade600
                          : const Color(0xFF9157FF),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    child: _converting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : Text(
                            'Convert to $_toCurrency',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildDone() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.check_circle_outline,
              color: Colors.greenAccent, size: 80),
          const SizedBox(height: 24),
          const Text('Convert Complete!',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text(
            '$_toCurrency will appear in your wallet shortly.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 32),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF9157FF),
              padding:
                  const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('Done',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  String _stepMessage(_ConvertStep step) {
    switch (step) {
      case _ConvertStep.creatingNanswap:
        return 'Creating Nanswap order...';
      case _ConvertStep.creatingFixedFloat:
        return 'Creating FixedFloat order...';
      case _ConvertStep.payingInvoice:
        return 'Paying Lightning invoice...';
      case _ConvertStep.waitingFixedFloat:
        return 'Waiting for FixedFloat to send DOGE...';
      case _ConvertStep.waitingNanswap:
        return 'Waiting for Nanswap to send $_toCurrency...';
      default:
        return '';
    }
  }
}

enum _ConvertStep {
  idle,
  creatingNanswap,
  creatingFixedFloat,
  payingInvoice,
  waitingFixedFloat,
  waitingNanswap,
  done,
}

class _CurrencyChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CurrencyChip(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF9157FF)
              : const Color(0xFF16213E),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected
                  ? const Color(0xFF9157FF)
                  : Colors.white24),
        ),
        child: Text(
          label,
          style: TextStyle(
              color: selected ? Colors.white : Colors.white54,
              fontWeight:
                  selected ? FontWeight.bold : FontWeight.normal),
        ),
      ),
    );
  }
}

class _QuoteRow extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool bold;

  const _QuoteRow(
      {required this.label,
      required this.value,
      required this.color,
      this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Colors.white54)),
        Text(value,
            style: TextStyle(
                color: color,
                fontWeight:
                    bold ? FontWeight.bold : FontWeight.normal,
                fontSize: bold ? 16 : 14)),
      ],
    );
  }
}
