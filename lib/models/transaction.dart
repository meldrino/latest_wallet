// lib/models/transaction.dart
class NanoTransaction {
  final String hash;
  final String type; // 'send' or 'receive'
  final String account;
  final BigInt amount;
  final int localTimestamp;
  final bool confirmed;

  const NanoTransaction({
    required this.hash,
    required this.type,
    required this.account,
    required this.amount,
    required this.localTimestamp,
    required this.confirmed,
  });

  DateTime get dateTime =>
      DateTime.fromMillisecondsSinceEpoch(localTimestamp * 1000);

  bool get isSend => type == 'send';
  bool get isReceive => type == 'receive';
}
