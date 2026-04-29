import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';

typedef SolvePowNative = Uint64 Function(Pointer<Uint8> root, Uint64 threshold, Int32 threads);
typedef SolvePowDart = int Function(Pointer<Uint8> root, int threshold, int threads);

class PowService {
  static final DynamicLibrary _lib = Platform.isAndroid
      ? DynamicLibrary.open('libpow_engine.so')
      : DynamicLibrary.process();

  static final SolvePowDart _solvePow = _lib
      .lookup<NativeFunction<SolvePowNative>>('solve_pow')
      .asFunction();

  static String solve(String frontier, {int threads = 4}) {
    final rootBytes = _hexToBytes(frontier);
    final Pointer<Uint8> rootPtr = malloc.allocate<Uint8>(32);
    
    for (var i = 0; i < 32; i++) {
      rootPtr[i] = rootBytes[i];
    }

    // Nano/Banano threshold: ffffff0000000000
    const threshold = 0xffffff0000000000;
    
    final result = _solvePow(rootPtr, threshold, threads);
    
    malloc.free(rootPtr);
    
    return result.toRadixString(16).padLeft(16, '0');
  }

  static Uint8List _hexToBytes(String hex) {
    var result = Uint8List(hex.length ~/ 2);
    for (var i = 0; i < hex.length; i += 2) {
      result[i ~/ 2] = int.parse(hex.substring(i, i + 2), radix: 16);
    }
    return result;
  }
}
