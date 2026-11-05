import 'group_math.dart';

/// Someone in a group. The owner is the one with [isMe] set.
class GroupPerson {
  const GroupPerson({required this.id, required this.name, this.isMe = false});

  final String id;
  final String name;
  final bool isMe;
}

/// One bill saved in a group.
class GroupBill {
  const GroupBill({
    required this.id,
    required this.paidBy,
    required this.place,
    required this.date,
    required this.shares,
    required this.draft,
  });

  final String id;

  /// A [GroupPerson.id].
  final String paidBy;
  final String place;
  final DateTime date;

  /// Each person's part, by [GroupPerson.id].
  final Map<String, int> shares;

  /// The split as it was typed, so the bill can be edited. Its `personIds`
  /// say who each person index in the draft was.
  final Map<String, Object?> draft;

  int get totalCents => shares.values.fold(0, (a, b) => a + b);

  List<String> get personIds => [
    for (final id in draft['personIds'] as List? ?? const []) id as String,
  ];
}

/// A group of bills, with the people in it.
class SplitGroup {
  const SplitGroup({
    required this.id,
    required this.name,
    required this.people,
    required this.bills,
    this.settledAt,
  });

  final String id;
  final String name;

  /// The owner first.
  final List<GroupPerson> people;

  /// Oldest first.
  final List<GroupBill> bills;

  /// Set while the group is settled, which makes it read-only.
  final DateTime? settledAt;

  bool get settled => settledAt != null;

  GroupPerson get me => people.firstWhere((p) => p.isMe);

  GroupPerson person(String id) => people.firstWhere((p) => p.id == id);

  int get billsCents => bills.fold(0, (a, b) => a + b.totalCents);

  Map<String, int> get balances => groupBalances([
    for (final b in bills) GroupBillShares(paidBy: b.paidBy, shares: b.shares),
  ]);

  /// Who pays whom to settle everything.
  List<Transfer> get transfers => settleUp(balances);

  /// Positive when the others owe the owner, negative when the owner owes.
  int get myBalanceCents => balances[me.id] ?? 0;
}
