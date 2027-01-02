import '../domain/analytics.dart';
import '../domain/budget_plan.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/starter_budget.dart';

/// A believable month for the first-run tour. In memory only: it never
/// touches Supabase, and every write is ignored.
class SampleFinanceRepository implements FinanceRepository {
  /// [groupCents] are the user's starter amounts per out-group; without
  /// them a $4,200 50/30/20 split stands in. [now] is the day the sample
  /// month is built around.
  SampleFinanceRepository({
    int? incomeCents,
    Map<BudgetGroup, int>? groupCents,
    DateTime? now,
  }) : _today = _day(now ?? DateTime.now()),
       _income = incomeCents ?? _defaultIncome,
       _groups = groupCents ?? _defaultGroups(incomeCents ?? _defaultIncome);

  static const _defaultIncome = 420000;

  static Map<BudgetGroup, int> _defaultGroups(int income) =>
      splitCents(income, StarterSplit.fiftyThirtyTwenty.percents);

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  final DateTime _today;
  final int _income;
  final Map<BudgetGroup, int> _groups;

  late final DateTime _month = DateTime(_today.year, _today.month);

  late final List<PlanCategory> _plan = [
    for (final e in starterEdits(_income, _groups)) e.category,
  ];

  // Sample entries as (category name, cents, days ago, note, place), spread
  // so they stay inside the month and never exceed what a group plans.
  static const _entries = [
    ('Income', 0, 0, 'Paycheck', null),
    ('Bills', 0, 1, 'Rent', null),
    ('Expenses', 1850, 0, 'Lunch', 'Corner Bistro'),
    ('Expenses', 2750, 1, 'Bus pass', null),
    ('Expenses', 6420, 2, 'Weekly shop', 'Greenfield Market'),
    ('Expenses', 1240, 3, 'Coffee beans', 'Daily Grind'),
    ('Expenses', 3800, 4, 'Dinner out', 'Harbor Kitchen'),
    ('Expenses', 1575, 5, 'Pharmacy', null),
    ('Expenses', 2200, 6, 'Movie night', null),
    ('Expenses', 990, 7, 'Streaming', null),
  ];

  List<Category> get _categories => [
    for (final (i, c) in _plan.indexed)
      Category(
        id: 'sample-c$i',
        name: c.name,
        group: c.group,
        budgetCents: c.amountCents,
        icon: c.icon,
      ),
  ];

  List<Transaction> get _transactions {
    final byName = {for (final c in _categories) c.name: c};
    final out = <Transaction>[];
    for (final (i, (name, cents, ago, note, place)) in _entries.indexed) {
      final category = byName[name];
      if (category == null) continue;
      final day = _today.subtract(Duration(days: ago));
      if (day.month != _month.month) continue;
      // Paycheck and rent are the whole planned amount.
      final amount = cents == 0 ? category.budgetCents : cents;
      if (amount <= 0) continue;
      out.add(
        Transaction(
          id: 'sample-t$i',
          categoryId: category.id,
          amountCents: amount,
          date: day,
          note: note,
          location: place,
          createdAt: day.add(const Duration(hours: 12)),
        ),
      );
    }
    return out;
  }

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    final isSample = month.year == _month.year && month.month == _month.month;
    return FinanceMonth(
      month: month,
      categories: isSample ? _categories : const [],
      transactions: isSample ? _transactions : const [],
    );
  }

  /// The sample month, and five before it at a little more or less, so the
  /// tour's charts have something to compare.
  @override
  Future<SpendingHistory> loadHistory(DateTime today, {DateTime? from}) async {
    // Percent of this month, oldest first.
    const past = [92, 108, 97, 115, 104];
    final current = _transactions;
    return SpendingHistory(
      today: _today,
      start: from,
      categories: _categories,
      entries: [
        for (final (i, percent) in past.indexed)
          for (final t in current)
            Transaction(
              id: '${t.id}-m$i',
              categoryId: t.categoryId,
              amountCents: (t.amountCents * percent / 100).round(),
              date: DateTime(
                _month.year,
                _month.month - (past.length - i),
                t.date.day,
              ),
              note: t.note,
              location: t.location,
            ),
        ...current,
      ],
    );
  }

  @override
  Future<DateTime?> firstDataMonth() async => _month;

  @override
  Future<BudgetPlan> loadPlan(DateTime month) async =>
      BudgetPlan(month: month, categories: _plan);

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
  }) async {}

  @override
  Future<String> startRepeating(String transactionId) async => '';

  @override
  Future<void> stopRepeating(String repeatingId) async {}

  @override
  Future<void> resumeRepeating(String repeatingId) async {}

  @override
  Future<Transaction?> logRepeat(
    RepeatingEntry repeat,
    DateTime date, {
    required String title,
  }) async => null;

  @override
  Future<Transaction?> newestRepeatLog(String repeatingId) async => null;

  @override
  Future<String?> repeatOf(String transactionId) async => null;

  @override
  Future<void> updateTransaction(
    Transaction transaction, {
    Transaction? from,
  }) async {}

  @override
  Future<void> deleteTransaction(String id) async {}

  @override
  Future<void> restoreTransaction(Transaction transaction) async {}

  @override
  Future<void> savePlan(DateTime month, List<PlanEdit> edits) async {}
}
