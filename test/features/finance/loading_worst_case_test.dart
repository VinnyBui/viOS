import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/widgets/skeleton.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/add_transaction_screen.dart';
import 'package:vi_os/features/finance/presentation/budget_screen.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import '../../../dev/finance_fixtures.dart';

const _screens = {
  'Home': FinanceHomeScreen(),
  'Budget': BudgetScreen(),
  'New entry': AddTransactionScreen(),
};

const _sizes = {
  '320 portrait': Size(320, 640),
  'unfolded': Size(884, 1004),
  'landscape': Size(844, 390),
};

Future<(FixtureFinanceRepository, Completer<void>)> _pump(
  WidgetTester tester,
  Widget screen, {
  FinanceMonth? month,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final gate = Completer<void>();
  final repository = FixtureFinanceRepository(month ?? demoMonth)
    ..hold = gate.future;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeRepositoryProvider.overrideWithValue(repository),
        todayProvider.overrideWithValue(fixtureToday),
      ],
      child: MaterialApp(
        theme: AppTheme.night(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  return (repository, gate);
}

void main() {
  for (final MapEntry(key: name, value: screen) in _screens.entries) {
    for (final MapEntry(key: label, value: size) in _sizes.entries) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('$name skeleton, $label, ${scale}x text', (tester) async {
          final (_, gate) = await _pump(
            tester,
            screen,
            size: size,
            textScale: scale,
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(Skeleton), findsOneWidget);
          gate.complete();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('bars keep their text width on a wide screen', (tester) async {
    final (_, gate) = await _pump(
      tester,
      const FinanceHomeScreen(),
      size: const Size(884, 1004),
    );
    // Text bars only: the spend line's block spans the screen like the
    // chart does.
    final widest = find
        .descendant(
          of: find.byType(SkeletonText),
          matching: find.byType(SkeletonBox),
        )
        .evaluate()
        .map((e) => (e.renderObject! as RenderBox).size.width)
        .reduce(math.max);
    // The note line, the longest bar, stays its 300px.
    expect(widest, 300);
    gate.complete();
    await tester.pumpAndSettle();
  });

  for (final MapEntry(key: name, value: screen) in _screens.entries) {
    testWidgets('$name: retrying after an error shows the skeleton', (
      tester,
    ) async {
      final (repository, gate) = await _pump(tester, screen);
      repository.failWith = 'No connection. Check your internet and try again.';
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(Skeleton), findsNothing);

      final retry = Completer<void>();
      repository
        ..failWith = null
        ..hold = retry.future;
      await tester.tap(find.text('Try again'));
      // The first frame starts the cross-fade; the error is gone once it ends.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(Skeleton), findsOneWidget);
      expect(find.text('Try again'), findsNothing);

      retry.complete();
      await tester.pumpAndSettle();
      expect(find.byType(Skeleton), findsNothing);
    });
  }

  testWidgets('slow load with no budget lands on the empty state', (
    tester,
  ) async {
    final (_, gate) = await _pump(
      tester,
      const FinanceHomeScreen(),
      month: emptyMonth,
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('No budget yet'), findsOneWidget);
  });

  testWidgets('slow load with worst data at 320 and 2x', (tester) async {
    final (_, gate) = await _pump(
      tester,
      const FinanceHomeScreen(),
      month: worstMonth,
      size: const Size(320, 640),
      textScale: 2,
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('New entry: an amount typed while loading survives a failure', (
    tester,
  ) async {
    final (repository, gate) = await _pump(
      tester,
      const AddTransactionScreen(),
    );
    for (final k in ['9', '9', '9', '9', '9', '9', '9']) {
      await tester.tap(find.bySemanticsLabel(k));
      await tester.pump();
    }
    String? amount() =>
        tester.getSemantics(find.bySemanticsLabel('Amount')).value;
    // The cap refuses the last two keys.
    expect(amount(), r'$99,999.00');

    repository.failWith = 'No connection. Check your internet and try again.';
    gate.complete();
    await tester.pumpAndSettle();
    repository.failWith = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(amount(), r'$99,999.00');
  });

  for (final MapEntry(key: name, value: screen) in _screens.entries) {
    testWidgets('$name: after 5s it says still loading, and Try again works', (
      tester,
    ) async {
      final (repository, _) = await _pump(tester, screen);
      const still = 'Still loading. Check your connection.';
      await tester.pump(const Duration(seconds: 4));
      expect(find.text(still), findsNothing);

      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(still), findsOneWidget);

      // This time the load gets through.
      repository.hold = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(Skeleton), findsNothing);
      expect(find.text(still), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the message leaves when the slow load finally lands', (
    tester,
  ) async {
    final (_, gate) = await _pump(tester, const FinanceHomeScreen());
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Still loading. Check your connection.'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Left to spend'), findsOneWidget);
    expect(find.text('Still loading. Check your connection.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a load that never ends asks again after each retry', (
    tester,
  ) async {
    await _pump(tester, const FinanceHomeScreen());
    await tester.pump(const Duration(seconds: 6));
    // Let the snackbar finish rising before tapping it.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Try again'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Still loading. Check your connection.'), findsNothing);
    expect(find.byType(Skeleton), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Still loading. Check your connection.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
