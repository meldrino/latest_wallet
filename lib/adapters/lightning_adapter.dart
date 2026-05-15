// lib/adapters/lightning_adapter.dart
import 'package:nanodart/nanodart.dart';
import 'coin_adapter.dart';

class LightningAdapter extends CoinAdapter {
  LightningAdapter();

  @override
  String get ticker => 'SATS';

  @override
  String get coinName => 'Sats';

  @override
  String get keychainId => 'lightning';

  @override
  String get keychainLabel => 'Lightning';

  @override
  String get color => '#F7931A';

  @override
  String get nftApiBase => '';

  @override
  String get rpcUrl => '';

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
  int get accountType => NanoAccountType.NANO; // required by base, not used

  @override
  int get decimalPlaces => 8;

  // raw = satoshis, display as integer sats
  @override
  String formatBalance(BigInt raw) => raw.toString();

  String formatSats(int sats) => sats == 1 ? '1 sat' : '$sats sats';

  @override
  BigInt toRaw(double amount) => BigInt.from(amount.round());

  @override
  bool isValidAddress(String address) => true; // node validates
}
