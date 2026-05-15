// lib/adapters/vrsc_adapter.dart
import 'coin_adapter.dart';

class VrscAdapter extends CoinAdapter {
  @override
  String get coinName => 'Verus';

  @override
  String get ticker => 'VRSC';

  @override
  String get keychainId => 'vrsc';

  @override
  String get keychainLabel => 'Verus';

  @override
  String get color => '#3165D4';

  @override
  String get nftApiBase => '';

  @override
  String get rpcUrl => ''; // Not used — Electrum TCP, not HTTP RPC

  @override
  String get fallbackRpcUrl => '';

  @override
  String get workServerUrl => '';

  @override
  String get defaultRepresentative => '';

  @override
  BigInt get sendThreshold => BigInt.zero;

  @override
  BigInt get receiveThreshold => BigInt.zero;

  @override
  int get accountType => 0; // Not used — nanodart not involved

  @override
  int get decimalPlaces => 8;

  @override
  int get displayDecimalPlaces => 4;

  @override
  bool isValidAddress(String address) {
    // VRSC R-addresses are 34 chars, start with R
    return address.startsWith('R') && address.length == 34;
  }

  @override
  String formatBalance(BigInt raw) {
    if (raw == BigInt.zero) return '0.${'0' * displayDecimalPlaces}';
    final divisor = BigInt.from(10).pow(decimalPlaces);
    final whole = raw ~/ divisor;
    final remainder = raw % divisor;
    final decimal = remainder
        .toString()
        .padLeft(decimalPlaces, '0')
        .substring(0, displayDecimalPlaces);
    return '$whole.$decimal';
  }

  @override
  BigInt toRaw(double amount) {
    final multiplier = BigInt.from(10).pow(decimalPlaces);
    return BigInt.from((amount * 1e8).round()) * multiplier ~/
        BigInt.from(100000000);
  }
}
