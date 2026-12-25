import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/widgets/skeleton.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/presentation/add_transaction_screen.dart';
import 'package:vi_os/features/finance/presentation/budget_screen.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';

import '../../../dev/finance_fixtures.dart';

/// Pumps [screen] with every load held open; complete the returned
/// completer to let the data in.
Future<Completer<void>> _pumpLoading(
  WidgetTester tester,
  Widget screen, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final gate = Completer<void>();
  final repository = FixtureFinanceRepository(demoMonth)..hold = gate.future;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        financeRepositoryProvider.overrideWithValue(repository),
        todayProvider.overrideWithValue(fixtureToday),
      ],
      child: MaterialApp(
        theme: AppTheme.night(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  // The skeleton repeats forever, so step time instead of settling.
  await tester.pump(const Duration(milliseconds: 900));
  return gate;
}

Future<void> _release(WidgetTester tester, Completer<void> gate) async {
  gate.complete();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Home shows a skeleton, not a spinner, then the month', (
    tester,
  ) async {
    final gate = await _pumpLoading(tester, const FinanceHomeScreen());

    expect(find.byType(Skeleton), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('Loading this month'), findsOneWidget);
    // The top bar doesn't wait on data.
    expect(find.text('Oct 2026'), findsOneWidget);
    expect(find.byTooltip('Add transaction'), findsNothing);

    await _release(tester, gate);
    expect(find.byType(Skeleton), findsNothing);
    expect(find.textContaining('left overall'), findsOneWidget);
    expect(find.byTooltip('Add transaction'), findsOneWidget);
  });

  testWidgets('Budget shows a skeleton, then the overview', (tester) async {
    final gate = await _pumpLoading(tester, const BudgetScreen());

    expect(find.byType(Skeleton), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('Loading the budget'), findsOneWidget);
    expect(find.text('Save budget'), findsNothing);

    await _release(tester, gate);
    expect(find.byType(Skeleton), findsNothing);
    expect(find.text('Left to assign'), findsOneWidget);
  });

  testWidgets('New entry takes keys while the categories load', (tester) async {
    final gate = await _pumpLoading(tester, const AddTransactionScreen());

    expect(find.byType(Skeleton), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('Loading your categories'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('4'));
    await tester.pump();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Amount')).value,
      r'$4.00',
    );
    // Nothing to save to until a category is there.
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await _release(tester, gate);
    expect(find.byType(Skeleton), findsNothing);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Amount')).value,
      r'$4.00',
    );
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
  });

  for (final (name, screen) in [
    ('Home', const FinanceHomeScreen()),
    ('Budget', const BudgetScreen()),
    ('New entry', const AddTransactionScreen()),
  ]) {
    testWidgets('$name skeleton fits at 320dp and 200% text', (tester) async {
      final gate = await _pumpLoading(
        tester,
        screen,
        size: const Size(320, 640),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      await _release(tester, gate);
    });
  }

  testWidgets('reduced motion fades the blocks instead of sweeping', (
    tester,
  ) async {
    final gate = await _pumpLoading(
      tester,
      const FinanceHomeScreen(),
      reduceMotion: true,
    );
    final skeleton = find.byType(Skeleton);
    expect(
      find.descendant(of: skeleton, matching: find.byType(ShaderMask)),
      findsNothing,
    );
    expect(
      find.descendant(of: skeleton, matching: find.byType(FadeTransition)),
      findsWidgets,
    );
    await _release(tester, gate);
  });
}
