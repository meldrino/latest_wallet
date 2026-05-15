// lib/adapters/coin_adapter.dart
import 'package:nanodart/nanodart.dart';

abstract class CoinAdapter {
  String get coinName;
  String get ticker;
  String get rpcUrl;
  String get fallbackRpcUrl;
  String get workServerUrl;
  String get nftApiBase;
  String get nanswapKey => '';
  String get defaultRepresentative;
  BigInt get sendThreshold;
  BigInt get receiveThreshold;
  int get accountType;
  int get decimalPlaces;
  int get displayDecimalPlaces => 2;
  String get color;

  /// The keychain this coin's seed belongs to.
  /// Coins sharing a keychain (e.g. XNO and BAN) share the same seed.
  /// Storage key in flutter_secure_storage will be 'keychain_<keychainId>'.
  String get keychainId;

  /// Human-readable keychain label shown in the manage coin screen.
  /// e.g. 'Nano family', 'EVM', 'Lightning'
  String get keychainLabel;

  /// Whether this coin is a core supported coin (XNO, BAN, SATS).
  /// Core coins always have adapters present — the user just chooses
  /// whether to activate them. Non-core coins require an adapter from
  /// a future app update.
  bool get isCore => true;

  Map<String, String> get rpcHeaders => {
    'Content-Type': 'application/json',
  };

  Map<String, String> get workHeaders => {
    'Content-Type': 'application/json',
    'nodes-api-key': nanswapKey,
    'api-key': nanswapKey,
  };

  String formatBalance(BigInt raw) {
    if (raw == BigInt.zero) return '0.${'0' * displayDecimalPlaces}';
    final divisor = BigInt.from(10).pow(decimalPlaces);
    final whole = raw ~/ divisor;
    final remainder = raw % divisor;
    final decimal = remainder.toString().padLeft(decimalPlaces, '0').substring(0, displayDecimalPlaces);
    return '$whole.$decimal';
  }

  BigInt toRaw(double amount) {
    final multiplier = BigInt.from(10).pow(decimalPlaces);
    return BigInt.from((amount * 1e6).round()) * multiplier ~/ BigInt.from(1000000);
  }

  bool isValidAddress(String address) {
    return NanoAccounts.isValid(accountType, address);
  }
}
