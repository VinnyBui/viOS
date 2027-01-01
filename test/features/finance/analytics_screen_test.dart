import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/analytics.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/presentation/analytics_screen.dart';
import 'package:vi_os/features/finance/domain/money.dart';
import 'package:vi_os/core/widgets/lit_tabs.dart';
import 'package:vi_os/features/finance/presentation/analytics_widgets.dart';
import 'package:vi_os/features/finance/presentation/spending_chart.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';

FixtureFinanceRepository _repository() =>
    FixtureFinanceRepository(analyticsMonth, others: analyticsPast);

Future<void> _open(
  WidgetTester tester,
  FixtureFinanceRepository repository, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      // A failed load stays failed rather than retrying behind the test.
      retry: (_, _) => null,
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true),
        ),
        financeRepositoryProvider.overrideWithValue(repository),
        todayProvider.overrideWithValue(fixtureToday),
      ],
      child: const ViosApp(),
    ),
  );
  await tester.pump(const Duration(seconds: 2));
  await tester.tap(find.byTooltip('Analytics'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  // ignore: invalid_use_of_protected_member
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Fails the reads a test asks it to; history only when it reaches back.
class _Failing extends FixtureFinanceRepository {
  _Failing() : super(analyticsMonth, others: analyticsPast) {
    firstMonth = DateTime(2025, 1);
  }

  bool history = false, budgets = false;

  @override
  Future<SpendingHistory> loadHistory(DateTime today, {DateTime? from}) =>
      history && from!.isBefore(historyStart(today))
      ? Future.error(const FinanceFailure('No older months.'))
      : super.loadHistory(today, from: from);

  @override
  Future<FinanceMonth> loadMonth(DateTime month) => budgets
      ? Future.error(const FinanceFailure('No budgets.'))
      : super.loadMonth(month);
}

Future<void> _pick(WidgetTester tester, String month) async {
  await _tap(tester, find.bySemanticsLabel(RegExp(r'\. Choose a month$')));
  await tester.scrollUntilVisible(
    find.text(month),
    64,
    scrollable: find.byType(Scrollable).last,
  );
  await _tap(tester, find.text(month));
}

Finder _row(String title) => find.widgetWithText(SpendRow, title);

Finder _column(String label) => find.bySemanticsLabel(RegExp('^$label'));

Finder _tab(String label) =>
    find.descendant(of: find.byType(LitTabs), matching: find.text(label));

String _total(SpendingHistory history, DateTime month) =>
    formatDollars(history.total(Span.month(month)));

final _october = DateTime(2026, 10), _september = DateTime(2026, 9);

void main() {
  setUpAll(() => Motion.ambient = false);

  testWidgets('one month: total, comparison, line and four categories', (
    tester,
  ) async {
    final repository = _repository();
    final history = await repository.loadHistory(fixtureToday);
    await _open(tester, repository);

    expect(find.text(_total(history, _october)), findsOneWidget);
    expect(
      find.text(comparisonLine(history.comparison(_october))),
      findsOneWidget,
    );
    expect(find.byType(RunningChart), findsOneWidget);
    // The chart spans the page rather than collapsing to no width.
    expect(tester.getSize(find.byType(RunningChart)).width, 390 - 48);
    expect(find.byType(SpendRow, skipOffstage: false), findsNWidgets(4));
    await _tap(tester, find.text('See all'));
    expect(
      find.byType(SpendRow, skipOffstage: false),
      findsNWidgets(history.categorySpend(Span.month(_october)).length),
    );
    await _tap(tester, find.text('Show less'));
    expect(find.byType(SpendRow, skipOffstage: false), findsNWidgets(4));
  });

  testWidgets('bars and places are kept across periods', (tester) async {
    await _open(tester, _repository());
    await _tap(tester, find.bySemanticsLabel('Bar chart'));
    expect(find.byType(WeekChart), findsOneWidget);
    await _tap(tester, _tab('Places'));
    expect(
      find.descendant(
        of: _row('Corner Bistro'),
        matching: find.textContaining('visits'),
      ),
      findsOneWidget,
    );

    await _tap(tester, find.text('3 months'));
    expect(find.byType(MonthChart), findsOneWidget);
    expect(find.text('Aug to Oct'), findsOneWidget);
    expect(find.textContaining('a month on average'), findsOneWidget);
    expect(_row('Corner Bistro'), findsOneWidget);

    await _tap(tester, find.text('6 months'));
    await _tap(tester, find.bySemanticsLabel('Line chart'));
    expect(find.byType(TrendChart), findsOneWidget);
    expect(find.text('May to Oct'), findsOneWidget);
  });

  testWidgets('tapping a month opens it in full', (tester) async {
    final repository = _repository();
    final history = await repository.loadHistory(fixtureToday);
    await _open(tester, repository);
    await _tap(tester, find.text('3 months'));
    await _tap(tester, _column('September, '));

    expect(find.byType(RunningChart), findsOneWidget);
    // The first segment and the heading.
    expect(find.text('September'), findsNWidgets(2));
    expect(find.text('This month'), findsNothing);
    expect(find.text(_total(history, _september)), findsOneWidget);
    expect(
      find.text(comparisonLine(history.comparison(_september))),
      findsOneWidget,
    );

    await _tap(tester, find.text('3 months'));
    await _tap(tester, find.text('This month').first);
    expect(find.text('October'), findsOneWidget);
  });

  testWidgets('an older month waits for the longer history', (tester) async {
    final repository = _repository()..firstMonth = DateTime(2026, 5);
    await _open(tester, repository);
    await _tap(tester, find.text('October'));
    final hold = Completer<void>();
    repository.hold = hold.future;
    await tester.scrollUntilVisible(
      find.text('May 2026'),
      64,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('May 2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('May 2026'));
    // The pick holds, the sheet closes, then the page reads again.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.bySemanticsLabel('Loading your spending'), findsOneWidget);
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('May'), findsNWidgets(2));
    // Nothing was logged before May.
    expect(find.textContaining('than April'), findsNothing);
  });

  testWidgets('a week, a category and a place open their entries', (
    tester,
  ) async {
    await _open(tester, _repository());
    await _tap(tester, find.bySemanticsLabel('Bar chart'));
    await _tap(tester, _column('15–21 October, '));
    expect(find.text('15–21 October'), findsOneWidget);
    expect(find.textContaining('· October'), findsOneWidget);
    await _back(tester);

    await _tap(tester, _row('Eat Out'));
    expect(find.textContaining('· October'), findsOneWidget);
    expect(find.textContaining(r'budget $300.00'), findsOneWidget);
    await _back(tester);

    await _tap(tester, find.text('6 months'));
    await _tap(tester, _tab('Places'));
    await _tap(tester, _row('Corner Bistro'));
    expect(find.textContaining('visits · May to Oct'), findsOneWidget);
  });

  testWidgets('an edit on Entry shows in the list and the totals', (
    tester,
  ) async {
    await _open(tester, _repository());
    await _tap(tester, _row('Eat Out'));
    await _tap(tester, find.byType(AmountRow).first);
    await tester.enterText(find.byType(TextField), '1000');
    await _back(tester);
    expect(find.text(r'$1,000.00'), findsOneWidget);
    await _back(tester);
    expect(tester.widget<SpendRow>(_row('Eat Out')).over, isNotNull);
  });

  testWidgets('a delete from Entry leaves the list, and Undo returns it', (
    tester,
  ) async {
    await _open(tester, _repository());
    await _tap(tester, _tab('Places'));
    await _tap(tester, _row('Corner Bistro'));
    final before = tester.widgetList(find.byType(AmountRow)).length;
    await _tap(tester, find.byType(AmountRow).first);
    await _tap(tester, find.byTooltip('Delete entry'));
    expect(find.byType(AmountRow), findsNWidgets(before - 1));
    await _tap(tester, find.text('Undo'));
    expect(find.byType(AmountRow), findsNWidgets(before));
  });

  testWidgets('places visited once say so instead of listing', (tester) async {
    await _open(
      tester,
      FixtureFinanceRepository(
        FinanceMonth(
          month: demoMonth.month,
          categories: demoMonth.categories,
          transactions: [
            Transaction(
              id: 'once',
              categoryId: demoMonth.categories
                  .firstWhere((c) => c.group == BudgetGroup.expenses)
                  .id,
              amountCents: 1200,
              date: fixtureToday,
              location: 'Kiosk',
            ),
          ],
        ),
      ),
    );
    await _tap(tester, _tab('Places'));
    expect(find.textContaining('No repeat visits yet'), findsOneWidget);
    expect(find.text('See all'), findsNothing);
  });

  testWidgets('reopening the tab reads the entries again', (tester) async {
    final repository = _repository();
    final history = await repository.loadHistory(fixtureToday);
    final spent = history.total(Span.month(_october));
    await _open(tester, repository);
    await tester.tap(find.byTooltip('Home'));
    await tester.pumpAndSettle();
    await repository.addTransaction(
      id: 'new',
      categoryId: 'eat',
      amountCents: 12345,
      date: fixtureToday,
    );
    await tester.tap(find.byTooltip('Analytics'));
    await tester.pumpAndSettle();
    expect(find.text(formatDollars(spent + 12345)), findsOneWidget);
  });

  testWidgets('nothing logged says so', (tester) async {
    await _open(tester, FixtureFinanceRepository(freshMonth));
    expect(
      find.text('Nothing to chart yet. Log an entry and it shows up here.'),
      findsOneWidget,
    );
    expect(find.byType(RunningChart), findsNothing);
    expect(find.text('3 months'), findsNothing);
  });

  testWidgets('under two months has no comparison or average', (tester) async {
    await _open(tester, FixtureFinanceRepository(demoMonth));
    expect(find.textContaining('last month'), findsNothing);
    await _tap(tester, find.text('6 months'));
    expect(find.textContaining('average'), findsNothing);
    expect(_column('October so far'), findsOneWidget);
    expect(_column('September, '), findsNothing);
  });

  testWidgets('a failed load says why and Try again reads it again', (
    tester,
  ) async {
    final repository = _repository()..failWith = 'No connection.';
    await _open(tester, repository);
    expect(find.text('No connection.'), findsOneWidget);

    repository.failWith = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(RunningChart), findsOneWidget);
  });

  testWidgets('loading shows a skeleton', (tester) async {
    final hold = Completer<void>();
    final repository = _repository()..hold = hold.future;
    await _open(tester, repository, settle: false);
    expect(find.bySemanticsLabel('Loading your spending'), findsOneWidget);
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.byType(RunningChart), findsOneWidget);
  });

  testWidgets('large amounts and long names fit at 320dp and 200% text', (
    tester,
  ) async {
    await _open(
      tester,
      FixtureFinanceRepository(worstMonth, others: analyticsPast),
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    for (final step in [
      find.bySemanticsLabel('Bar chart'),
      find.text('3 months'),
      find.bySemanticsLabel('Line chart'),
      find.text('6 months'),
      find.bySemanticsLabel('Bar chart'),
      _tab('Places'),
      _tab('Categories'),
    ]) {
      await _tap(tester, step);
      expect(tester.takeException(), isNull);
    }
    await _tap(
      tester,
      _row('Groceries and household supplies for the whole apartment'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the first segment leads back from a month that failed', (
    tester,
  ) async {
    final repository = _Failing();
    await _open(tester, repository);
    repository.history = true;
    await _pick(tester, 'January 2026');
    expect(find.text('No older months.'), findsOneWidget);

    await _tap(tester, find.text('January'));
    expect(find.text('No older months.'), findsNothing);
    expect(find.text('This month'), findsOneWidget);
    expect(find.byType(RunningChart), findsOneWidget);
  });

  testWidgets('budgets that fail to load say so and can be retried', (
    tester,
  ) async {
    final repository = _Failing()..budgets = true;
    await _open(tester, repository);
    expect(find.text('No budgets.'), findsOneWidget);
    expect(find.byType(RunningChart), findsNothing);
    expect(find.text('Ask'), findsNothing);

    // Several months have no budget bars to miss.
    await _tap(tester, find.text('3 months'));
    expect(find.byType(TrendChart), findsOneWidget);
    await _tap(tester, find.text('This month'));

    repository.budgets = false;
    await _tap(tester, find.text('Try again'));
    expect(find.text('No budgets.'), findsNothing);
    expect(
      find.byType(LinearProgressIndicator, skipOffstage: false),
      findsWidgets,
    );
  });

  testWidgets("a past month's failed budgets can be retried or left", (
    tester,
  ) async {
    final repository = _Failing();
    await _open(tester, repository);
    repository.budgets = true;
    await _pick(tester, 'September 2026');
    expect(find.text('No budgets.'), findsOneWidget);

    await _tap(tester, find.text('September'));
    expect(find.text('No budgets.'), findsNothing);

    await _pick(tester, 'August 2026');
    repository.budgets = false;
    await _tap(tester, find.text('Try again'));
    expect(find.byType(RunningChart), findsOneWidget);
    expect(find.text('No budgets.'), findsNothing);
  });

  testWidgets('a month with nothing spent has no chart, and names its year', (
    tester,
  ) async {
    await _open(
      tester,
      FixtureFinanceRepository(demoMonth, firstMonth: DateTime(2025, 1))
        ..others[DateTime(2025, 9)] = FinanceMonth(
          month: DateTime(2025, 9),
          categories: demoMonth.categories,
          transactions: const [],
        ),
    );
    await _pick(tester, 'September 2025');
    // The segment and the period row.
    expect(find.text('September 2025'), findsNWidgets(2));
    expect(find.text('Nothing spent in September 2025.'), findsOneWidget);
    expect(find.byType(RunningChart), findsNothing);
  });

  testWidgets('a long month name shrinks alone', (tester) async {
    await _open(
      tester,
      FixtureFinanceRepository(
        analyticsMonth,
        others: analyticsPast,
        firstMonth: DateTime(2026, 5),
      ),
      size: const Size(320, 640),
      textScale: 2,
    );
    double size(String label) =>
        tester.widget<Text>(find.text(label).first).textScaler!.scale(14);
    final before = size('6 months');
    await _pick(tester, 'September 2026');
    expect(size('6 months'), before);
    expect(size('September'), lessThan(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last week ends where the shown month does', (tester) async {
    await _open(tester, _repository()..firstMonth = DateTime(2026, 5));
    await _pick(tester, 'September 2026');
    await _tap(tester, find.bySemanticsLabel('Bar chart'));
    expect(_column('29–30 September, '), findsOneWidget);
  });

  testWidgets('nothing spent yet draws on the baseline', (tester) async {
    await _open(
      tester,
      FixtureFinanceRepository(
        FinanceMonth(
          month: demoMonth.month,
          categories: demoMonth.categories,
          transactions: const [],
        ),
        others: analyticsPast,
      ),
    );
    expect(
      find.descendant(
        of: find.byType(RunningChart),
        matching: find.byType(CustomPaint),
      ),
      // 80 below the top margin, which is one line of label text.
      paints..circle(y: 11 * 1.35 + 80),
    );
  });

  testWidgets('a lone month with nothing spent keeps its value above', (
    tester,
  ) async {
    await _open(
      tester,
      FixtureFinanceRepository(
        FinanceMonth(
          month: demoMonth.month,
          categories: demoMonth.categories,
          transactions: [
            Transaction(
              id: 'pay',
              categoryId: demoMonth.categories
                  .firstWhere((c) => c.group == BudgetGroup.income)
                  .id,
              amountCents: 100000,
              date: fixtureToday,
            ),
          ],
        ),
      ),
    );
    await _tap(tester, find.text('3 months'));
    const line = 11 * 1.35;
    const base = line + 57 + line + 10;
    expect(
      find
          .descendant(
            of: find.byType(TrendChart),
            matching: find.byType(CustomPaint),
          )
          .last,
      paints
        ..translate(y: base - line - 7)
        ..translate(y: base + 5),
    );
  });

  Future<void> weeks(
    WidgetTester tester,
    DateTime month, {
    List<int>? previous,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.night(),
      home: Scaffold(
        body: WeekChart(
          month: month,
          current: const [100, 200, 300, 400, 0],
          previous: previous,
          soFarDay: null,
          onTap: List.filled(weekDays.length, null),
        ),
      ),
    ),
  );

  final chart = find.descendant(
    of: find.byType(WeekChart),
    matching: find.byType(CustomPaint),
  );

  testWidgets('a short February claims nothing for days it lacks', (
    tester,
  ) async {
    await weeks(
      tester,
      DateTime(2026, 2),
      previous: const [100, 200, 300, 400, 500],
    );
    expect(find.bySemanticsLabel(r'29–31 January, $5'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('29.*February')), findsNothing);
    // Four amounts and five day ranges.
    expect(chart, paintsExactlyCountTimes(#drawParagraph, 9));

    await weeks(tester, DateTime(2026, 2));
    expect(find.bySemanticsLabel(RegExp('^29')), findsNothing);
    expect(chart, paintsExactlyCountTimes(#drawParagraph, 8));
  });

  testWidgets("a leap February's last week is the 29th alone", (tester) async {
    await weeks(tester, DateTime(2028, 2));
    expect(find.bySemanticsLabel(r'29 February, $0'), findsOneWidget);
    expect(chart, paintsExactlyCountTimes(#drawParagraph, 10));
  });

  test('the comparison is worded by its direction', () {
    Comparison of(int? difference, {bool sameDays = true}) => Comparison(
      before: _september,
      beforeCents: 12300,
      differenceCents: difference,
      sameDays: sameDays,
    );
    expect(comparisonLine(of(200)), r'$2 more than this time last month');
    expect(
      comparisonLine(of(-200, sameDays: false)),
      r'$2 less than September',
    );
    expect(comparisonLine(of(10)), 'The same as this time last month');
    expect(comparisonLine(of(null)), r'$123 in September');
    expect(comparisonLine(null), '');
  });

  test('the average names the only finished month', () {
    MonthAverage of(int months) =>
        MonthAverage(cents: 12300, months: months, latest: _september);
    expect(averageLine(of(1)), r'$123 in September');
    expect(averageLine(of(3)), r'$123 a month on average');
    expect(averageLine(null), '');
  });

  test('chart amounts shorten past a thousand', () {
    expect(compactDollars(84000), r'$840');
    expect(compactDollars(260400), r'$2.6k');
    expect(compactDollars(120000000), r'$1.2M');
    expect(formatDollars(250), r'$3');
  });
}
