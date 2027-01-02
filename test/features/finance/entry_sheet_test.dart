import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/core/router/sheet_page.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/entry_sheet.dart';
import 'package:vi_os/features/finance/presentation/every_month_row.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import '../../../dev/finance_fixtures.dart';

/// Holds the switch's requests, or the save, until the test lets them go.
class _Slow extends FixtureFinanceRepository {
  _Slow() : super(demoMonth);

  Completer<void>? toggle, save;
  int starts = 0, saves = 0;

  @override
  Future<String> startRepeating(String transactionId) async {
    starts++;
    await toggle?.future;
    return super.startRepeating(transactionId);
  }

  @override
  Future<void> updateTransaction(
    Transaction transaction, {
    Transaction? from,
  }) async {
    saves++;
    await save?.future;
    return super.updateTransaction(transaction, from: from);
  }
}

/// Home with the entry sheet one tap away, as in the app.
Future<FixtureFinanceRepository> _pump(
  WidgetTester tester, {
  FinanceMonth? month,
  Size size = const Size(390, 844),
  double textScale = 1,
  FixtureFinanceRepository? repo,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final repository = repo ?? FixtureFinanceRepository(month ?? demoMonth);
  final router = GoRouter(
    initialLocation: Routes.finance,
    routes: [
      GoRoute(
        path: Routes.finance,
        builder: (_, _) => const FinanceHomeScreen(),
        routes: [
          GoRoute(
            path: 'entry',
            pageBuilder: (_, state) => SheetPage<Transaction>(
              key: state.pageKey,
              theme: AppTheme.night(),
              child: EntrySheet(transaction: state.extra! as Transaction),
            ),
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

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> _tapOutside(WidgetTester tester) async {
  await tester.tapAt(const Offset(20, 40));
  await tester.pumpAndSettle();
}

Future<void> _swipeDown(WidgetTester tester) async {
  await tester.fling(
    find.byTooltip('Delete entry'),
    const Offset(0, 500),
    1500,
    warnIfMissed: false,
  );
  await tester.pumpAndSettle();
}

const _stoppedLine = 'Stopped repeating. Past entries stay.';

Finder _inSheet(Finder f) =>
    find.descendant(of: find.byType(EntrySheet), matching: f);

Finder get _amount => find.byKey(const ValueKey('amount'));

Finder get _everyMonth => find.text('Every month');

bool _isOn(WidgetTester tester) =>
    tester.widget<ToggleSwitch>(find.byType(ToggleSwitch)).on;

Future<void> _switch(WidgetTester tester) async {
  await tester.ensureVisible(_everyMonth);
  await tester.pumpAndSettle();
  await tester.tap(_everyMonth);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an entry under a removed category keeps its name and place', (
    tester,
  ) async {
    const overtime = Category(
      id: 'ot',
      name: 'Overtime',
      group: BudgetGroup.income,
      budgetCents: 0,
      icon: CategoryIcon.pay,
    );
    final repository = await _pump(
      tester,
      month: FinanceMonth(
        month: demoMonth.month,
        categories: demoMonth.categories,
        unplannedIncome: const [overtime],
        transactions: [
          Transaction(
            id: 'ot-pay',
            categoryId: overtime.id,
            amountCents: 15000,
            date: fixtureToday,
            location: 'Acme',
          ),
        ],
      ),
    );
    await _open(tester, find.text('Acme'));

    expect(_inSheet(find.text('Overtime')), findsOneWidget);
    expect(_inSheet(find.text('No category')), findsNothing);
    await tester.enterText(_amount, '175');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    final saved = repository.month.transactions.single;
    expect((saved.amountCents, saved.categoryId), (17500, 'ot'));
    await tester.pump(const Duration(seconds: 1));
  });

  group('every month', () {
    testWidgets('on links the entry and says when it falls due', (
      tester,
    ) async {
      final repository = await _pump(tester);
      await _openNoodles(tester);
      expect(_isOn(tester), isFalse);

      await _switch(tester);

      expect(_isOn(tester), isTrue);
      expect(find.text('Due the 24th each month'), findsOneWidget);
      expect(_pho(repository).repeatingId, repository.repeats.single.id);
    });

    testWidgets('off stops it, and Undo resumes it', (tester) async {
      final repository = await _pump(tester);
      await _openNoodles(tester);
      await _switch(tester);
      await _switch(tester);

      expect(_isOn(tester), isFalse);
      expect(repository.stopped, hasLength(1));
      expect(
        find.text('Stopped repeating. Past entries stay.'),
        findsOneWidget,
      );
      expect(_pho(repository).repeatingId, isNotNull);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(_isOn(tester), isTrue);
      expect(repository.stopped, isEmpty);
    });

    testWidgets('a failed turn on flips back and says so', (tester) async {
      final repository = await _pump(tester);
      await _openNoodles(tester);
      repository.saveFailsWith = "Couldn't turn on Every month. Try again.";

      await _switch(tester);

      expect(_isOn(tester), isFalse);
      expect(
        find.text("Couldn't turn on Every month. Try again."),
        findsOneWidget,
      );
      expect(repository.repeats, isEmpty);
    });

    testWidgets('a failed turn off flips back and says so', (tester) async {
      final repository = await _pump(tester);
      await _openNoodles(tester);
      await _switch(tester);
      repository.saveFailsWith = "Couldn't turn off Every month. Try again.";

      await _switch(tester);

      expect(_isOn(tester), isTrue);
      expect(
        find.text("Couldn't turn off Every month. Try again."),
        findsOneWidget,
      );
      expect(repository.stopped, isEmpty);
    });

    testWidgets('a double tap sends one request', (tester) async {
      final repository = _Slow();
      await _pump(tester, repo: repository);
      await _openNoodles(tester);
      repository.toggle = Completer<void>();

      await _switch(tester);
      expect(_isOn(tester), isTrue);
      await _switch(tester);
      expect(_isOn(tester), isTrue);

      repository.toggle!.complete();
      await tester.pumpAndSettle();
      expect(repository.starts, 1);
      expect(repository.stopped, isEmpty);
    });

    testWidgets('an amount save in flight keeps the link and the amount', (
      tester,
    ) async {
      final repository = _Slow();
      await _pump(tester, repo: repository);
      await _openNoodles(tester);
      repository.save = Completer<void>();

      await tester.enterText(_amount, '25');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await _switch(tester);
      // The switch waits its turn behind the save.
      expect(repository.starts, 0);
      repository.save!.complete();
      await tester.pumpAndSettle();

      expect(_isOn(tester), isTrue);
      expect(_pho(repository).amountCents, 2500);
      expect(_pho(repository).repeatingId, isNotNull);
      expect(repository.repeats.single.amountCents, 2500);

      // A later edit carries into the repeat and keeps the link.
      await tester.enterText(_amount, '30');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(_isOn(tester), isTrue);
      expect(repository.repeats.single.amountCents, 3000);
      // The amount field's cursor timer.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('leaving mid-request still finishes it', (tester) async {
      final repository = _Slow();
      await _pump(tester, repo: repository);
      await _openNoodles(tester);
      repository.toggle = Completer<void>();
      await _switch(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      repository.toggle!.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_pho(repository).repeatingId, isNotNull);
    });

    testWidgets('the trash waits for the switch, so Undo keeps the link', (
      tester,
    ) async {
      final repository = _Slow();
      await _pump(tester, repo: repository);
      await _openNoodles(tester);
      repository.toggle = Completer<void>();
      await _switch(tester);

      await tester.tap(find.byTooltip('Delete entry'));
      await tester.pumpAndSettle();
      expect(find.byType(EntrySheet), findsOneWidget);
      repository.toggle!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(EntrySheet), findsNothing);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(_pho(repository).repeatingId, repository.repeats.single.id);
    });

    testWidgets('nothing answers while the trash waits, Back included', (
      tester,
    ) async {
      final repository = _Slow();
      await _pump(tester, repo: repository);
      await _openNoodles(tester);
      repository.toggle = Completer<void>();
      await _switch(tester);
      await tester.tap(find.byTooltip('Delete entry'));
      await tester.pump();

      await _swipeDown(tester);
      await _tapOutside(tester);
      await _back(tester);
      await tester.pumpAndSettle();
      expect(find.byType(EntrySheet), findsOneWidget);

      repository.toggle!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(EntrySheet), findsNothing);
      expect(find.text('Undo'), findsOneWidget);
    });

    testWidgets('a switch that fails after leaving still says so', (
      tester,
    ) async {
      final repository = _Slow();
      await _pump(tester, repo: repository);
      await _openNoodles(tester);
      repository.toggle = Completer<void>();
      await _switch(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      repository.saveFailsWith = "Couldn't turn on Every month. Try again.";
      repository.toggle!.complete();
      await tester.pumpAndSettle();

      expect(
        find.text("Couldn't turn on Every month. Try again."),
        findsOneWidget,
      );
    });

    testWidgets('on fits at 320dp and 200% text', (tester) async {
      await _pump(tester, size: const Size(320, 640), textScale: 2);
      await _openNoodles(tester);
      await _switch(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Due the 24th each month'), findsOneWidget);
    });
  });

  testWidgets('tapping a row opens it with everything filled in', (
    tester,
  ) async {
    await _pump(tester);
    await _openNoodles(tester);

    expect(find.byType(EntrySheet), findsOneWidget);
    expect(_inSheet(find.text('18.40')), findsOneWidget);
    expect(_inSheet(find.text('Eat Out')), findsOneWidget);
    expect(_inSheet(find.text('Today, Sat 24')), findsOneWidget);
    // The location is the title and a row; the note is a row.
    expect(_inSheet(find.text('Noodle Bar')), findsNWidgets(3));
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

    expect(_inSheet(find.text('18.40')), findsOneWidget);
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

    expect(_inSheet(find.text('18.40')), findsOneWidget);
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

    expect(_inSheet(find.text('Shopping')), findsOneWidget);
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
    expect(_inSheet(find.text('Noodle Bar')), findsOneWidget);
  });

  testWidgets('the trash deletes, back on Home, with Undo', (tester) async {
    final repository = await _pump(tester);
    await _openNoodles(tester);

    await tester.tap(find.byTooltip('Delete entry'));
    await tester.pumpAndSettle();

    expect(find.byType(EntrySheet), findsNothing);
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

    expect(find.byType(EntrySheet), findsOneWidget);
    expect(repository.month.transactions.any((t) => t.id == 't16'), isTrue);

    await tester.binding.handlePopRoute();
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

    expect(find.byType(EntrySheet), findsOneWidget);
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

    expect(find.byType(EntrySheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text('234,567.89'), findsOneWidget);
  });

  testWidgets('opens as a sheet over Home', (tester) async {
    await _pump(tester);
    await _openNoodles(tester);

    expect(find.byType(FinanceHomeScreen), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(tester.getTopLeft(find.byType(EntrySheet)).dy, greaterThan(100));
    expect(find.bySemanticsLabel('Entry'), findsOneWidget);
  });

  for (final (way, close) in [
    ('a swipe down', _swipeDown),
    ('a tap outside', _tapOutside),
    ('system back', _back),
  ]) {
    testWidgets('$way saves the amount being typed, once', (tester) async {
      final repository = _Slow();
      await _pump(tester, repo: repository);
      await _openNoodles(tester);

      await tester.enterText(_amount, '25');
      await close(tester);

      expect(find.byType(EntrySheet), findsNothing);
      expect(repository.saves, 1);
      expect(_pho(repository).amountCents, 2500);
      // The amount field's cursor timer.
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('a save that fails after $way says so on Home', (tester) async {
      final repository = _Slow()..save = Completer<void>();
      await _pump(tester, repo: repository);
      await _openNoodles(tester);
      await tester.enterText(_amount, '25');
      await close(tester);
      expect(find.byType(EntrySheet), findsNothing);

      repository.saveFailsWith = "Couldn't save the change. Try again.";
      repository.save!.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text("Couldn't save the change. Try again."), findsOneWidget);
    });
  }

  testWidgets('the note sheet opens over it and returns to it', (tester) async {
    final repository = await _pump(tester);
    await _openNoodles(tester);

    await tester.tap(find.bySemanticsLabel(RegExp('^Note, ')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Team lunch');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.byType(EntrySheet), findsOneWidget);
    expect(find.text('Team lunch'), findsOneWidget);
    expect(_pho(repository).note, 'Team lunch');
  });

  testWidgets('Undo of Stopped repeating goes after five seconds', (
    tester,
  ) async {
    await _pump(tester);
    await _openNoodles(tester);
    await _switch(tester);
    await _switch(tester);
    expect(
      find.descendant(
        of: find.byType(EntrySheet),
        matching: find.text(_stoppedLine),
      ),
      findsOneWidget,
    );

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(_stoppedLine), findsNothing);
  });

  testWidgets('Undo of Stopped repeating follows the sheet when it closes', (
    tester,
  ) async {
    final repository = await _pump(tester);
    await _openNoodles(tester);
    await _switch(tester);
    await _switch(tester);

    await _swipeDown(tester);
    expect(find.byType(EntrySheet), findsNothing);
    expect(find.text(_stoppedLine), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repository.stopped, isEmpty);
  });

  testWidgets('a stop that lands after closing offers Undo on Home', (
    tester,
  ) async {
    final repository = _Slow();
    await _pump(tester, repo: repository);
    await _openNoodles(tester);
    await _switch(tester);
    // Behind a save, so the stop is still on its way when the sheet closes.
    repository.save = Completer<void>();
    await tester.enterText(_amount, '25');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await _switch(tester);
    await _back(tester);

    repository.save!.complete();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(repository.stopped, isEmpty);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a long place and a large amount fit at 320dp and 200% text', (
    tester,
  ) async {
    const place = 'The Old Lighthouse Kitchen and Oyster Bar on Harbor Street';
    await _pump(
      tester,
      month: FinanceMonth(
        month: demoMonth.month,
        categories: demoMonth.categories,
        transactions: [
          Transaction(
            id: 'big',
            categoryId: 'eat',
            amountCents: 1234567,
            date: fixtureToday,
            location: place,
          ),
        ],
      ),
      size: const Size(320, 640),
      textScale: 2,
    );
    await tester.ensureVisible(find.text(place));
    await tester.pumpAndSettle();
    await _open(tester, find.text(place));

    expect(find.byType(EntrySheet), findsOneWidget);
    expect(find.text('12,345.67'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('reduced motion fades the sheet in without sliding it', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _pump(tester);
    await tester.ensureVisible(find.text('Noodle Bar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Noodle Bar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2));
    final early = tester.getTopLeft(find.byType(EntrySheet));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.byType(EntrySheet)), early);
    await tester.pump(const Duration(seconds: 1));
  });
}
