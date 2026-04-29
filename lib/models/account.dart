// lib/models/account.dart
class Account {
  final String address;
  final BigInt balance;
  final BigInt pending;
  final int blockCount;
  final String representative;
  final String frontier;
  final bool opened;

  const Account({
    required this.address,
    required this.balance,
    required this.pending,
    required this.blockCount,
    required this.representative,
    required this.frontier,
    required this.opened,
  });
}
