// Dev-only data for the finance screens: the owner's budget sheet with a
// realistic October, and worst cases. Used by the dev harness and tests;
// never built into the APK.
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
    group: BudgetGroup.bills,
    budgetCents: 2000,
    icon: CategoryIcon.bill,
  ),
  Category(
    id: 'apple',
    name: 'Apple',
    group: BudgetGroup.bills,
    budgetCents: 299,
    icon: CategoryIcon.bill,
  ),
  Category(
    id: 'insurance',
    name: 'Car Insurance',
    group: BudgetGroup.bills,
    budgetCents: 26227,
    icon: CategoryIcon.bill,
  ),
  Category(
    id: 'car',
    name: 'Car Payment',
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
    group: BudgetGroup.debt,
    budgetCents: 18000,
    icon: CategoryIcon.loan,
  ),
  Category(
    id: 'student',
    name: 'Student Loan',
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

/// The demo month with a Claude bill higher than planned: bills go over.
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

const _dueDays = {
  'Claude': 1,
  'Apple': 4,
  'Car Insurance': 11,
  'Car Payment': 11,
  'Discover Loan': 6,
  'Student Loan': 17,
};

/// [month]'s categories as the budget screen edits them.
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
        dueDay: _dueDays[c.name],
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
    this.others = const {},
  });

  FinanceMonth month;

  /// How far back the month sheet goes.
  DateTime? firstMonth;

  /// Months with their own data; any other month gets [month].
  final Map<DateTime, FinanceMonth> others;

  /// The plan the budget screen edits; by default, [month]'s categories.
  BudgetPlan? plan;

  /// What the last plan save sent.
  List<PlanEdit>? savedEdits;
  String? failWith;

  /// Fails only saves, so a loaded screen can show a save error.
  String? saveFailsWith;

  /// Loads wait for this, so the loading skeletons can be seen.
  Future<void>? hold;

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    await hold;
    final failure = failWith;
    if (failure != null) throw FinanceFailure(failure);
    return others[DateTime(month.year, month.month)] ?? this.month;
  }

  @override
  Future<DateTime?> firstDataMonth() async {
    final failure = failWith;
    if (failure != null) throw FinanceFailure(failure);
    return firstMonth;
  }

  @override
  Future<void> addTransaction({
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
    String? location,
  }) async {
    final failure = saveFailsWith ?? failWith;
    if (failure != null) throw FinanceFailure(failure);
    month = FinanceMonth(
      month: month.month,
      categories: month.categories,
      transactions: [
        ...month.transactions,
        Transaction(
          id: 'added${month.transactions.length}',
          categoryId: categoryId,
          amountCents: amountCents,
          date: DateTime(date.year, date.month, date.day),
          note: note,
          location: location,
        ),
      ],
    );
  }

  @override
  Future<void> updateTransaction(Transaction transaction) async {
    final failure = saveFailsWith ?? failWith;
    if (failure != null) throw FinanceFailure(failure);
    _setTransactions([
      for (final t in month.transactions)
        t.id == transaction.id ? transaction : t,
    ]);
  }

  @override
  Future<void> deleteTransaction(String id) async {
    final failure = saveFailsWith ?? failWith;
    if (failure != null) throw FinanceFailure(failure);
    _setTransactions([
      for (final t in month.transactions)
        if (t.id != id) t,
    ]);
  }

  @override
  Future<void> restoreTransaction(Transaction transaction) async {
    final failure = saveFailsWith ?? failWith;
    if (failure != null) throw FinanceFailure(failure);
    _setTransactions([...month.transactions, transaction]);
  }

  void _setTransactions(List<Transaction> transactions) => month = FinanceMonth(
    month: month.month,
    categories: month.categories,
    transactions: transactions,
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
