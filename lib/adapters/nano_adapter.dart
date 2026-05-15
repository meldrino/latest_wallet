// lib/adapters/nano_adapter.dart
import 'package:nanodart/nanodart.dart';
import 'coin_adapter.dart';

class NanoAdapter extends CoinAdapter {
  static const String _apiKey = 'GLS3hBuaalI34CMXVaabbdwg3AfITWn7xS8zP6Kj5TF2vEPoc0aM1VVXZLzuRbbpbNYt';

  @override
  String get coinName => 'Nano';

  @override
  String get ticker => 'XNO';

  @override
  String get keychainId => 'nano';

  @override
  String get keychainLabel => 'Nano family';

  @override
  String get rpcUrl => 'https://natriumapi.appditto.com/proxy';

  @override
  String get fallbackRpcUrl => 'https://rainstorm.city/api';

  @override
  String get workServerUrl => 'https://natriumapi.appditto.com/proxy';

  @override
  String get nanswapKey => _apiKey;

  @override
  String get nftApiBase => 'https://art.nanswap.com/public';

  @override
  String get defaultRepresentative => 'nano_3arg3asgtigae3xckabaaewkx3bzsh7nwz7jkmjos79ihyaxwphhm6qgjps4';

  @override
  BigInt get sendThreshold => BigInt.parse('fffffff800000000', radix: 16);

  @override
  BigInt get receiveThreshold => BigInt.parse('fffffe0000000000', radix: 16);

  @override
  int get accountType => NanoAccountType.NANO;

  @override
  int get decimalPlaces => 30;

  @override
  int get displayDecimalPlaces => 3;

  @override
  String get color => '#4A90E2';

  @override
  Map<String, String> get rpcHeaders => {
    'Content-Type': 'application/json',
  };
}
