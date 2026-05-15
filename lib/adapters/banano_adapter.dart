// lib/adapters/banano_adapter.dart
import 'package:nanodart/nanodart.dart';
import 'coin_adapter.dart';

class BananoAdapter extends CoinAdapter {
  @override
  String get coinName => 'Banano';

  @override
  String get ticker => 'BAN';

  @override
  String get keychainId => 'nano';

  @override
  String get keychainLabel => 'Nano family';

  @override
  String get rpcUrl => 'https://kaliumapi.appditto.com/api';

  @override
  String get fallbackRpcUrl => 'https://bananode.eu/api';

  @override
  String get workServerUrl => 'https://kaliumapi.appditto.com/api';

  @override
  String get nftApiBase => '';

  @override
  String get defaultRepresentative => 'ban_1ka1ium4pfue3u3ug35ot77764i1i3syf9at59547vj69un3p6x99mtf678i';

  @override
  BigInt get sendThreshold => BigInt.parse('ffffff0000000000', radix: 16);

  @override
  BigInt get receiveThreshold => BigInt.parse('ffffff0000000000', radix: 16);

  @override
  int get accountType => NanoAccountType.BANANO;

  @override
  int get decimalPlaces => 29;

  @override
  String get color => '#FBDD11';

  @override
  Map<String, String> get rpcHeaders => {
    'Content-Type': 'application/json',
  };

  @override
  Map<String, String> get workHeaders => {
    'Content-Type': 'application/json',
  };
}
