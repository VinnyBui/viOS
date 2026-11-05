/// The math of a group of bills. Whole cents, like the rest of the split.
library;

/// One bill in a group: who fronted it and what each person's part is.
class GroupBillShares {
  const GroupBillShares({required this.paidBy, required this.shares});

  final String paidBy;

  /// Each person's id and their part of the bill.
  final Map<String, int> shares;

  int get totalCents => shares.values.fold(0, (a, b) => a + b);
}

/// One payment that settles part of a group.
class Transfer {
  const Transfer({required this.from, required this.to, required this.cents});

  final String from, to;
  final int cents;
}

/// What each person is up or down across [bills]: what they paid less what
/// their parts came to. These always add up to zero.
Map<String, int> groupBalances(Iterable<GroupBillShares> bills) {
  final balances = <String, int>{};
  for (final bill in bills) {
    balances.update(
      bill.paidBy,
      (c) => c + bill.totalCents,
      ifAbsent: () => bill.totalCents,
    );
    for (final MapEntry(key: person, value: cents) in bill.shares.entries) {
      balances.update(person, (c) => c - cents, ifAbsent: () => -cents);
    }
  }
  return balances;
}

/// Who pays whom: the largest debt goes to the largest credit until nothing
/// is left, which keeps the payments few. Equal balances fall back to the
/// order people first appear, so the list never reshuffles between loads.
List<Transfer> settleUp(Map<String, int> balances) {
  final order = [...balances.keys];
  final left = {...balances};
  List<String> sorted(bool Function(int) keep, int sign) =>
      order.where((p) => keep(left[p]!)).toList()..sort((a, b) {
        final by = sign * (left[b]! - left[a]!);
        return by != 0 ? by : order.indexOf(a) - order.indexOf(b);
      });

  final transfers = <Transfer>[];
  while (true) {
    final debtors = sorted((c) => c < 0, -1);
    final creditors = sorted((c) => c > 0, 1);
    if (debtors.isEmpty || creditors.isEmpty) return transfers;
    final from = debtors.first, to = creditors.first;
    final cents = -left[from]! < left[to]! ? -left[from]! : left[to]!;
    left[from] = left[from]! + cents;
    left[to] = left[to]! - cents;
    transfers.add(Transfer(from: from, to: to, cents: cents));
  }
}
