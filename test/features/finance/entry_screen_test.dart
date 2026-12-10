import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/entry_screen.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import '../../../dev/finance_fixtures.dart';

/// Home with the entry screen one tap away, as in the app.
Future<FixtureFinanceRepository> _pump(
  WidgetTester tester, {
  FinanceMonth? month,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final repository = FixtureFinanceRepository(month ?? demoMonth);
  final router = GoRouter(
    initialLocation: Routes.finance,
    routes: [
      GoRoute(
        path: Routes.finance,
        builder: (_, _) => const FinanceHomeScreen(),
        routes: [
          GoRoute(
            path: 'entry',
            builder: (_, state) =>
                EntryScreen(transaction: state.extra! as Transaction),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeRepositoryProvider.overrideWithValue(repository),
        todayProvider.overrideWithValue(fixtureToday),
      ],
      child: MaterialApp.router(
        theme: AppTheme.night(),
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

Transaction _pho(FixtureFinanceRepository r) =>
    r.month.transactions.firstWhere((t) => t.id == 't16');

Future<void> _open(WidgetTester tester, Finder row) async {
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _openNoodles(WidgetTester tester) =>
    _open(tester, find.text('Noodle Bar'));

Finder get _amount => find.byKey(const ValueKey('amount'));

void main() {
  testWidgets('tapping a row opens it with everything filled in', (
    tester,
  ) async {
    await _pump(tester);
    await _openNoodles(tester);

    expect(find.byType(EntryScreen), findsOneWidget);
    expect(find.text('18.40'), findsOneWidget);
    expect(find.text('Eat Out'), findsOneWidget);
    expect(find.text('Today, Sat 24'), findsOneWidget);
    // The location is the title and a row; the note is a row.
    expect(find.text('Noodle Bar'), findsNWidgets(3));
    expect(find.byTooltip('Delete entry'), findsOneWidget);
    expect(find.byTooltip('Edit amount'), findsOneWidget);
  });

  testWidgets('the pencil hides while the amount is edited, which saves', (
    tester,
  ) async {
    final repository = await _pump(tester);
    await _openNoodles(tester);

    await tester.tap(find.byTooltip('Edit amount'));
    await tester.pump();
    expect(find.byTooltip('Edit amount'), findsNothing);

    await tester.enterText(_amount, '21.5');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    // Lets the cursor's tap window close.
    await tester.pump(const Duration(seconds: 1));

    expect(find.byTooltip('Edit amount'), findsOneWidget);
    expect(_pho(repository).amountCents, 2150);
  });

  testWidgets('an empty amount goes back and says what to do', (tester) async {
    final repository = await _pump(tester);
    await _openNoodles(tester);

    await tester.tap(_amount);
    await tester.enterText(_amount, '');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    // Lets the cursor's tap window close.
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('18.40'), findsOneWidget);
    expect(
      find.text(r'Enter an amount like 18.40, up to $99,999.99.'),
      findsOneWidget,
    );
    expect(_pho(repository).amountCents, 1840);
  });

  testWidgets('a save that fails puts the old value back and says so', (
    tester,
  ) async {
    final repository = await _pump(tester);
    await _openNoodles(tester);
    repository.saveFailsWith =
        'No connection. Check your internet and try again.';

    await tester.tap(_amount);
    await tester.enterText(_amount, '99');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    // Lets the cursor's tap window close.
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('18.40'), findsOneWidget);
    expect(
      find.text('No connection. Check your internet and try again.'),
      findsOneWidget,
    );
  });

  testWidgets('picking another category saves it', (tester) async {
    final repository = await _pump(tester);
    await _openNoodles(tester);

    await tester.tap(find.bySemanticsLabel('Category, Eat Out. Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shopping').last);
    await tester.pumpAndSettle();

    expect(find.text('Shopping'), findsOneWidget);
    expect(_pho(repository).categoryId, isNot('eat'));
  });

  testWidgets('clearing the location drops the title line', (tester) async {
    final repository = await _pump(tester);
    await _openNoodles(tester);

    await tester.tap(find.bySemanticsLabel('Location, Noodle Bar. Change'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(_pho(repository).location, isNull);
    expect(find.text('Add a location'), findsOneWidget);
    // Left: the note row only.
    expect(find.text('Noodle Bar'), findsOneWidget);
  });

  testWidgets('the trash deletes, back on Home, with Undo', (tester) async {
    final repository = await _pump(tester);
    await _openNoodles(tester);

    await tester.tap(find.byTooltip('Delete entry'));
    await tester.pumpAndSettle();

    expect(find.byType(EntryScreen), findsNothing);
    expect(find.text(r'Deleted $18.40 · Noodle Bar'), findsOneWidget);
    expect(repository.month.transactions.any((t) => t.id == 't16'), isFalse);
    expect(find.text('Noodle Bar'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(_pho(repository).amountCents, 1840);
    expect(find.text('Noodle Bar'), findsOneWidget);
  });

  testWidgets('swiping a row left deletes it, with Undo', (tester) async {
    final repository = await _pump(tester);

    await tester.ensureVisible(find.text('Noodle Bar'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Noodle Bar'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(find.text('Noodle Bar'), findsNothing);
    expect(find.text(r'Deleted $18.40 · Noodle Bar'), findsOneWidget);
    expect(repository.month.transactions.any((t) => t.id == 't16'), isFalse);
  });

  testWidgets('swiping a row right opens it and the row stays', (tester) async {
    final repository = await _pump(tester);

    await tester.ensureVisible(find.text('Noodle Bar'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Noodle Bar'), const Offset(500, 0));
    await tester.pumpAndSettle();

    expect(find.byType(EntryScreen), findsOneWidget);
    expect(repository.month.transactions.any((t) => t.id == 't16'), isTrue);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Noodle Bar'), findsOneWidget);
  });

  testWidgets('a delete that fails brings the row back and says so', (
    tester,
  ) async {
    final repository = await _pump(tester);
    repository.saveFailsWith = "Couldn't delete it. Try again.";

    await tester.ensureVisible(find.text('Noodle Bar'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Noodle Bar'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    expect(find.text('Noodle Bar'), findsOneWidget);
    expect(find.text("Couldn't delete it. Try again."), findsOneWidget);
  });

  testWidgets('an entry from a deleted category can still be fixed', (
    tester,
  ) async {
    await _pump(tester, month: worstMonth);
    final row = find.text('No category', skipOffstage: false);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await _open(tester, row);

    expect(find.byType(EntryScreen), findsOneWidget);
    expect(find.bySemanticsLabel('Category, No category. Change'), findsOne);
    expect(find.text('Add a location'), findsOneWidget);
    expect(find.text('From a deleted category'), findsOneWidget);
  });

  testWidgets('the largest amount shrinks rather than being cut', (
    tester,
  ) async {
    await _pump(tester, month: worstMonth);
    final row = find.text(r'+$9,876,543.21');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await _open(tester, row);

    expect(find.text('9,876,543.21'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('worst case fits at 320dp and 200% text', (tester) async {
    await _pump(
      tester,
      month: worstMonth,
      size: const Size(320, 640),
      textScale: 2,
    );
    final costco = find.text(
      'Costco Wholesale Business Center, South San Francisco',
    );
    await tester.ensureVisible(costco);
    await tester.pumpAndSettle();
    await _open(tester, costco);

    expect(find.byType(EntryScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text('234,567.89'), findsOneWidget);
  });
}
