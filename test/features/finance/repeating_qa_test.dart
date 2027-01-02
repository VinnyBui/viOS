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
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';
import 'package:vi_os/features/finance/presentation/titled_message.dart';

import '../../../dev/finance_fixtures.dart';

class _Slow extends FixtureFinanceRepository {
  _Slow(super.month);
  Completer<void>? toggle;
  @override
  Future<String> startRepeating(String id) async {
    await toggle?.future;
    return super.startRepeating(id);
  }
}

Future<void> _pump(
  WidgetTester tester,
  FixtureFinanceRepository repo, {
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: Routes.finance,
    routes: [
      GoRoute(
        path: Routes.finance,
        builder: (_, _) => const FinanceHomeScreen(),
        routes: [
          GoRoute(
            path: 'entry',
            pageBuilder: (_, s) => SheetPage<Transaction>(
              key: s.pageKey,
              theme: AppTheme.night(),
              child: EntrySheet(transaction: s.extra! as Transaction),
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
        financeRepositoryProvider.overrideWithValue(repo),
        todayProvider.overrideWithValue(fixtureToday),
      ],
      child: MaterialApp.router(
        theme: AppTheme.night(),
        routerConfig: router,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openEntry(WidgetTester tester, Transaction t) async {
  final context = tester.element(find.byType(FinanceHomeScreen));
  unawaited(GoRouter.of(context).push(Routes.entry, extra: t));
  await tester.pumpAndSettle();
}

// QA repros, kept as regression tests.
void main() {
  testWidgets('trash during a slow switch, then the date picker', (
    tester,
  ) async {
    final repo = _Slow(demoMonth)..toggle = Completer<void>();
    await _pump(tester, repo);
    await _openEntry(tester, demoMonth.transactions.last);
    await tester.ensureVisible(find.text('Every month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Every month'));
    await tester.pump();
    await tester.ensureVisible(find.byTooltip('Delete entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete entry'));
    await tester.pump();
    // Nothing answers while the trash waits.
    await tester.tap(find.text('Date'), warnIfMissed: false);
    await tester.pumpAndSettle();
    repo.toggle!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sheet message with a long title at 320dp, 200% text', (
    tester,
  ) async {
    final title = ('Apartment rent and parking ' * 3).substring(0, 60);
    final repo = FixtureFinanceRepository(
      FinanceMonth(
        month: demoMonth.month,
        // Only the repeats' category, so no Budget bill is due beside them.
        categories: [
          for (final c in demoMonth.categories)
            if (c.id == 'car' || c.group == BudgetGroup.expenses) c,
        ],
        transactions: const [],
        repeating: [
          for (final id in ['a', 'b'])
            RepeatingEntry(
              id: id,
              categoryId: 'car',
              amountCents: 9999999,
              note: title,
              dayOfMonth: 1,
              startsMonth: DateTime(2026, 8),
            ),
        ],
      ),
    );
    await _pump(tester, repo, size: const Size(320, 640), scale: 2);
    await tester.ensureVisible(find.text('2 due'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 due'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Log').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The title is what's cut: the amount and Undo are whole.
    expect(find.textContaining(r'Logged $99,999.99 · Apart'), findsOneWidget);
    expect(find.textContaining('…'), findsOneWidget);
    expect(find.text('Undo').hitTestable(), findsOneWidget);
  });

  testWidgets('a long title is cut inside a failure, not the words after it', (
    tester,
  ) async {
    final title = ('Apartment rent and parking ' * 3).substring(0, 60);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Center(
            child: SizedBox(
              width: 272,
              child: TitledMessage(
                "Couldn't log $title. Try again.",
                title: title,
              ),
            ),
          ),
        ),
      ),
    );
    final shown = tester.widget<Text>(find.byType(Text)).data!;
    expect(shown, startsWith("Couldn't log Apart"));
    expect(shown, endsWith('…. Try again.'));
  });
}
