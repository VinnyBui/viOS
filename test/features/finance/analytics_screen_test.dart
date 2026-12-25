import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/analytics.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/analytics_screen.dart';
import 'package:vi_os/features/finance/domain/money.dart';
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

Finder _row(String title) => find.widgetWithText(AmountRow, title);

Finder _text(String text) => find.text(text, skipOffstage: false);

void main() {
  setUpAll(() => Motion.ambient = false);

  testWidgets('shows the totals, the months, categories and places', (
    tester,
  ) async {
    final repository = _repository();
    final history = await repository.loadHistory(fixtureToday);
    await _open(tester, repository);

    expect(find.text('Spent, 1–24 October'), findsOneWidget);
    expect(find.text(comparisonLine(history.comparison!)), findsOneWidget);
    expect(_text('6 months'), findsOneWidget);
    expect(find.byType(SpendingChart), findsOneWidget);
    expect(_text('Top spending'), findsOneWidget);
    expect(_text('Other'), findsNothing);
    expect(_text('Top places'), findsOneWidget);
    expect(
      find.descendant(
        of: _row('Corner Bistro'),
        matching: find.text('7 visits'),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('no place', skipOffstage: false),
      findsOneWidget,
    );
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
    expect(
      find.textContaining('No repeat visits yet', skipOffstage: false),
      findsOneWidget,
    );
    expect(_row('Kiosk'), findsNothing);
  });

  testWidgets('a bar, a category and a place open their entries', (
    tester,
  ) async {
    await _open(tester, _repository());

    await _tap(tester, find.bySemanticsLabel(RegExp('^September, ')));
    expect(find.text('September'), findsOneWidget);
    expect(find.text('8 entries'), findsOneWidget);
    await _back(tester);

    await _tap(tester, _row('Eat Out'));
    expect(find.textContaining('· 1–24 October'), findsOneWidget);
    expect(find.textContaining(r'budget $300.00'), findsOneWidget);
    await _back(tester);

    await _tap(tester, _row('Corner Bistro'));
    expect(find.text('7 visits · last 6 months'), findsOneWidget);

    await _back(tester);
    expect(_text('Top places'), findsOneWidget);
    await _back(tester);
    expect(find.textContaining('left overall'), findsOneWidget);
  });

  testWidgets('an edit on Entry shows in the list and the totals', (
    tester,
  ) async {
    await _open(tester, _repository());
    final before = tester.widget<AmountRow>(_row('Corner Bistro')).cents;
    await _tap(tester, _row('Corner Bistro'));
    await _tap(tester, find.byType(AmountRow).first);
    await tester.enterText(find.byType(TextField), '100');
    await _back(tester);

    expect(find.text(r'$100.00'), findsOneWidget);
    // Behind it, the page's own total for the place has moved too.
    await _back(tester);
    final row = tester.widget<AmountRow>(_row('Corner Bistro'));
    expect(row.cents, isNot(before));
  });

  testWidgets('a delete from Entry leaves the list, and Undo returns it', (
    tester,
  ) async {
    await _open(tester, _repository());
    await _tap(tester, _row('Corner Bistro'));
    await _tap(tester, find.byType(AmountRow).first);
    await _tap(tester, find.byTooltip('Delete entry'));

    expect(find.text('6 visits · last 6 months'), findsOneWidget);
    await _tap(tester, find.text('Undo'));
    expect(find.text('7 visits · last 6 months'), findsOneWidget);
  });

  testWidgets('reopening the tab reads the entries again', (tester) async {
    final repository = _repository();
    final history = await repository.loadHistory(fixtureToday);
    final spent = history.spending.totalCents;
    await _open(tester, repository);
    expect(find.text(formatMoney(spent)), findsOneWidget);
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
    expect(find.text(formatMoney(spent + 12345)), findsOneWidget);
  });

  testWidgets('nothing logged says so', (tester) async {
    await _open(tester, FixtureFinanceRepository(freshMonth));
    expect(
      find.text('Nothing to chart yet. Log an entry and it shows up here.'),
      findsOneWidget,
    );
    expect(find.byType(SpendingChart), findsNothing);
  });

  testWidgets('under two months has no comparison', (tester) async {
    await _open(tester, FixtureFinanceRepository(demoMonth));
    expect(find.textContaining('than 1–'), findsNothing);
    expect(find.textContaining('All of'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('^October so far')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^September, ')), findsNothing);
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
    expect(find.text('Spent, 1–24 October'), findsOneWidget);
  });

  testWidgets('loading shows a skeleton', (tester) async {
    final hold = Completer<void>();
    final repository = _repository()..hold = hold.future;
    await _open(tester, repository, settle: false);
    expect(find.bySemanticsLabel('Loading your spending'), findsOneWidget);
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('Spent, 1–24 October'), findsOneWidget);
  });

  testWidgets('large amounts and long names fit at 320dp and 200% text', (
    tester,
  ) async {
    await _open(
      tester,
      FixtureFinanceRepository(worstMonth),
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    await _tap(
      tester,
      _row('Groceries and household supplies for the whole apartment'),
    );
    expect(tester.takeException(), isNull);
  });

  test('the comparison is worded by its direction', () {
    Comparison of(int cents, int last) => Comparison(
      from: DateTime(2026, 10),
      to: DateTime(2026, 10, 24),
      cents: cents,
      lastFrom: DateTime(2026, 9),
      lastTo: DateTime(2026, 9, 24),
      lastCents: last,
      lastFullCents: last,
    );
    expect(
      comparisonLine(of(300, 100)),
      r'$2.00 more than 1–24 September, $1.00.',
    );
    expect(
      comparisonLine(of(100, 300)),
      r'$2.00 less than 1–24 September, $3.00.',
    );
    expect(comparisonLine(of(100, 100)), r'The same as 1–24 September, $1.00.');
  });

  test('the axis takes round steps', () {
    expect(axisStep(259080), 100000);
    expect(axisStep(61125), 25000);
    expect(axisStep(25000000), 10000000);
    expect(axisStep(0), 10000);
    expect(axisLabel(300000), r'$3,000');
    expect(axisLabel(30000000), r'$300k');
  });
}
