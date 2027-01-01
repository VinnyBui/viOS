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
  final nov = Span.month(_nov(1)), dec = Span.month(_dec(1));
  final both = Span(_nov(1), _dec(31));

  SpendingHistory of(
    List<Transaction> entries, {
    DateTime? today,
    DateTime? start,
    bool hasEarlier = false,
  }) => SpendingHistory(
    today: today ?? _dec(15),
    start: start,
    categories: _categories,
    entries: entries,
    hasEarlier: hasEarlier,
  );

  test('spending is expenses, bills and debt; savings apart', () {
    expect(_anna().total(dec), 159670);
    expect(_anna().total(nov), 164080);
    expect(_anna().total(both), 323750);
  });

  test('this month is set against the same days of last month', () {
    final c = _anna().comparison(_dec(1))!;
    expect(c.before, _nov(1));
    expect(c.sameDays, isTrue);
    expect(c.beforeCents, 154350);
    expect(c.differenceCents, 5320);
  });

  test('clamps to a shorter last month', () {
    final c = of([
      _t('groceries', 100, DateTime(2027, 2, 28)),
    ], today: DateTime(2027, 3, 31)).comparison(DateTime(2027, 3))!;
    expect(c.beforeCents, 100);
  });

  test('a past month is set against the whole month before', () {
    final history = of([
      _t('groceries', 300, DateTime(2026, 10, 30)),
      _t('groceries', 500, _nov(2)),
    ]);
    final c = history.comparison(_nov(1))!;
    expect(c.sameDays, isFalse);
    expect((c.beforeCents, c.differenceCents), (300, 200));
  });

  test('on the 1st only last month is named', () {
    final c = of([
      _t('groceries', 300, _nov(20)),
    ], today: _dec(1)).comparison(_dec(1))!;
    expect((c.beforeCents, c.differenceCents), (300, null));
  });

  test('nothing logged before means no comparison', () {
    final history = of([_t('groceries', 100, _dec(2))]);
    expect(history.comparison(_dec(1)), isNull);
    expect(history.monthly(6).map((m) => m.month), [_dec(1)]);
    expect(history.monthly(6).single.soFar, isTrue);
    expect(history.average(6), isNull);
    expect(history.running(_nov(1)), isEmpty);
  });

  test('months start at the first entry, or fill the period', () {
    expect(
      [for (final m in _anna().monthly(3)) (m.month.month, m.cents, m.soFar)],
      [(11, 164080, false), (12, 159670, true)],
    );
    final older = of(const [], hasEarlier: true);
    expect(older.isEmpty, isFalse);
    expect(older.monthly(6).map((m) => m.month.month), [7, 8, 9, 10, 11, 12]);
    expect(older.monthly(3).map((m) => m.month.month), [10, 11, 12]);
    expect(of(const []).monthly(6), isEmpty);
  });

  test('the average leaves out the month in progress', () {
    final one = _anna().average(6)!;
    expect((one.cents, one.months, one.latest), (164080, 1, _nov(1)));
    final two = of([
      _t('groceries', 100, DateTime(2026, 10, 2)),
      _t('groceries', 301, _nov(2)),
      _t('groceries', 9999, _dec(2)),
    ]).average(3)!;
    expect((two.cents, two.months), (201, 2));
  });

  test('an earlier start reaches further back, and six months stay six', () {
    final history = of([
      _t('groceries', 100, DateTime(2026, 2, 3)),
    ], start: DateTime(2026, 2));
    expect(history.total(Span.month(DateTime(2026, 2))), 100);
    expect(history.monthly(6).first.month, DateTime(2026, 7));
    expect(of([_t('groceries', 100, DateTime(2026, 2, 3))]).entries, isEmpty);
  });

  test('running totals stop today, and fill a past month', () {
    final current = _anna().running(_dec(1));
    expect(current, hasLength(15));
    expect(current.first, 120000);
    expect(current.last, 159670);
    final past = _anna().running(_nov(1));
    expect(past, hasLength(30));
    expect(past.last, 164080);
  });

  test('weeks split on the 8th, 15th, 22nd and 29th', () {
    final history = of([
      for (final day in [1, 7, 8, 14, 15, 21, 22, 28, 29, 30])
        _t('groceries', 100, _nov(day)),
    ]);
    expect(history.weekly(_nov(1)), [200, 200, 200, 200, 200]);
    expect(weekOf(_nov(1), 4)!.last, _nov(30));
    expect(weekOf(DateTime(2027, 2), 4), isNull);
    expect(history.drillIn(DrillDays(weekOf(_nov(1), 0)!)), hasLength(2));
  });

  test('categories are ranked by amount over the period', () {
    final history = _anna();
    expect(history.categorySpend(dec).map((c) => c.category.id), [
      'rent',
      'car',
      'eating',
      'groceries',
    ]);
    expect(_sum(history.drillIn(DrillCategory('eating', dec))), 7750);
    expect(_sum(history.drillIn(DrillCategory('eating', both))), 14490);

    final month = FinanceMonth(
      month: _dec(1),
      categories: [_category('eating', BudgetGroup.expenses, 500)],
      transactions: const [],
    );
    final eating = history.categorySpend(dec)[2];
    expect(eating.budgetCents(month), 500);
    expect(history.categorySpend(dec).first.budgetCents(month), isNull);
  });

  test('places match spellings and keep the newest', () {
    final history = _anna();
    final top = history.places(both);
    final bistro = top.places.firstWhere((p) => p.key == 'corner bistro');
    expect(bistro.cents, 10450);
    expect(bistro.visits, 3);
    expect(bistro.name, 'corner bistro #12');
    expect(top.places.first.key, 'green market');
    expect(_sum(history.drillIn(DrillPlace(bistro.key, both))), 10450);
    expect(_sum(history.drillIn(DrillPlace(bistro.key, dec))), 5950);
  });

  test('places need two visits, rank by visits then amount, with no cap', () {
    final top = of([
      _t('eating', 90000, _dec(1), 'Once Only'),
      for (var i = 1; i <= 3; i++) _t('eating', 100, _dec(i), 'Often'),
      for (final (p, name) in ['A', 'B', 'C', 'D', 'E', 'F'].indexed)
        for (var i = 1; i <= 2; i++)
          _t('eating', 200 + p, _dec(i), 'Twice $name'),
    ]).places(dec);
    expect(top.places, hasLength(7));
    expect(
      [for (final p in top.places.take(3)) p.name],
      ['Often', 'Twice F', 'Twice E'],
    );

    final once = of([_t('eating', 100, _dec(1), 'Once Only')]).places(dec);
    expect(once.places, isEmpty);
    expect(once.anyPlaced, isTrue);
    expect(of([_t('eating', 100, _dec(1))]).places(dec).anyPlaced, isFalse);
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

  test('a span lists its entries, newest first', () {
    final list = _anna().drillIn(DrillDays(nov));
    expect(_sum(list), 164080);
    expect(list.first.date, _nov(22));
    expect(list.last.date, _nov(1));
  });

  test('leaves out entries dated after today', () {
    expect(of([_t('groceries', 100, _dec(16))]).total(dec), 0);
  });
}
