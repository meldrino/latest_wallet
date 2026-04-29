// lib/services/work_generator.dart
import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:convert/convert.dart';
import 'package:pointycastle/digests/blake2b.dart';

class WorkGenerator {
  static const int _numIsolates = 4;

  static Future<String> generate(String hash, {required BigInt threshold}) async {
    print('Generating work locally for hash: $hash (threshold: ${threshold.toRadixString(16)})');
    final completer = Completer<String>();
    final ports = <ReceivePort>[];
    final isolates = <Isolate>[];
    final rng = Random.secure();

    for (int i = 0; i < _numIsolates; i++) {
      final port = ReceivePort();
      ports.add(port);
      final startWork = List<int>.generate(8, (_) => rng.nextInt(256));

      final iso = await Isolate.spawn(
        _workIsolate,
        _WorkParams(
          hash: hash,
          threshold: threshold,
          sendPort: port.sendPort,
          startWork: startWork,
        ),
      );
      isolates.add(iso);

      port.listen((message) {
        if (!completer.isCompleted) {
          completer.complete(message as String);
          for (final iso in isolates) {
            iso.kill(priority: Isolate.immediate);
          }
          for (final p in ports) {
            p.close();
          }
        }
      });
    }

    return completer.future;
  }
}

class _WorkParams {
  final String hash;
  final BigInt threshold;
  final SendPort sendPort;
  final List<int> startWork;

  _WorkParams({
    required this.hash,
    required this.threshold,
    required this.sendPort,
    required this.startWork,
  });
}

// Mask for converting a signed Dart int to its unsigned 64-bit BigInt equivalent.
final BigInt _u64Mask = (BigInt.one << 64) - BigInt.one;

void _workIsolate(_WorkParams params) {
  final BigInt threshold = params.threshold;
  final hashBytes = Uint8List.fromList(hex.decode(params.hash.toLowerCase()));
  final work = Uint8List(8);
  work.setRange(0, 8, params.startWork);
  final digest = Blake2bDigest(digestSize: 8);
  final input = Uint8List(40);
  final output = Uint8List(8);
  final outputData = ByteData.sublistView(output);

  input.setRange(8, 40, hashBytes);

  while (true) {
    // Increment nonce (little-endian)
    for (int i = 0; i < 8; i++) {
      work[i]++;
      if (work[i] != 0) break;
    }

    // Copy nonce into input buffer
    for (int i = 0; i < 8; i++) {
      input[i] = work[i];
    }

    digest.reset();
    digest.update(input, 0, 40);
    digest.doFinal(output, 0);

    // Read result as little-endian uint64 using ByteData (fast native read),
    // then mask to treat as unsigned for correct comparison with threshold.
    final int rawVal = outputData.getUint64(0, Endian.little);
    final BigInt val = BigInt.from(rawVal) & _u64Mask;

    if (val >= threshold) {
      final workHex = work.reversed
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      print('DEBUG work BE: $workHex  val: ${val.toRadixString(16)}  threshold: ${threshold.toRadixString(16)}');
      params.sendPort.send(workHex);
      return;
    }
  }
}
