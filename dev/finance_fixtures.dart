// Dev-only data for the finance screens: the owner's budget sheet with a
// realistic October, and worst cases. Used by the dev harness and tests;
// never built into the APK.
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
      note: 'Pho Saigon',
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

/// Serves a fixed month and keeps what's added in memory, or fails like a
/// dropped connection.
class FixtureFinanceRepository implements FinanceRepository {
  FixtureFinanceRepository(this.month, {this.failWith, this.saveFailsWith});

  FinanceMonth month;
  String? failWith;

  /// Fails only saves, so a loaded screen can show a save error.
  String? saveFailsWith;

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    final failure = failWith;
    if (failure != null) throw FinanceFailure(failure);
    return this.month;
  }

  @override
  Future<void> addTransaction({
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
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
        ),
      ],
    );
  }
}
