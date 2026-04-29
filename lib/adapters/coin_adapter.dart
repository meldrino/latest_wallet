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
  String get color;

  Map<String, String> get rpcHeaders => {
    'Content-Type': 'application/json',
  };

  Map<String, String> get workHeaders => {
    'Content-Type': 'application/json',
    'nodes-api-key': nanswapKey,
    'api-key': nanswapKey,
  };

  String formatBalance(BigInt raw) {
    if (raw == BigInt.zero) return '0.000000';
    final divisor = BigInt.from(10).pow(decimalPlaces);
    final whole = raw ~/ divisor;
    final remainder = raw % divisor;
    final decimal = remainder.toString().padLeft(decimalPlaces, '0').substring(0, 6);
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
