import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import '../../../dev/finance_fixtures.dart';

Future<FixtureFinanceRepository> _pump(
  WidgetTester tester,
  FinanceMonth month, {
  Size size = const Size(390, 844),
  double textScale = 1,
  String? failWith,
  DateTime? today,
  FixtureFinanceRepository? repo,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final repository =
      repo ?? FixtureFinanceRepository(month, failWith: failWith);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeRepositoryProvider.overrideWithValue(repository),
        todayProvider.overrideWithValue(today ?? fixtureToday),
      ],
      child: MaterialApp(
        theme: AppTheme.night(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const FinanceHomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

/// Friday, Jan 1 2027: the week began on Monday, Dec 28.
final _newYear = DateTime(2027, 1, 1);

/// Each month has its own category ids, so income is only recognised by the
/// plan of the month it's in.
FinanceMonth _weekMonth(DateTime month, List<(int, int)> entries, int pay) {
  final eat = Category(
    id: 'eat-${month.month}',
    name: 'Eat Out',
    group: BudgetGroup.expenses,
    budgetCents: 20000,
    icon: CategoryIcon.food,
  );
  final income = Category(
    id: 'pay-${month.month}',
    name: 'Pay',
    group: BudgetGroup.income,
    budgetCents: 100000,
    icon: CategoryIcon.pay,
  );
  return FinanceMonth(
    month: month,
    categories: [eat, income],
    transactions: [
      for (final (day, cents) in entries)
        Transaction(
          id: '${month.month}-$day',
          categoryId: eat.id,
          amountCents: cents,
          date: DateTime(month.year, month.month, day),
        ),
      Transaction(
        id: '${month.month}-pay',
        categoryId: income.id,
        amountCents: pay,
        date: DateTime(month.year, month.month, month.month == 12 ? 31 : 1),
      ),
    ],
  );
}

final _january = _weekMonth(DateTime(2027), [(1, 500)], 90000);

/// Dec 27 is the Sunday before, so it stays out of the week.
FinanceMonth _december([List<(int, int)> more = const []]) => _weekMonth(
  DateTime(2026, 12),
  [(27, 7000), (28, 1000), (31, 2000), ...more],
  80000,
);

class _WeekRepository extends FixtureFinanceRepository {
  _WeekRepository({this.lastMonth})
    : super(_january, others: {DateTime(2026, 12): _december()});

  /// Stands in for December's load, to hold or fail it.
  Future<FinanceMonth> Function()? lastMonth;

  final loaded = <DateTime>[];

  @override
  Future<FinanceMonth> loadMonth(DateTime month) {
    loaded.add(month);
    if (month.month == 12 && lastMonth != null) return lastMonth!();
    return super.loadMonth(month);
  }
}

const _overtime = Category(
  id: 'ot',
  name: 'Overtime',
  group: BudgetGroup.income,
  budgetCents: 0,
  icon: CategoryIcon.pay,
);

/// The demo month with no income planned, and pay under a removed category.
final _removedPay = FinanceMonth(
  month: demoMonth.month,
  categories: [
    for (final c in demoMonth.categories)
      if (c.group != BudgetGroup.income) c,
  ],
  unplannedIncome: const [_overtime],
  transactions: [
    Transaction(
      id: 'ot-pay',
      categoryId: _overtime.id,
      amountCents: 15000,
      date: fixtureToday,
    ),
  ],
);

final _header = find.byKey(const ValueKey('home header'));

Finder _inHeader(Finder finder) =>
    find.descendant(of: _header, matching: finder);

void main() {
  testWidgets('shows the category to watch, what is left and the cards', (
    tester,
  ) async {
    await _pump(tester, demoMonth);

    expect(find.text('Oct 2026'), findsOneWidget);
    expect(_inHeader(find.textContaining('Eat Out')), findsOneWidget);
    expect(_inHeader(find.text(r'$18.40 over')), findsOneWidget);
    expect(_inHeader(find.textContaining('more')), findsNothing);
    expect(
      _inHeader(find.text(r'$192.54 left overall · 7 days to go')),
      findsOneWidget,
    );
    expect(find.text('All transactions'), findsOneWidget);
    expect(find.text('16 this month'), findsOneWidget);
    expect(find.text(r'−$1,802.72 out'), findsOneWidget);
    expect(find.text(r'$18.40 over'), findsNWidgets(2));
    expect(find.text(r'$7.13 left of $150.00'), findsOneWidget);
    expect(find.text('This week · −\$172.87 out'), findsOneWidget);
    expect(find.text('Noodle Bar'), findsOneWidget);
    expect(find.text(r'+$1,000.00'), findsOneWidget);
    expect(find.byTooltip('Add transaction'), findsOneWidget);
    // Budget and Analytics are tabs, so neither has a pill.
    expect(find.text('Budget'), findsNothing);
    expect(find.text('Analytics'), findsNothing);
  });

  testWidgets('settles once: the overage counts up', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    HomeSettle.played = false;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          financeRepositoryProvider.overrideWithValue(
            FixtureFinanceRepository(demoMonth),
          ),
          todayProvider.overrideWithValue(fixtureToday),
        ],
        child: MaterialApp(
          theme: AppTheme.night(),
          home: const FinanceHomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_inHeader(find.text(r'$18.40 over')), findsNothing);

    await tester.pump(Motion.settle);
    expect(_inHeader(find.text(r'$18.40 over')), findsOneWidget);
    expect(HomeSettle.played, isTrue);
  });

  testWidgets('Recent scrolls inside its own box, under a header per day', (
    tester,
  ) async {
    await _pump(tester, demoMonth);

    // fixtureToday is 24 Oct 2026.
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Thu, Oct 22', skipOffstage: false), findsOneWidget);

    final list = find.byType(ListView);
    expect(list, findsOneWidget);
    await tester.ensureVisible(list);
    await tester.pumpAndSettle();
    final box = tester.getRect(list);
    await tester.drag(list, Offset(0, -box.height));
    await tester.pumpAndSettle();
    expect(tester.getRect(list), box);
    final inner = tester.state<ScrollableState>(
      find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    expect(inner.position.pixels, greaterThan(0));
  });

  testWidgets('the day before today is called Yesterday', (tester) async {
    await _pump(tester, dueMonth);
    expect(find.text('Yesterday', skipOffstage: false), findsOneWidget);
  });

  testWidgets('holding the chart says what went out that day', (tester) async {
    await _pump(tester, demoMonth);
    final chart = find.bySemanticsLabel(RegExp('spent this month, against'));
    final label = find.textContaining('Oct 16 · \$');
    expect(label, findsNothing);

    final finger = await tester.startGesture(tester.getCenter(chart));
    await tester.pump(const Duration(milliseconds: 150));
    expect(label, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(label, findsOneWidget);

    await finger.up();
    await tester.pump();
    expect(label, findsNothing);
  });

  testWidgets('worst case fits at 320dp and 200% text', (tester) async {
    await _pump(tester, worstMonth, size: const Size(320, 640), textScale: 2);

    expect(tester.takeException(), isNull);
    // Amounts are never cut short.
    expect(find.textContaining(r'$111,861.10 over overall'), findsOneWidget);
    // Location leads with the category under it; without one the category
    // stands alone.
    expect(
      find.text(
        'Costco Wholesale Business Center, South San Francisco',
        skipOffstage: false,
      ),
      findsOneWidget,
    );
    expect(find.text('No category', skipOffstage: false), findsOneWidget);
    expect(find.text('From a deleted category'), findsNothing);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('several over: only the biggest category', (tester) async {
    await _pump(tester, worstMonth);

    expect(
      _inHeader(
        find.textContaining(
          'Groceries and household supplies for the whole apartment',
        ),
      ),
      findsOneWidget,
    );
    expect(_inHeader(find.textContaining('+')), findsNothing);
    final line = tester.widget<Text>(
      _inHeader(find.textContaining('over overall')),
    );
    final [total, days] = (line.textSpan! as TextSpan).children!;
    expect(total.style?.color, AppColors.seal);
    expect(days.style, isNull);
  });

  testWidgets('none over: the closest to its limit, by share', (tester) async {
    final eatOut = demoMonth.expenses.first;
    await _pump(
      tester,
      FinanceMonth(
        month: demoMonth.month,
        categories: demoMonth.categories,
        transactions: [
          Transaction(
            id: 'full',
            categoryId: eatOut.id,
            amountCents: eatOut.budgetCents,
            date: fixtureToday,
          ),
        ],
      ),
    );

    expect(_inHeader(find.textContaining(eatOut.name)), findsOneWidget);
    expect(_inHeader(find.text('100% used')), findsOneWidget);
  });

  for (final (day, days) in [
    (30, '1 day to go'),
    (31, 'Last day of the month'),
  ]) {
    testWidgets('the header line ends "$days"', (tester) async {
      await _pump(tester, demoMonth, today: DateTime(2026, 10, day));

      expect(
        _inHeader(find.text('\$192.54 left overall · $days')),
        findsOneWidget,
      );
    });
  }

  testWidgets('tapping the header opens every category', (tester) async {
    await _pump(tester, demoMonth);
    await tester.tap(_header);
    await tester.pumpAndSettle();

    expect(find.text('Expense categories'), findsOneWidget);
    expect(find.text(r'$7.13 left'), findsOneWidget);
    expect(
      find.byType(LinearProgressIndicator).hitTestable(),
      findsNWidgets(demoMonth.expenses.length),
    );
  });

  testWidgets('over tiles lead the row, with a red edge', (tester) async {
    final last = demoMonth.expenses.last;
    await _pump(
      tester,
      FinanceMonth(
        month: demoMonth.month,
        categories: demoMonth.categories,
        transactions: [
          Transaction(
            id: 'over',
            categoryId: last.id,
            amountCents: last.budgetCents + 100,
            date: fixtureToday,
          ),
        ],
      ),
    );

    Finder card(String name) => find.ancestor(
      of: find.text(name),
      matching: find.byWidgetPredicate(
        (w) => w is AnimatedContainer && w.foregroundDecoration != null,
      ),
    );
    BorderSide edge(String name) {
      final box = tester.widget<AnimatedContainer>(card(name).first);
      final border = box.foregroundDecoration! as BoxDecoration;
      return (border.border! as Border).top;
    }

    final first = demoMonth.expenses.first.name;
    expect(
      tester.getTopLeft(card(last.name).first).dx,
      lessThan(tester.getTopLeft(card(first).first).dx),
    );
    expect(edge(last.name).color, AppColors.seal);
    expect(edge(last.name).width, 1);
    expect(edge(first).color, Colors.transparent);
  });

  testWidgets('nothing logged yet', (tester) async {
    await _pump(tester, freshMonth);

    expect(find.text('Left to spend'), findsOneWidget);
    expect(_header, findsNothing);

    expect(find.text(r'$770.00'), findsOneWidget);
    expect(find.text('0 this month'), findsOneWidget);
    expect(find.text('Nothing logged this month yet.'), findsOneWidget);
  });

  testWidgets('no budget shows the empty state and no add button', (
    tester,
  ) async {
    await _pump(tester, emptyMonth);

    expect(find.text('No budget yet'), findsOneWidget);
    expect(find.byTooltip('Add transaction'), findsNothing);
  });

  testWidgets('group cards follow the expense cards and filter Recent', (
    tester,
  ) async {
    await _pump(tester, dueMonth);

    expect(find.text(r'$522.99 of $785.26 paid'), findsOneWidget);
    expect(find.text(r'$250.00 of $200.00 saved'), findsOneWidget);
    expect(find.text(r'$50.00 extra'), findsOneWidget);
    expect(find.text(r'$10.00 extra'), findsOneWidget);
    expect(find.text(r'$2,000.00 of $2,000.00 in'), findsOneWidget);

    await tester.ensureVisible(find.text('Bills'));
    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();

    expect(find.text(r'$522.99 paid this month · 1 still due'), findsOneWidget);
    final due = tester.getTopLeft(find.text('Car Insurance')).dy;
    expect(find.text('Not paid yet'), findsOneWidget);
    expect(find.text(r'$262.27 due'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Car Payment')).dy, greaterThan(due));
    expect(find.text('Noodle Bar'), findsNothing);
  });

  testWidgets('worst-case groups fit at 320dp and 200% text', (tester) async {
    await _pump(
      tester,
      worstGroupsMonth,
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);

    // Nothing planned: a bill paid anyway reads as over, a debt as extra.
    expect(find.text(r'$1,520.00 of $1,662.50 paid'), findsOneWidget);
    expect(find.text(r'$50.00 of $0.00 paid'), findsOneWidget);
    expect(find.text(r'$50.00 extra'), findsOneWidget);

    for (final group in ['Bills', 'Savings', 'Debt', 'Income']) {
      await tester.ensureVisible(find.text(group).first);
      await tester.tap(find.text(group).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: group);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: group);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('bills past the plan read as over, in seal red', (tester) async {
    await _pump(tester, billsOverMonth);

    final over = tester.widget<Text>(find.text(r'$5.00 over'));
    expect(over.style?.color, AppColors.seal);
  });

  testWidgets('a group filter on a month without it reads as All', (
    tester,
  ) async {
    await _pump(tester, worstMonth);
    expect(find.text('Bills'), findsNothing);
    expect(find.text('Income'), findsOneWidget);
  });

  testWidgets('pay under a removed category keeps its name and counts in', (
    tester,
  ) async {
    await _pump(tester, _removedPay);

    expect(find.text('Overtime'), findsOneWidget);
    expect(find.text('No category'), findsNothing);
    final card = find.text(r'$150.00 of $0.00 in');
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(find.text(r'$150.00 in this month'), findsOneWidget);
    expect(find.text('Overtime'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('this week counts the days that fell in last month', (
    tester,
  ) async {
    final repository = _WeekRepository();
    await _pump(tester, _january, today: _newYear, repo: repository);
    expect(find.text('This week · −\$35.00 out'), findsOneWidget);

    repository.others[DateTime(2026, 12)] = _december([(29, 400)]);
    ProviderScope.containerOf(tester.element(find.byType(FinanceHomeScreen)))
        .invalidate(financeMonthProvider(DateTime(2026, 12)));
    await tester.pumpAndSettle();
    expect(find.text('This week · −\$39.00 out'), findsOneWidget);
  });

  testWidgets('income stays income when last month has no budget', (
    tester,
  ) async {
    final repository = _WeekRepository();
    // A paycheck dated before the first budget, filed under January's Pay.
    repository.others[DateTime(2026, 12)] = FinanceMonth(
      month: DateTime(2026, 12),
      categories: const [],
      unplannedIncome: const [
        Category(
          id: 'pay-1',
          name: 'Pay',
          group: BudgetGroup.income,
          budgetCents: 0,
          icon: CategoryIcon.pay,
        ),
      ],
      transactions: [
        Transaction(
          id: 'early-pay',
          categoryId: 'pay-1',
          amountCents: 300000,
          date: DateTime(2026, 12, 31),
        ),
      ],
    );
    await _pump(tester, _january, today: _newYear, repo: repository);

    // Only January's own $5.00 went out.
    expect(find.text('This week · −\$5.00 out'), findsOneWidget);
  });

  testWidgets('no week total until last month has loaded', (tester) async {
    final december = Completer<FinanceMonth>();
    await _pump(
      tester,
      _january,
      today: _newYear,
      repo: _WeekRepository(lastMonth: () => december.future),
    );
    expect(find.text('This week'), findsOneWidget);
    expect(find.textContaining('This week ·'), findsNothing);

    december.complete(_december());
    await tester.pumpAndSettle();
    expect(find.text('This week · −\$35.00 out'), findsOneWidget);
  });

  testWidgets('no week total when last month fails to load', (tester) async {
    await _pump(
      tester,
      _january,
      today: _newYear,
      repo: _WeekRepository(
        lastMonth: () async => throw const FinanceFailure('Offline.'),
      ),
    );

    expect(find.text('This week'), findsOneWidget);
    expect(find.textContaining('This week ·'), findsNothing);
    expect(find.text('Recent'), findsOneWidget);
    expect(find.byTooltip('Add transaction'), findsOneWidget);
  });

  testWidgets('a week inside the month loads no other month', (tester) async {
    final repository = _WeekRepository();
    // Monday, Jan 4.
    await _pump(
      tester,
      _january,
      today: DateTime(2027, 1, 4),
      repo: repository,
    );

    expect(repository.loaded.toSet(), {DateTime(2027)});
  });

  testWidgets('a failed load says what happened and retries', (tester) async {
    final repository = await _pump(
      tester,
      demoMonth,
      failWith: "Couldn't reach Supabase. Check your connection and try again.",
    );

    expect(find.textContaining("Couldn't reach Supabase"), findsOneWidget);

    repository.failWith = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining(r'$192.54 left overall'), findsOneWidget);
  });
}
