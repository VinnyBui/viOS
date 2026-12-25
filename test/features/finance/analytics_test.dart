import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/domain/analytics.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';

Category _category(String id, BudgetGroup group, [int budget = 0]) => Category(
  id: id,
  name: id,
  group: group,
  budgetCents: budget,
  icon: CategoryIcon.misc,
);

final _categories = [
  _category('rent', BudgetGroup.bills),
  _category('pay', BudgetGroup.income),
  _category('groceries', BudgetGroup.expenses),
  _category('eating', BudgetGroup.expenses),
  _category('fund', BudgetGroup.savings),
  _category('car', BudgetGroup.debt),
];

var _id = 0;
Transaction _t(String category, int cents, DateTime date, [String? place]) =>
    Transaction(
      id: 't${_id++}',
      categoryId: category,
      amountCents: cents,
      date: date,
      location: place,
    );

DateTime _nov(int day) => DateTime(2026, 11, day);
DateTime _dec(int day) => DateTime(2026, 12, day);

/// The spec's evaluation fixture.
SpendingHistory _anna() => SpendingHistory(
  today: _dec(15),
  categories: _categories,
  entries: [
    _t('rent', 120000, _nov(1)),
    _t('pay', 300000, _nov(1)),
    _t('groceries', 7110, _nov(3), 'Green Market'),
    _t('eating', 2240, _nov(8), 'Harbor Cafe'),
    _t('fund', 30000, _nov(10)),
    _t('car', 25000, _nov(11)),
    _t('eating', 4500, _nov(20), 'Corner Bistro'),
    _t('groceries', 5230, _nov(22), 'Green Market'),
    _t('rent', 120000, _dec(1)),
    _t('pay', 300000, _dec(1)),
    _t('groceries', 6420, _dec(2), 'Green Market'),
    _t('eating', 2850, _dec(5), 'Corner Bistro'),
    _t('eating', 3100, _dec(9), 'corner bistro #12'),
    _t('fund', 30000, _dec(10)),
    _t('car', 25000, _dec(11)),
    _t('eating', 1800, _dec(12)),
    _t('groceries', 500, _dec(13), 'Kiosk'),
  ],
);

int _sum(List<Transaction> list) => list.fold(0, (s, t) => s + t.amountCents);

void main() {
  test('spending is expenses, bills and debt; savings apart', () {
    final history = _anna();
    expect(history.spending.totalCents, 159670);
    expect(history.spending.billsCents, 120000);
    expect(history.spending.debtCents, 25000);
    expect(history.spending.expensesCents, 14670);
  });

  test('compares the same days of last month', () {
    final c = _anna().comparison!;
    expect(c.cents, 159670);
    expect(c.lastCents, 154350);
    expect(c.differenceCents, 5320);
    expect(c.lastFullCents, 164080);
    expect((c.from, c.to), (_dec(1), _dec(15)));
    expect((c.lastFrom, c.lastTo), (_nov(1), _nov(15)));
  });

  test('clamps to a shorter last month', () {
    final c = SpendingHistory(
      today: DateTime(2027, 3, 31),
      categories: _categories,
      entries: [_t('groceries', 100, DateTime(2027, 2, 28))],
    ).comparison!;
    expect(c.lastTo, DateTime(2027, 2, 28));
    expect(c.lastCents, 100);
  });

  test('one month of data has no comparison and one bar', () {
    final history = SpendingHistory(
      today: _dec(15),
      categories: _categories,
      entries: [_t('groceries', 100, _dec(2))],
    );
    expect(history.comparison, isNull);
    expect(history.monthly.map((m) => m.month), [DateTime(2026, 12)]);
    expect(history.monthly.single.soFar, isTrue);
  });

  test('monthly totals start at the first entry, or fill all six', () {
    expect(
      [for (final m in _anna().monthly) (m.month.month, m.cents, m.soFar)],
      [(11, 164080, false), (12, 159670, true)],
    );
    final older = SpendingHistory(
      today: _dec(15),
      categories: _categories,
      entries: const [],
      hasEarlier: true,
    );
    expect(older.isEmpty, isFalse);
    expect(older.monthly.map((m) => m.month.month), [7, 8, 9, 10, 11, 12]);
    expect(
      SpendingHistory(
        today: _dec(15),
        categories: _categories,
        entries: const [],
      ).monthly,
      isEmpty,
    );
  });

  test('top five categories, the rest as Other', () {
    final categories = [
      for (var i = 0; i < 7; i++)
        _category('c$i', BudgetGroup.expenses, i == 6 ? 500 : 0),
    ];
    final history = SpendingHistory(
      today: _dec(15),
      categories: categories,
      entries: [for (var i = 0; i < 7; i++) _t('c$i', (i + 1) * 100, _dec(2))],
    );
    final biggest = history.biggestCategories();
    expect(biggest.top.map((c) => c.category.id), [
      'c6',
      'c5',
      'c4',
      'c3',
      'c2',
    ]);
    expect(biggest.otherCents, 300);
    expect(_sum(history.drillIn(const DrillOther())), 300);
    expect(_sum(history.drillIn(const DrillCategory('c6'))), 700);

    final month = FinanceMonth(
      month: _dec(1),
      categories: categories,
      transactions: const [],
    );
    expect(biggest.top.first.budgetCents(month), 500);
    expect(biggest.top.first.leftCents(month), -200);
    expect(biggest.top[1].leftCents(month), isNull);
  });

  test('places match spellings and keep the newest', () {
    final history = _anna();
    final top = history.topPlaces();
    final bistro = top.places.firstWhere((p) => p.key == 'corner bistro');
    expect(bistro.cents, 10450);
    expect(bistro.visits, 3);
    expect(bistro.name, 'corner bistro #12');
    expect(top.places.first.key, 'green market');
    // Rent twice, the car loan twice and the placeless lunch.
    expect(top.unplacedCount, 5);
    expect(_sum(history.drillIn(DrillPlace(bistro.key))), 10450);
  });

  test('top places need two visits and rank by visits, then amount', () {
    SpendingHistory of(List<Transaction> entries) => SpendingHistory(
      today: _dec(15),
      categories: _categories,
      entries: entries,
    );
    final top = of([
      _t('eating', 90000, _dec(1), 'Once Only'),
      for (var i = 1; i <= 3; i++) _t('eating', 100, _dec(i), 'Often'),
      for (var i = 1; i <= 2; i++) _t('eating', 200, _dec(i), 'Cheap Twice'),
      for (var i = 1; i <= 2; i++) _t('eating', 5000, _dec(i), 'Dear Twice'),
    ]).topPlaces();
    expect(
      [for (final p in top.places) (p.name, p.visits)],
      [('Often', 3), ('Dear Twice', 2), ('Cheap Twice', 2)],
    );
    expect(top.unplacedCount, 0);

    final once = of([_t('eating', 100, _dec(1), 'Once Only')]).topPlaces();
    expect(once.places, isEmpty);
    expect(once.anyPlaced, isTrue);
    expect(of([_t('eating', 100, _dec(1))]).topPlaces().anyPlaced, isFalse);
  });

  test('placeKey ignores case, punctuation and a store number', () {
    expect(placeKey('  Corner Bistro #12 '), 'corner bistro');
    expect(placeKey("Joe's Diner."), 'joes diner');
    expect(placeKey('Shell 1234'), 'shell');
    expect(placeKey('Café Löwe'), 'café löwe');
    expect(placeKey('7-Eleven'), '7eleven');
    expect(placeKey('#12'), '#12');
    expect(placeKey('Corner Bistr'), isNot('corner bistro'));
  });

  test('a month bar lists its entries, newest first', () {
    final list = _anna().drillIn(DrillMonth(DateTime(2026, 11)));
    expect(_sum(list), 164080);
    expect(list.first.date, _nov(22));
    expect(list.last.date, _nov(1));
  });

  test('leaves out entries dated after today', () {
    final history = SpendingHistory(
      today: _dec(15),
      categories: _categories,
      entries: [_t('groceries', 100, _dec(16))],
    );
    expect(history.spending.totalCents, 0);
  });
}
