// lib/services/boltz_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:bitcoin_base/bitcoin_base.dart';
import 'package:blockchain_utils/blockchain_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

const String _boltzBase = 'https://api.boltz.exchange';
const String _boltzWs = 'wss://api.boltz.exchange/v2/ws';

enum BoltzSwapStatus {
  created,   // Waiting for user to pay Lightning invoice
  mempool,   // Boltz locked funds on-chain, ready to claim
  claiming,  // App is crafting/submitting claim tx
  complete,  // Claimed successfully
  expired,   // Swap timed out
  failed,    // Something went wrong
}

class BoltzLimits {
  final int minSats;
  final int maxSats;
  final double feePct;
  final int minerFeeSats;
  BoltzLimits({
    required this.minSats,
    required this.maxSats,
    required this.feePct,
    required this.minerFeeSats,
  });
}

class BoltzSwapState {
  final String id;
  final String invoice;
  final String lockupAddress;
  final int onchainAmountSats;
  final int timeoutBlockHeight;
  BoltzSwapStatus status;
  String? claimTxId;
  String? errorMessage;

  BoltzSwapState({
    required this.id,
    required this.invoice,
    required this.lockupAddress,
    required this.onchainAmountSats,
    required this.timeoutBlockHeight,
    this.status = BoltzSwapStatus.created,
    this.claimTxId,
    this.errorMessage,
  });
}

class BoltzService {
  WebSocketChannel? _wsChannel;
  StreamSubscription? _wsSub;
  final ValueNotifier<BoltzSwapState?> swapState = ValueNotifier(null);

  // ── API helpers ──────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> _get(String path) async {
    final resp = await http
        .get(Uri.parse('$_boltzBase$path'),
            headers: {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) {
      throw Exception('Boltz GET $path failed ${resp.statusCode}: ${resp.body}');
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> _post(
      String path, Map<String, dynamic> body) async {
    final resp = await http
        .post(
          Uri.parse('$_boltzBase$path'),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json'
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200 && resp.statusCode != 201) {
      throw Exception(
          'Boltz POST $path failed ${resp.statusCode}: ${resp.body}');
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  // ── Public API ───────────────────────────────────────────────────────────

  static Future<BoltzLimits> getLimits() async {
    final data = await _get('/v2/swap/reverse');
    final btc = data['BTC'] as Map<String, dynamic>? ?? {};
    final limits = btc['limits'] as Map<String, dynamic>? ?? {};
    final fees = btc['fees'] as Map<String, dynamic>? ?? {};
    final minerFees = fees['minerFees'] as Map<String, dynamic>? ?? {};
    return BoltzLimits(
      minSats: (limits['minimal'] as num?)?.toInt() ?? 1000,
      maxSats: (limits['maximal'] as num?)?.toInt() ?? 25000000,
      feePct: (fees['percentage'] as num?)?.toDouble() ?? 0.5,
      minerFeeSats: (minerFees['claim'] as num?)?.toInt() ?? 2000,
    );
  }

  Future<BoltzSwapState> createSwap({
    required String mnemonic,
    required String claimAddress,
    required int amountSats,
  }) async {
    final preimageBytes = List<int>.from(QuickCrypto.generateRandom(32));
    final preimageHash =
        QuickCrypto.sha256Hash(Uint8List.fromList(preimageBytes));
    final ephemeralKey =
        ECPrivate.fromBytes(List<int>.from(QuickCrypto.generateRandom(32)));
    final claimPubKey =
        ephemeralKey.getPublic().toHex(mode: PubKeyModes.compressed);

    final resp = await _post('/v2/swap/reverse', {
      'from': 'BTC',
      'to': 'BTC',
      'invoiceAmount': amountSats,
      'preimageHash': _bytesToHex(preimageHash),
      'claimPublicKey': claimPubKey,
      'claimAddress': claimAddress,
    });

    final state = BoltzSwapState(
      id: resp['id'] as String,
      invoice: resp['invoice'] as String,
      lockupAddress: resp['lockupAddress'] as String,
      onchainAmountSats: (resp['onchainAmount'] as num).toInt(),
      timeoutBlockHeight: (resp['timeoutBlockHeight'] as num).toInt(),
    );

    swapState.value = state;

    _startWebSocket(
      swapId: state.id,
      preimageBytes: preimageBytes,
      ephemeralKey: ephemeralKey,
      claimAddress: claimAddress,
    );

    return state;
  }

  void dispose() {
    _wsSub?.cancel();
    _wsChannel?.sink.close();
    swapState.dispose();
  }

  // ── WebSocket monitoring ─────────────────────────────────────────────────

  void _startWebSocket({
    required String swapId,
    required List<int> preimageBytes,
    required ECPrivate ephemeralKey,
    required String claimAddress,
  }) {
    _wsChannel = WebSocketChannel.connect(Uri.parse(_boltzWs));

    _wsChannel!.sink.add(jsonEncode({
      'op': 'subscribe',
      'channel': 'swap.update',
      'args': [swapId],
    }));

    _wsSub = _wsChannel!.stream.listen(
      (raw) async {
        try {
          final msg = jsonDecode(raw as String) as Map<String, dynamic>;
          final event = msg['args'] as List<dynamic>?;
          if (event == null || event.isEmpty) return;
          final update = event[0] as Map<String, dynamic>;
          final status = update['status'] as String? ?? '';
          debugPrint('[Boltz] WS status: $status');
          await _handleStatusUpdate(
            status: status,
            swapId: swapId,
            preimageBytes: preimageBytes,
            ephemeralKey: ephemeralKey,
            claimAddress: claimAddress,
          );
        } catch (e) {
          debugPrint('[Boltz] WS parse error: $e');
        }
      },
      onError: (e) {
        debugPrint('[Boltz] WS error: $e');
        _updateState(BoltzSwapStatus.failed, error: 'WebSocket error: $e');
      },
    );
  }

  Future<void> _handleStatusUpdate({
    required String status,
    required String swapId,
    required List<int> preimageBytes,
    required ECPrivate ephemeralKey,
    required String claimAddress,
  }) async {
    switch (status) {
      case 'transaction.mempool':
      case 'transaction.confirmed':
        _updateState(BoltzSwapStatus.mempool);
        await _claimFunds(
          swapId: swapId,
          preimageBytes: preimageBytes,
          ephemeralKey: ephemeralKey,
          claimAddress: claimAddress,
        );
        break;
      case 'swap.expired':
      case 'invoice.expired':
        _updateState(BoltzSwapStatus.expired,
            error: 'Swap expired before payment');
        _wsChannel?.sink.close();
        break;
      case 'transaction.claim.pending':
        _updateState(BoltzSwapStatus.complete);
        break;
      case 'invoice.failedToPay':
        _updateState(BoltzSwapStatus.failed, error: 'Lightning payment failed');
        _wsChannel?.sink.close();
        break;
      default:
        debugPrint('[Boltz] Unhandled status: $status');
    }
  }

  // ── Claim transaction ────────────────────────────────────────────────────

  Future<void> _claimFunds({
    required String swapId,
    required List<int> preimageBytes,
    required ECPrivate ephemeralKey,
    required String claimAddress,
  }) async {
    final currentStatus = swapState.value?.status;
    if (currentStatus == BoltzSwapStatus.claiming ||
        currentStatus == BoltzSwapStatus.complete) return;

    _updateState(BoltzSwapStatus.claiming);

    try {
      // 1. Get lockup transaction hex from Boltz
      final lockupData = await _get('/v2/swap/reverse/$swapId/transaction');
      final lockupHex = lockupData['hex'] as String?;
      if (lockupHex == null) throw Exception('No lockup tx hex from Boltz');

      // 2. Deserialize lockup tx
      final lockupTxBytes = _hexToBytes(lockupHex);
      final lockupTx = BtcTransaction.deserialize(lockupTxBytes);

      final onchainAmount = swapState.value!.onchainAmountSats;

      // 3. Find the output index matching our expected amount
      int outputIndex = 0;
      for (int i = 0; i < lockupTx.outputs.length; i++) {
        if (lockupTx.outputs[i].amount == BigInt.from(onchainAmount)) {
          outputIndex = i;
          break;
        }
      }

      // 4. Get fee rate
      final service = _BoltzHttpApiService();
      final provider = ApiProvider.fromMempool(BitcoinNetwork.mainnet, service);
      final feeRate = await provider.getNetworkFeeRate();
      final satPerVbyte = feeRate.medium.toInt();
      const int claimTxVbytes = 140;
      final feeSats = satPerVbyte * claimTxVbytes;
      final claimAmountSats = onchainAmount - feeSats;
      if (claimAmountSats <= 0) throw Exception('Fee exceeds claim amount');

      // 5. Build unsigned claim tx
      // sequence 0xFFFFFFFE = RBF, as 4-byte LE list
      final rbfSequence = [0xFE, 0xFF, 0xFF, 0xFF];
      final claimInput = TxInput(
        txId: lockupTx.txId(),
        txIndex: outputIndex,
        sequance: rbfSequence,
      );

      final claimOutputAddress = P2trAddress.fromAddress(
        address: claimAddress,
        network: BitcoinNetwork.mainnet,
      );
      final claimOutput = TxOutput(
        amount: BigInt.from(claimAmountSats),
        scriptPubKey: claimOutputAddress.toScriptPubKey(),
      );

      // Empty witness placeholder needed so tx serializes as segwit
      final unsignedClaimTx = BtcTransaction(
        inputs: [claimInput],
        outputs: [claimOutput],
        witnesses: [TxWitnessInput(stack: [''])],
      );

      // 6. Compute taproot digest
      final lockupScriptPubKey = lockupTx.outputs[outputIndex].scriptPubKey;
      final digest = unsignedClaimTx
          .getTransactionTaprootDigset(
            txIndex: 0,
            scriptPubKeys: [lockupScriptPubKey],
            amounts: [BigInt.from(onchainAmount)],
          )
          .asImmutableBytes;

      // 7. Generate our MuSig2 nonce
      final ephPub = ephemeralKey.getPublic();
      final nonce = MuSig2.nonceGenerate(
        publicKey: ephPub.toBytes(mode: PubKeyModes.compressed),
        msg: digest,
      );

      // 8. Submit to Boltz for cooperative signing
      final claimResp = await _post('/v2/swap/reverse/$swapId/claim', {
        'preimage': _bytesToHex(preimageBytes),
        'pubNonce': _bytesToHex(nonce.pubnonce),
        'transaction': unsignedClaimTx.toHex(),
        'index': 0,
      });

      // 9. Combine nonces and build session
      final boltzPubNonce = _hexToBytes(claimResp['pubNonce'] as String);
      final boltzPartialSig =
          _hexToBytes(claimResp['partialSignature'] as String);
      final boltzPubKey = _hexToBytes(claimResp['publicKey'] as String);

      final aggNonce = MuSig2.nonceAgg([nonce.pubnonce, boltzPubNonce]);

      final session = MuSig2Session(
        aggnonce: aggNonce,
        publicKeys: [
          ephPub.toBytes(mode: PubKeyModes.compressed),
          boltzPubKey,
        ],
        tweaks: [],
        msg: digest,
      );

      // 10. Sign and aggregate
      final partialSig = MuSig2.sign(
        secnonce: nonce.secnonce,
        sk: ephemeralKey.toBytes(),
        session: session,
      );

      final finalSig = MuSig2.partialSigAgg(
        signatures: [partialSig, boltzPartialSig],
        session: session,
      );

      // 11. Attach final witness and broadcast
      final signedTx = unsignedClaimTx.copyWith(
        witnesses: [
          TxWitnessInput(stack: [_bytesToHex(finalSig)])
        ],
      );

      final txid = await provider.sendRawTransaction(signedTx.serialize());
      debugPrint('[Boltz] Claim broadcast: $txid');

      final current = swapState.value!;
      swapState.value = BoltzSwapState(
        id: current.id,
        invoice: current.invoice,
        lockupAddress: current.lockupAddress,
        onchainAmountSats: current.onchainAmountSats,
        timeoutBlockHeight: current.timeoutBlockHeight,
        status: BoltzSwapStatus.complete,
        claimTxId: txid,
      );
      _wsChannel?.sink.close();
    } catch (e, st) {
      debugPrint('[Boltz] Claim error: $e\n$st');
      _updateState(BoltzSwapStatus.failed, error: 'Claim failed: $e');
    }
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  void _updateState(BoltzSwapStatus status, {String? error}) {
    final current = swapState.value;
    if (current == null) return;
    swapState.value = BoltzSwapState(
      id: current.id,
      invoice: current.invoice,
      lockupAddress: current.lockupAddress,
      onchainAmountSats: current.onchainAmountSats,
      timeoutBlockHeight: current.timeoutBlockHeight,
      status: status,
      claimTxId: current.claimTxId,
      errorMessage: error ?? current.errorMessage,
    );
  }

  static String _bytesToHex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static List<int> _hexToBytes(String hex) {
    final result = <int>[];
    for (int i = 0; i < hex.length; i += 2) {
      result.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return result;
  }
}

// ── ApiService impl for mempool.space provider ────────────────────────────────

class _BoltzHttpApiService implements ApiService {
  final _client = http.Client();

  @override
  Future<T> get<T>(String url) async {
    final resp = await _client
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 20));
    return _parse<T>(resp);
  }

  @override
  Future<T> post<T>(String url,
      {Map<String, String> headers = const {'Content-Type': 'application/json'},
      Object? body}) async {
    final resp = await _client
        .post(Uri.parse(url), headers: headers, body: body)
        .timeout(const Duration(seconds: 20));
    return _parse<T>(resp);
  }

  T _parse<T>(http.Response resp) {
    if (resp.statusCode != 200 && resp.statusCode != 201) {
      throw Exception('HTTP ${resp.statusCode}: ${resp.body}');
    }
    if (T == String) return resp.body as T;
    return jsonDecode(resp.body) as T;
  }
}
