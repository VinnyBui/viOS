import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/analytics.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';

const _groceries = Category(
  id: 'g',
  name: 'Groceries',
  icon: CategoryIcon.shopping,
  group: BudgetGroup.expenses,
  budgetCents: 0,
);
const _rent = Category(
  id: 'r',
  name: 'Rent',
  icon: CategoryIcon.misc,
  group: BudgetGroup.bills,
  budgetCents: 0,
);

var _id = 0;

Transaction _t(
  DateTime date,
  int cents, {
  String category = 'g',
  String? place,
}) => Transaction(
  id: '${_id++}',
  categoryId: category,
  amountCents: cents,
  date: date,
  location: place,
);

SpendingHistory _history(DateTime today, List<Transaction> entries) =>
    SpendingHistory(
      today: today,
      entries: entries,
      categories: const [_groceries, _rent],
    );

void main() {
  test('every row adds up to its drill-in, in every period', () {
    final today = DateTime(2027, 2, 28);
    final history = _history(today, [
      for (var m = -5; m <= 0; m++)
        for (var d = 1; d <= 31; d += 3)
          if (DateTime(2027, 2 + m, d).month == DateTime(2027, 2 + m).month)
            _t(
              DateTime(2027, 2 + m, d),
              1000 + d * 7 - m,
              category: d % 2 == 0 ? 'r' : 'g',
              place: ['Corner Bistro', 'corner bistro #12', '', null][d % 4],
            ),
    ]);
    int sum(DrillIn filter) =>
        history.drillIn(filter).fold(0, (s, t) => s + t.amountCents);

    for (final span in [
      Span.month(DateTime(2027, 2)),
      Span(DateTime(2026, 12), DateTime(2027, 2, 28)),
      Span(DateTime(2026, 9), DateTime(2027, 2, 28)),
    ]) {
      final categories = history.categorySpend(span);
      for (final c in categories) {
        expect(sum(DrillCategory(c.category.id, span)), c.cents);
      }
      expect(categories.fold(0, (s, c) => s + c.cents), history.total(span));
      for (final p in history.places(span).places) {
        expect(history.drillIn(DrillPlace(p.key, span)), hasLength(p.visits));
        expect(sum(DrillPlace(p.key, span)), p.cents);
      }
    }
    final weeks = history.weekly(DateTime(2027));
    expect(
      weeks.fold(0, (s, w) => s + w),
      history.total(Span.month(DateTime(2027))),
    );
  });

  test('the last days of March compare with all of a shorter February', () {
    final c = _history(DateTime(2027, 3, 31), [
      _t(DateTime(2027, 2, 28), 500),
      _t(DateTime(2027, 3, 31), 900),
    ]).comparison(DateTime(2027, 3))!;
    expect(c.beforeCents, 500);
    expect(c.differenceCents, 400);
  });

  test('January is set against December of the year before', () {
    final history = _history(DateTime(2027, 1, 1), [
      _t(DateTime(2026, 12, 31), 700),
    ]);
    final c = history.comparison(DateTime(2027))!;
    expect(c.before, DateTime(2026, 12));
    expect(c.beforeCents, 700);
    expect(c.differenceCents, isNull);
    expect(history.average(3)!.latest, DateTime(2026, 12));
    expect(history.running(DateTime(2027)), [0]);
  });
}
