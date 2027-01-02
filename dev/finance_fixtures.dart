// Dev-only data for the finance screens: the owner's budget sheet with a
// realistic October, and worst cases. Used by the dev harness and tests;
// never built into the APK.
import 'package:vi_os/features/finance/domain/analytics.dart';
import 'package:vi_os/features/finance/domain/budget_plan.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';

/// Saturday, October 24, 2026: a week before the month ends.
final fixtureToday = DateTime(2026, 10, 24);
final _october = DateTime(2026, 10);

DateTime _oct(int day) => DateTime(2026, 10, day);

const _sheetCategories = [
  Category(
    id: 'pay',
    name: 'Paychecks',
    group: BudgetGroup.income,
    budgetCents: 200000,
    icon: CategoryIcon.pay,
  ),
  Category(
    id: 'roth',
    name: 'Roth IRA',
    group: BudgetGroup.savings,
    budgetCents: 20000,
    icon: CategoryIcon.savings,
  ),
  Category(
    id: 'claude',
    name: 'Claude',
    dueDay: 1,
    group: BudgetGroup.bills,
    budgetCents: 2000,
    icon: CategoryIcon.bill,
  ),
  Category(
    id: 'apple',
    name: 'Apple',
    dueDay: 4,
    group: BudgetGroup.bills,
    budgetCents: 299,
    icon: CategoryIcon.bill,
  ),
  Category(
    id: 'insurance',
    name: 'Car Insurance',
    dueDay: 11,
    group: BudgetGroup.bills,
    budgetCents: 26227,
    icon: CategoryIcon.bill,
  ),
  Category(
    id: 'car',
    name: 'Car Payment',
    dueDay: 11,
    group: BudgetGroup.bills,
    budgetCents: 50000,
    icon: CategoryIcon.bill,
  ),
  Category(
    id: 'charging',
    name: 'Charging',
    group: BudgetGroup.expenses,
    budgetCents: 12000,
    icon: CategoryIcon.charging,
  ),
  Category(
    id: 'eat',
    name: 'Eat Out',
    group: BudgetGroup.expenses,
    budgetCents: 30000,
    icon: CategoryIcon.food,
  ),
  Category(
    id: 'care',
    name: 'Personal Care',
    group: BudgetGroup.expenses,
    budgetCents: 15000,
    icon: CategoryIcon.care,
  ),
  Category(
    id: 'shopping',
    name: 'Shopping',
    group: BudgetGroup.expenses,
    budgetCents: 15000,
    icon: CategoryIcon.shopping,
  ),
  Category(
    id: 'misc',
    name: 'Misc',
    group: BudgetGroup.expenses,
    budgetCents: 5000,
    icon: CategoryIcon.misc,
  ),
  Category(
    id: 'discover',
    name: 'Discover Loan',
    dueDay: 6,
    group: BudgetGroup.debt,
    budgetCents: 18000,
    icon: CategoryIcon.loan,
  ),
  Category(
    id: 'student',
    name: 'Student Loan',
    dueDay: 17,
    group: BudgetGroup.debt,
    budgetCents: 6000,
    icon: CategoryIcon.loan,
  ),
];

/// The sheet's budget with spending through October 24. Eat Out is over.
final demoMonth = FinanceMonth(
  month: _october,
  categories: _sheetCategories,
  transactions: [
    Transaction(
      id: 't1',
      categoryId: 'claude',
      amountCents: 2000,
      date: _oct(1),
    ),
    Transaction(id: 't2', categoryId: 'apple', amountCents: 299, date: _oct(4)),
    Transaction(
      id: 't3',
      categoryId: 'discover',
      amountCents: 18000,
      date: _oct(6),
    ),
    Transaction(
      id: 't4',
      categoryId: 'pay',
      amountCents: 100000,
      date: _oct(10),
      note: 'Paycheck',
    ),
    Transaction(
      id: 't5',
      categoryId: 'roth',
      amountCents: 20000,
      date: _oct(10),
    ),
    Transaction(
      id: 't6',
      categoryId: 'insurance',
      amountCents: 26227,
      date: _oct(11),
    ),
    Transaction(
      id: 't7',
      categoryId: 'car',
      amountCents: 50000,
      date: _oct(11),
    ),
    Transaction(
      id: 't8',
      categoryId: 'eat',
      amountCents: 30000,
      date: _oct(14),
      note: 'Birthday dinner',
    ),
    Transaction(
      id: 't9',
      categoryId: 'charging',
      amountCents: 5260,
      date: _oct(15),
      note: 'Home charger, September bill',
    ),
    Transaction(
      id: 't10',
      categoryId: 'care',
      amountCents: 4200,
      date: _oct(16),
      note: 'Haircut',
    ),
    Transaction(
      id: 't11',
      categoryId: 'student',
      amountCents: 6000,
      date: _oct(17),
    ),
    Transaction(
      id: 't12',
      categoryId: 'misc',
      amountCents: 999,
      date: _oct(18),
      note: 'Phone case',
    ),
    Transaction(
      id: 't13',
      categoryId: 'shopping',
      amountCents: 14287,
      date: _oct(22),
      note: 'Target, running shoes and socks for the half marathon',
    ),
    Transaction(
      id: 't14',
      categoryId: 'charging',
      amountCents: 1160,
      date: _oct(22),
      note: 'Electrify America',
    ),
    Transaction(
      id: 't15',
      categoryId: 'pay',
      amountCents: 100000,
      date: _oct(24),
      note: 'Paycheck',
    ),
    Transaction(
      id: 't16',
      categoryId: 'eat',
      amountCents: 1840,
      date: _oct(24),
      note: 'Noodle Bar',
      location: 'Noodle Bar',
    ),
  ],
);

Transaction _spend(
  String id,
  String category,
  int cents,
  DateTime date, [
  String? place,
  String note = '',
]) => Transaction(
  id: id,
  categoryId: category,
  amountCents: cents,
  date: date,
  location: place,
  note: note,
);

final analyticsMonth = FinanceMonth(
  month: _october,
  categories: _sheetCategories,
  transactions: [
    ...demoMonth.transactions,
    _spend('an1', 'eat', 3100, _oct(19), 'Corner Bistro'),
    _spend('an2', 'eat', 2850, _oct(9), 'corner bistro #12'),
    _spend(
      'an3',
      'shopping',
      6435,
      _oct(20),
      'Green Market Neighborhood Grocery & Deli',
    ),
    _spend('an4', 'charging', 4200, _oct(7), 'Fuel Stop'),
    _spend('an5', 'misc', 1800, _oct(12), null, 'lunch with Ben'),
  ],
);

final analyticsPast = {
  for (final (i, percent) in [92, 108, 84, 115, 104].indexed)
    DateTime(2026, 5 + i): FinanceMonth(
      month: DateTime(2026, 5 + i),
      categories: _sheetCategories,
      transactions: [
        for (final (j, (category, cents, place)) in const [
          ('car', 50000, null),
          ('insurance', 26227, null),
          ('discover', 18000, null),
          ('shopping', 41280, 'Green Market Neighborhood Grocery & Deli'),
          ('eat', 8250, 'Corner Bistro'),
          ('eat', 3720, 'Harbor Cafe'),
          ('charging', 9600, 'Fuel Stop'),
          ('shopping', 5975, 'Hardware Depot'),
        ].indexed)
          _spend(
            'p$i-$j',
            category,
            cents * percent ~/ 100,
            DateTime(2026, 5 + i, 2 + j * 3),
            place,
          ),
      ],
    ),
};

/// The demo month plus three entries a wallet added: a long place, a big
/// amount, and one whose category was a guess.
final walletMonth = FinanceMonth(
  month: _october,
  categories: _sheetCategories,
  transactions: [
    ...demoMonth.transactions,
    Transaction(
      id: 'w1',
      categoryId: 'eat',
      amountCents: 1295,
      date: _oct(24),
      location: 'Blue Bottle Coffee',
      walletKey: 'google:w1',
    ),
    Transaction(
      id: 'w2',
      categoryId: 'shopping',
      amountCents: 231875,
      date: _oct(23),
      location: 'The Extraordinarily Long Named Appliance Warehouse Outlet',
      walletKey: 'samsung:w2',
    ),
    Transaction(
      id: 'w3',
      categoryId: 'misc',
      amountCents: 640,
      date: _oct(23),
      location: 'Kiosk 14',
      walletKey: 'google:w3',
      categoryGuessed: true,
    ),
  ],
);

/// The demo month before Car Insurance is paid, with an extra Roth IRA
/// transfer and an extra Discover payment: one bill due, savings and debt
/// past their plan.
final dueMonth = FinanceMonth(
  month: _october,
  categories: _sheetCategories,
  transactions: [
    for (final t in demoMonth.transactions)
      if (t.categoryId != 'insurance') t,
    Transaction(
      id: 'd1',
      categoryId: 'roth',
      amountCents: 5000,
      date: _oct(23),
      note: 'Extra transfer',
    ),
    Transaction(
      id: 'd2',
      categoryId: 'discover',
      amountCents: 1000,
      date: _oct(23),
      note: 'Extra payment',
    ),
  ],
);

final billsOverMonth = FinanceMonth(
  month: _october,
  categories: _sheetCategories,
  transactions: [
    ...demoMonth.transactions,
    Transaction(
      id: 'b1',
      categoryId: 'claude',
      amountCents: 500,
      date: _oct(20),
      note: 'Usage over the plan',
    ),
  ],
);

/// Worst case for the group cards: a 40-character bill (the longest a name
/// can be), a bill and a debt with nothing planned, the largest amount a
/// category can plan, unpaid, and income far past its plan.
final worstGroupsMonth = FinanceMonth(
  month: _october,
  categories: const [
    Category(
      id: 'pay',
      name: 'Paychecks',
      group: BudgetGroup.income,
      budgetCents: 185000,
      icon: CategoryIcon.pay,
    ),
    Category(
      id: 'side',
      name: 'Side gig: wedding photo second shooter',
      group: BudgetGroup.income,
      budgetCents: 12500,
      icon: CategoryIcon.pay,
    ),
    Category(
      id: 'groc',
      name: 'Groceries',
      group: BudgetGroup.expenses,
      budgetCents: 40000,
      icon: CategoryIcon.shopping,
    ),
    Category(
      id: 'kaiser',
      name: 'Kaiser dental and vision premium, family',
      group: BudgetGroup.bills,
      budgetCents: 41250,
      icon: CategoryIcon.bill,
    ),
    Category(
      id: 'car',
      name: 'Car Payment',
      group: BudgetGroup.bills,
      budgetCents: 125000,
      icon: CategoryIcon.bill,
    ),
    Category(
      id: 'net',
      name: 'Internet',
      group: BudgetGroup.bills,
      budgetCents: 0,
      icon: CategoryIcon.bill,
    ),
    Category(
      id: 'invest',
      name: 'Investment',
      group: BudgetGroup.savings,
      budgetCents: 9999999,
      icon: CategoryIcon.savings,
    ),
    Category(
      id: 'discover',
      name: 'Discover Loan',
      group: BudgetGroup.debt,
      budgetCents: 0,
      icon: CategoryIcon.loan,
    ),
  ],
  transactions: [
    Transaction(
      id: 'g1',
      categoryId: 'kaiser',
      amountCents: 20000,
      date: _oct(3),
      note: 'Half now, half after the claim clears',
    ),
    Transaction(
      id: 'g2',
      categoryId: 'car',
      amountCents: 125000,
      date: _oct(11),
    ),
    Transaction(id: 'g3', categoryId: 'net', amountCents: 7000, date: _oct(12)),
    Transaction(
      id: 'g4',
      categoryId: 'discover',
      amountCents: 5000,
      date: _oct(6),
    ),
    Transaction(
      id: 'g5',
      categoryId: 'pay',
      amountCents: 9999999,
      date: _oct(15),
      note: 'Bonus',
    ),
  ],
);

/// Long names, huge amounts, a zero budget, several over, a note with
/// non-Latin text and emoji, and a transaction whose category was deleted.
final worstMonth = FinanceMonth(
  month: _october,
  categories: const [
    Category(
      id: 'pay',
      name: 'Paychecks',
      group: BudgetGroup.income,
      budgetCents: 999999999,
      icon: CategoryIcon.pay,
    ),
    Category(
      id: 'long',
      name: 'Groceries and household supplies for the whole apartment',
      group: BudgetGroup.expenses,
      budgetCents: 12345678,
      icon: CategoryIcon.shopping,
    ),
    Category(
      id: 'zero',
      name: 'Gifts',
      group: BudgetGroup.expenses,
      budgetCents: 0,
      icon: CategoryIcon.misc,
    ),
    Category(
      id: 'over',
      name: 'Eat Out',
      group: BudgetGroup.expenses,
      budgetCents: 30000,
      icon: CategoryIcon.food,
    ),
    Category(
      id: 'x',
      name: 'X',
      group: BudgetGroup.expenses,
      budgetCents: 100,
      icon: CategoryIcon.charging,
    ),
  ],
  transactions: [
    Transaction(
      id: 'w1',
      categoryId: 'pay',
      amountCents: 987654321,
      date: _oct(24),
      note: 'Bonus',
    ),
    Transaction(
      id: 'w2',
      categoryId: 'long',
      amountCents: 23456789,
      date: _oct(24),
      note: 'Costco run for the move, plus the big shelving unit, two lamps and a rug that will not fit in the car',
      location: 'Costco Wholesale Business Center, South San Francisco',
    ),
    Transaction(
      id: 'w3',
      categoryId: 'zero',
      amountCents: 4999,
      date: _oct(23),
      note: 'Quà sinh nhật cho mẹ 🎁 誕生日',
    ),
    Transaction(
      id: 'w4',
      categoryId: 'over',
      amountCents: 99999,
      date: _oct(22),
    ),
    Transaction(
      id: 'w5',
      categoryId: 'gone',
      amountCents: 1234,
      date: _oct(21),
      note: 'From a deleted category',
    ),
    Transaction(id: 'w6', categoryId: 'x', amountCents: 101, date: _oct(20)),
  ],
);

/// The budget is set up but nothing is logged yet.
final freshMonth = FinanceMonth(
  month: _october,
  categories: _sheetCategories,
  transactions: const [],
);

final emptyMonth = FinanceMonth(
  month: _october,
  categories: const [],
  transactions: const [],
);

BudgetPlan planOf(FinanceMonth month) => BudgetPlan(
  month: month.month,
  categories: [
    for (final c in month.categories)
      PlanCategory(
        id: c.id,
        group: c.group,
        name: c.name,
        icon: c.icon,
        amountCents: c.budgetCents,
        dueDay: c.dueDay,
      ),
  ],
);

/// More planned than comes in, long names, big amounts, a crowded group.
final worstPlan = BudgetPlan(
  month: _october,
  categories: [
    PlanCategory(
      id: 'pay',
      group: BudgetGroup.income,
      name: 'Paychecks',
      icon: CategoryIcon.pay,
      amountCents: 185000,
    ),
    PlanCategory(
      id: 'side',
      group: BudgetGroup.income,
      name: 'Side gig: wedding photo second shooter',
      icon: CategoryIcon.pay,
      amountCents: 12500,
    ),
    PlanCategory(
      id: 'invest',
      group: BudgetGroup.savings,
      name: 'Investment',
      icon: CategoryIcon.savings,
      amountCents: 9999999,
    ),
    PlanCategory(
      id: 'kaiser',
      group: BudgetGroup.bills,
      name: 'Kaiser dental and vision premium, family',
      icon: CategoryIcon.bill,
      amountCents: 41250,
      dueDay: 28,
    ),
    PlanCategory(
      id: 'car',
      group: BudgetGroup.bills,
      name: 'Car Payment',
      icon: CategoryIcon.bill,
      amountCents: 125000,
      dueDay: 11,
    ),
    PlanCategory(
      id: 'apple',
      group: BudgetGroup.bills,
      name: 'Apple',
      icon: CategoryIcon.bill,
      amountCents: 299,
      dueDay: 4,
    ),
    for (final (i, name) in [
      'Charging',
      'Eat Out',
      'Personal Care',
      'Shopping',
      'Misc',
      'Gifts',
      'Gym',
      'Haircuts',
      'Coffee',
    ].indexed)
      PlanCategory(
        id: 'e$i',
        group: BudgetGroup.expenses,
        name: name,
        icon: CategoryIcon.misc,
        amountCents: 4000 + i * 1500,
      ),
  ],
);

/// Serves a fixed month and keeps what's added in memory, or fails like a
/// dropped connection.
class FixtureFinanceRepository implements FinanceRepository {
  FixtureFinanceRepository(
    this.month, {
    this.plan,
    this.failWith,
    this.saveFailsWith,
    this.firstMonth,
    Map<DateTime, FinanceMonth> others = const {},
  }) : others = {...others},
       repeats = [
         ...{
           for (final m in [month, ...others.values])
             for (final r in m.repeating) r.id: r,
         }.values,
       ];

  FinanceMonth month;

  DateTime? firstMonth;

  /// Months with their own data; any other month gets [month].
  final Map<DateTime, FinanceMonth> others;

  /// Every repeat, stopped ones included; seeded from the months' `repeating`.
  final List<RepeatingEntry> repeats;

  final Set<String> stopped = {};

  int _logged = 0;

  /// The plan the budget screen edits; by default, [month]'s categories.
  BudgetPlan? plan;

  List<PlanEdit>? savedEdits;

  /// Every savePlan call's edits, failed ones included.
  final triedEdits = <List<PlanEdit>>[];
  String? failWith;

  /// Fails only saves, so a loaded screen can show a save error.
  String? saveFailsWith;

  /// Loads wait for this, so the loading skeletons can be seen.
  Future<void>? hold;

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    await hold;
    _check(failWith);
    final stored = others[DateTime(month.year, month.month)] ?? this.month;
    if (repeats.isEmpty) return stored;
    return FinanceMonth(
      month: stored.month,
      categories: stored.categories,
      transactions: stored.transactions,
      unplannedIncome: stored.unplannedIncome,
      repeating: [
        for (final r in repeats)
          if (!stopped.contains(r.id)) r,
      ],
    );
  }

  @override
  Future<SpendingHistory> loadHistory(DateTime today, {DateTime? from}) async {
    await hold;
    _check(failWith);
    final start = from ?? historyStart(today);
    return SpendingHistory(
      today: today,
      start: start,
      entries: _all.toList(),
      categories: {
        for (final m in [...others.values, month])
          for (final c in m.categories) c.id: c,
      }.values.toList(),
      hasEarlier: _all.any((t) => t.date.isBefore(start)),
    );
  }

  @override
  Future<DateTime?> firstDataMonth() async {
    _check(failWith);
    return firstMonth;
  }

  @override
  Future<void> addTransaction({
    required String id,
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
    String? location,
    bool everyMonth = false,
    List<ReceiptLine> items = const [],
    String? splitBillId,
    DateTime? savedAt,
  }) async {
    _check(saveFailsWith ?? failWith);
    final entry = Transaction(
      id: id,
      categoryId: categoryId,
      amountCents: amountCents,
      date: DateTime(date.year, date.month, date.day),
      note: note,
      location: location,
      items: items,
      splitBillId: splitBillId,
      createdAt: savedAt,
    );
    final old = _find(id);
    if (old == null) {
      _add(entry);
    } else {
      _replace(entry.copyWith(repeatingId: () => old.repeatingId));
      if (old.repeatingId case final repeat?) stopped.add(repeat);
    }
    if (everyMonth) await startRepeating(id);
  }

  @override
  Future<void> updateTransaction(
    Transaction transaction, {
    Transaction? from,
  }) async {
    _check(saveFailsWith ?? failWith);
    final old = _find(transaction.id);
    if (old == null) return;
    // An edit never changes which repeat the entry belongs to.
    final next =
        (from == null ? transaction : withChanges(old, from, transaction))
            .copyWith(repeatingId: () => old.repeatingId);
    final id = next.repeatingId;
    if (id != null && _isLogged(id, next.date, except: next.id)) {
      throw const FinanceFailure(
        'This repeating entry is already logged in that month.',
      );
    }
    _replace(next);
    final changed =
        next.categoryId != old.categoryId ||
        next.amountCents != old.amountCents ||
        next.note != old.note ||
        next.location != old.location;
    if (id == null || !changed) return;
    final newer = _all.any(
      (t) =>
          t.repeatingId == id && t.id != next.id && t.date.isAfter(next.date),
    );
    if (newer) return;
    final i = repeats.indexWhere((r) => r.id == id);
    if (i < 0) return;
    repeats[i] = _repeatFrom(
      next,
      id: id,
      dayOfMonth: repeats[i].dayOfMonth,
      startsMonth: repeats[i].startsMonth,
    );
  }

  @override
  Future<void> deleteTransaction(String id) async {
    _check(saveFailsWith ?? failWith);
    month = _without(month, id);
    others.updateAll((_, m) => _without(m, id));
  }

  @override
  Future<void> restoreTransaction(Transaction transaction) async {
    _check(saveFailsWith ?? failWith);
    final id = transaction.repeatingId;
    if (id != null && _isLogged(id, transaction.date)) {
      throw const FinanceFailure("Couldn't put it back. Try again.");
    }
    _add(transaction);
  }

  @override
  Future<String> startRepeating(String transactionId) async {
    _check(saveFailsWith ?? failWith);
    final entry = _find(transactionId);
    if (entry == null) {
      throw const FinanceFailure("Couldn't turn on Every month. Try again.");
    }
    final linked = entry.repeatingId;
    if (linked != null) {
      if (stopped.remove(linked)) {
        final newest = (await newestRepeatLog(linked))!.date;
        final i = repeats.indexWhere((r) => r.id == linked);
        repeats[i] = _repeatFrom(
          entry,
          id: linked,
          dayOfMonth: entry.date.day,
          startsMonth: DateTime(newest.year, newest.month),
        );
      }
      return linked;
    }
    final id = 'repeat${repeats.length}';
    repeats.add(
      _repeatFrom(
        entry,
        id: id,
        dayOfMonth: entry.date.day,
        startsMonth: DateTime(entry.date.year, entry.date.month),
      ),
    );
    _replace(entry.copyWith(repeatingId: () => id));
    return id;
  }

  @override
  Future<void> stopRepeating(String repeatingId) async {
    _check(saveFailsWith ?? failWith);
    stopped.add(repeatingId);
  }

  @override
  Future<void> resumeRepeating(String repeatingId) async {
    _check(saveFailsWith ?? failWith);
    stopped.remove(repeatingId);
  }

  @override
  Future<Transaction?> logRepeat(
    RepeatingEntry repeat,
    DateTime date, {
    required String title,
  }) async {
    _check(saveFailsWith ?? failWith);
    if (_isLogged(repeat.id, date)) return null;
    final entry = Transaction(
      id: 'logged${_logged++}',
      categoryId: repeat.categoryId,
      amountCents: repeat.amountCents,
      date: DateTime(date.year, date.month, date.day),
      note: repeat.note,
      location: repeat.location,
      repeatingId: repeat.id,
    );
    _add(entry);
    return entry;
  }

  @override
  Future<Transaction?> newestRepeatLog(String repeatingId) async {
    _check(failWith);
    Transaction? newest;
    for (final t in _all) {
      if (t.repeatingId != repeatingId) continue;
      if (newest == null || t.date.isAfter(newest.date)) newest = t;
    }
    return newest;
  }

  @override
  Future<String?> repeatOf(String transactionId) async {
    _check(failWith);
    return _all.where((t) => t.id == transactionId).firstOrNull?.repeatingId;
  }

  void _check(String? failure) {
    if (failure != null) throw FinanceFailure(failure);
  }

  Iterable<Transaction> get _all => {
    for (final m in [month, ...others.values])
      for (final t in m.transactions) t.id: t,
  }.values;

  Transaction? _find(String id) {
    for (final t in _all) {
      if (t.id == id) return t;
    }
    return null;
  }

  bool _isLogged(String repeatingId, DateTime date, {String? except}) =>
      _all.any(
        (t) =>
            t.repeatingId == repeatingId &&
            t.id != except &&
            t.date.year == date.year &&
            t.date.month == date.month,
      );

  static RepeatingEntry _repeatFrom(
    Transaction entry, {
    required String id,
    required int dayOfMonth,
    required DateTime startsMonth,
  }) => RepeatingEntry(
    id: id,
    categoryId: entry.categoryId,
    amountCents: entry.amountCents,
    note: entry.note,
    location: entry.location,
    dayOfMonth: dayOfMonth,
    startsMonth: startsMonth,
  );

  /// Adds to the month [entry] is dated in, when it has its own data.
  void _add(Transaction entry) {
    final key = DateTime(entry.date.year, entry.date.month);
    final other = others[key];
    if (other == null) {
      month = _withTransactions(month, [...month.transactions, entry]);
    } else {
      others[key] = _withTransactions(other, [...other.transactions, entry]);
    }
  }

  void _replace(Transaction entry) {
    FinanceMonth swap(FinanceMonth m) => _withTransactions(m, [
      for (final t in m.transactions) t.id == entry.id ? entry : t,
    ]);
    month = swap(month);
    others.updateAll((_, m) => swap(m));
  }

  static FinanceMonth _without(FinanceMonth m, String id) =>
      _withTransactions(m, [
        for (final t in m.transactions)
          if (t.id != id) t,
      ]);

  static FinanceMonth _withTransactions(
    FinanceMonth m,
    List<Transaction> transactions,
  ) => FinanceMonth(
    month: m.month,
    categories: m.categories,
    transactions: transactions,
    repeating: m.repeating,
    unplannedIncome: m.unplannedIncome,
  );

  @override
  Future<BudgetPlan> loadPlan(DateTime month) async {
    await hold;
    final failure = failWith;
    if (failure != null) throw FinanceFailure(failure);
    return plan ?? planOf(this.month);
  }

  @override
  Future<void> savePlan(DateTime month, List<PlanEdit> edits) async {
    triedEdits.add(edits);
    final failure = saveFailsWith ?? failWith;
    if (failure != null) throw FinanceFailure(failure);
    savedEdits = edits;
    final current = plan ?? planOf(this.month);
    final byId = {for (final e in edits) ?e.category.id: e.category};
    var added = 0;
    plan = BudgetPlan(
      month: month,
      categories: [
        for (final c in current.categories)
          if (!(byId[c.id]?.removed ?? false)) byId[c.id] ?? c,
        for (final e in edits)
          if (e.category.id == null)
            PlanCategory(
              id: 'new${added++}',
              group: e.category.group,
              name: e.category.name,
              icon: e.category.icon,
              amountCents: e.category.amountCents,
              dueDay: e.category.dueDay,
            ),
      ],
    );
  }
}
