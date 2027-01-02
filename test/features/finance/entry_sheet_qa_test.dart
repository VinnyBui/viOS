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
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/presentation/entry_sheet.dart';
import 'package:vi_os/features/finance/presentation/every_month_row.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import '../../../dev/finance_fixtures.dart';

/// Holds the switch's requests, or the save, until the test lets them go.
class _Slow extends FixtureFinanceRepository {
  _Slow() : super(demoMonth);

  Completer<void>? save;

  /// How many of the next saves fail.
  int fails = 0;

  /// The next save lands, but its reply doesn't.
  bool lose = false;

  Completer<void>? toggle;

  /// Holds a load's answer, read before the wait.
  Completer<void>? answer;

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    final gate = answer;
    final loaded = await super.loadMonth(month);
    await gate?.future;
    return loaded;
  }

  @override
  Future<String> startRepeating(String transactionId) async {
    await toggle?.future;
    return super.startRepeating(transactionId);
  }

  /// A change made from somewhere else.
  Future<void> elsewhere(int cents) => super.updateTransaction(
    month.transactions
        .firstWhere((t) => t.id == 't16')
        .copyWith(amountCents: cents),
  );

  @override
  Future<void> updateTransaction(
    Transaction transaction, {
    Transaction? from,
  }) async {
    await save?.future;
    if (fails > 0) {
      fails--;
      throw const FinanceFailure("Couldn't save the change. Try again.");
    }
    if (lose) {
      lose = false;
      await super.updateTransaction(transaction, from: from);
      throw const FinanceFailure('No connection.', offline: true);
    }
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
  // Under the app's own repository, whose loads settle what's saved.
  bool queued = false,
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
        (queued ? serverFinanceRepositoryProvider : financeRepositoryProvider)
            .overrideWithValue(repository),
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

int _noodles(FixtureFinanceRepository r) =>
    r.month.transactions.firstWhere((t) => t.id == 't16').amountCents;

Future<void> _open(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Noodle Bar'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Noodle Bar'));
  await tester.pumpAndSettle();
}

final _amount = find.byKey(const ValueKey('amount'));

void main() {
  testWidgets('an entry reopened mid-save does not write the old amount back', (
    tester,
  ) async {
    final repo = _Slow()..save = Completer<void>();
    await _pump(tester, repo: repo);
    await _open(tester);
    await tester.enterText(_amount, '99');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _open(tester);
    repo.save!.complete();
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel(RegExp('^Note,')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Soup');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(_noodles(repo), 9900);
  });

  testWidgets('Undo after trash keeps the amount that was being typed', (
    tester,
  ) async {
    final repo = _Slow();
    await _pump(tester, repo: repo);
    await _open(tester);
    await tester.enterText(_amount, '99');
    await tester.tap(find.byTooltip('Delete entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(_noodles(repo), 9900);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('keyboard and Undo bar fit at 320x640 and 200% text', (
    tester,
  ) async {
    await _pump(tester, size: const Size(320, 640), textScale: 2);
    await _open(tester);
    for (var i = 0; i < 2; i++) {
      await tester.ensureVisible(find.text('Every month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Every month'));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(_amount);
    await tester.pumpAndSettle();
    await tester.tap(_amount);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 6));
  });

  const message = r'Enter an amount like 18.40, up to $99,999.99.';

  for (final (typed, says) in [('.', 1), ('100000', 1), ('', 0)]) {
    testWidgets('closing on "$typed" leaves the amount, says $says', (
      tester,
    ) async {
      final repo = await _pump(tester);
      await _open(tester);
      await tester.enterText(_amount, typed);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(_noodles(repo), 1840);
      expect(find.text(message), findsNWidgets(says));
      await tester.pump(const Duration(seconds: 8));
    });
  }

  testWidgets('a failed save is not resent by the reopened sheet', (
    tester,
  ) async {
    final repo = _Slow()..save = Completer<void>();
    await _pump(tester, repo: repo);
    await _open(tester);
    await tester.enterText(_amount, '99');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _open(tester);
    expect(find.text('99'), findsOneWidget);

    // An edit made while the first is still on its way.
    await tester.tap(find.bySemanticsLabel(RegExp('^Note,')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Soup');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    repo.fails = 1;
    repo.save!.complete();
    await tester.pumpAndSettle();

    expect(_noodles(repo), 1840);
    expect(
      repo.month.transactions.firstWhere((t) => t.id == 't16').note,
      'Soup',
    );
    expect(
      find.descendant(
        of: find.byType(EntrySheet),
        matching: find.text('18.40'),
      ),
      findsOneWidget,
    );
    expect(find.text("Couldn't save the change. Try again."), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('trash during a save that fails says so and restores the old', (
    tester,
  ) async {
    final repo = _Slow()..save = Completer<void>();
    await _pump(tester, repo: repo);
    await _open(tester);
    await tester.enterText(_amount, '99');
    await tester.tap(find.byTooltip('Delete entry'));
    await tester.pumpAndSettle();
    // The delete waits behind the save.
    expect(repo.month.transactions.any((t) => t.id == 't16'), isTrue);

    repo.fails = 1;
    repo.save!.complete();
    await tester.pumpAndSettle();
    expect(
      find.text(r'Deleted $18.40 · Noodle Bar. Last change not saved'),
      findsOneWidget,
    );
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(_noodles(repo), 1840);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('the pill and the rows can be tapped by a screen reader', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);
    await _open(tester);
    for (final label in ['Category,', 'Date,', 'Location,', 'Note,']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^$label'))),
        isSemantics(hasTapAction: true),
        reason: label,
      );
    }
    semantics.dispose();
  });

  testWidgets('the note sheet scrolls at 320x568 and 200% text', (
    tester,
  ) async {
    await _pump(tester, size: const Size(320, 568), textScale: 2);
    await _open(tester);
    final note = find.bySemanticsLabel(RegExp('^Note,'));
    await tester.ensureVisible(note);
    await tester.pumpAndSettle();
    await tester.tap(note);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 1));
  });

  Future<void> reload(WidgetTester tester) async {
    ProviderScope.containerOf(
      tester.element(find.byType(FinanceHomeScreen, skipOffstage: false)),
    ).invalidate(financeMonthProvider);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  Future<void> amount(WidgetTester tester, String typed) async {
    await tester.enterText(_amount, typed);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<void> note(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel(RegExp('^Note,')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Soup');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Finder shown(String text) =>
      find.descendant(of: find.byType(EntrySheet), matching: find.text(text));

  testWidgets('a value changed back on the server is what reopens', (
    tester,
  ) async {
    final repo = _Slow();
    await _pump(tester, repo: repo, queued: true);
    await _open(tester);
    await amount(tester, '25');
    await back(tester);
    await repo.elsewhere(1840);
    await reload(tester);

    await _open(tester);
    expect(shown('18.40'), findsOneWidget);
    await note(tester);
    expect(_noodles(repo), 1840);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a change back whose reply is lost is not undone', (
    tester,
  ) async {
    final repo = _Slow();
    await _pump(tester, repo: repo, queued: true);
    await _open(tester);
    await amount(tester, '25');
    repo.lose = true;
    await amount(tester, '18.40');
    await back(tester);

    await _open(tester);
    expect(shown('18.40'), findsOneWidget);
    await note(tester);
    expect(_noodles(repo), 1840);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a later edit leaves the amount of a lost reply alone', (
    tester,
  ) async {
    final repo = _Slow();
    await _pump(tester, repo: repo);
    await _open(tester);
    await amount(tester, '25');
    repo.lose = true;
    await amount(tester, '18.40');
    await note(tester);

    expect(_noodles(repo), 1840);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('Undo after delete puts back what the server had', (
    tester,
  ) async {
    final repo = _Slow();
    await _pump(tester, repo: repo, queued: true);
    await _open(tester);
    await amount(tester, '25');
    await back(tester);
    await repo.elsewhere(1840);
    await reload(tester);

    await _open(tester);
    await tester.tap(find.byTooltip('Delete entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(_noodles(repo), 1840);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('a load asked for before a save does not undo it', (
    tester,
  ) async {
    final repo = _Slow();
    await _pump(tester, repo: repo, queued: true);
    await _open(tester);
    final late = repo.answer = Completer<void>();
    await reload(tester);
    repo.answer = null;
    await amount(tester, '25');
    late.complete();
    await tester.pumpAndSettle();

    expect(shown('25'), findsOneWidget);
    await back(tester);
    await _open(tester);
    await note(tester);
    expect(_noodles(repo), 2500);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a reopened sheet switches on when Every month lands', (
    tester,
  ) async {
    final repo = _Slow();
    // Another repeat, so the sheet reads its own link from the start.
    await repo.startRepeating(
      repo.month.transactions.firstWhere((t) => t.id != 't16').id,
    );
    repo.toggle = Completer<void>();
    await _pump(tester, repo: repo);
    await _open(tester);
    await tester.ensureVisible(find.text('Every month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Every month'));
    await tester.pumpAndSettle();
    await back(tester);
    await _open(tester);

    repo.toggle!.complete();
    await tester.pumpAndSettle();

    expect(tester.widget<ToggleSwitch>(find.byType(ToggleSwitch)).on, isTrue);
    await tester.pump(const Duration(seconds: 1));
  });
}
