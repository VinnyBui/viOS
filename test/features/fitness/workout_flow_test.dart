import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';
import '../../fake_fitness.dart';

Future<FakeFitnessRepository> _pump(
  WidgetTester tester, {
  FitnessLog? log,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final repo = FakeFitnessRepository(log ?? sampleLog());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true),
        ),
        financeRepositoryProvider.overrideWithValue(
          FixtureFinanceRepository(demoMonth),
        ),
        todayProvider.overrideWithValue(fixtureToday),
        fitnessRepositoryProvider.overrideWithValue(repo),
        fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
        fitnessClockProvider.overrideWithValue(
          () => DateTime(2026, 11, 16, 18, 34),
        ),
      ],
      child: const ViosApp(),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.last);
  await tester.pumpAndSettle();
  await tester.tap(finder.last);
  await tester.pumpAndSettle();
}

Future<void> _openFitness(WidgetTester tester) async {
  await _tap(tester, find.bySemanticsLabel('Finance, switch module'));
  await _tap(tester, find.text('Fitness'));
}

void main() {
  testWidgets('switch to Fitness, log a Push day and save it', (tester) async {
    final repo = await _pump(tester);
    await _openFitness(tester);

    expect(find.text('Start a workout'), findsOneWidget);
    expect(find.text('4 days ago'), findsOneWidget); // Push, Nov 12
    expect(find.text('Not done yet'), findsNWidgets(4));

    await _tap(tester, find.text('Push'));
    // Opens on the first exercise of the last Push day.
    expect(find.text('Incline press'), findsOneWidget);
    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.text('No sets yet'), findsOneWidget);
    expect(find.text('Log set 1'), findsOneWidget);

    await _tap(tester, find.text('Log set 1'));
    await _tap(tester, find.byTooltip('Weight up 2.5'));
    await _tap(tester, find.text('Log set 2'));
    expect(find.text('72.5 × 11'), findsOneWidget);
    expect(find.text('75 × 11'), findsOneWidget);

    // Fix the first set: tap it, take a rep off, save.
    await _tap(tester, find.bySemanticsLabel(RegExp('^Set 1,')));
    expect(find.text('Save set 1'), findsOneWidget);
    await _tap(tester, find.byTooltip('One rep fewer'));
    await _tap(tester, find.text('Save set 1'));
    expect(find.text('72.5 × 10'), findsOneWidget);

    await _tap(tester, find.byTooltip('Next exercise'));
    expect(find.text('Bench press'), findsOneWidget);
    expect(find.text('Nov 12'), findsOneWidget);
    expect(find.text('Nov 9'), findsOneWidget);

    await _tap(tester, find.text('Finish'));
    expect(find.text('2 sets'), findsOneWidget);
    expect(find.text('72.5 / 10 11').evaluate().isEmpty, isTrue);
    expect(find.text('72.5×10  75×11'), findsOneWidget);

    await _tap(tester, find.text('Save workout'));
    expect(find.text('Start a workout'), findsOneWidget);
    expect(find.text('Today'), findsWidgets);
    expect(repo.saves, 1);
    expect(repo.workouts, hasLength(4));
  });

  testWidgets('leaving keeps the workout; Fitness offers to resume it', (
    tester,
  ) async {
    await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.text('Push'));
    await _tap(tester, find.text('Log set 1'));
    await _tap(tester, find.byTooltip('Leave workout'));

    expect(find.text('Resume Push'), findsOneWidget);
    expect(find.textContaining('1 set so far'), findsOneWidget);

    // Starting another day asks first.
    await _tap(tester, find.text('Pull'));
    expect(find.text('Push is still open'), findsOneWidget);
    await _tap(tester, find.text('Back to Push'));
    expect(find.text('72.5 × 11'), findsOneWidget);
  });

  testWidgets('add, type a weight, then remove from the list', (tester) async {
    await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.text('Legs'));
    expect(find.text('No exercises yet'), findsOneWidget);

    await _tap(tester, find.text('Add exercise'));
    await tester.enterText(find.byType(TextField), 'Leg press');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Add “Leg press”'));
    expect(find.text('Leg press'), findsOneWidget);
    expect(find.text('First time. Nothing to compare yet.'), findsOneWidget);

    await _tap(tester, find.bySemanticsLabel(RegExp('Type a weight')));
    for (final k in ['2', '2', '5']) {
      await _tap(tester, find.text(k));
    }
    await _tap(tester, find.text('Done'));
    expect(find.text('225'), findsOneWidget);

    await _tap(tester, find.bySemanticsLabel(RegExp('Show the workout')));
    expect(find.text('Legs so far'), findsOneWidget);
    await _tap(tester, find.byTooltip('More for Leg press'));
    await _tap(tester, find.text('Remove from this workout'));
    expect(find.text('Leg press'), findsNothing);
  });

  testWidgets('fits at 320dp with 200% text', (tester) async {
    await _pump(tester, size: const Size(320, 640), textScale: 2);
    await _openFitness(tester);
    await _tap(tester, find.text('Push'));
    // Big text: the controls scroll with the exercise instead of pinning.
    await tester.scrollUntilVisible(
      find.text('Log set 1'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await _tap(tester, find.text('Log set 1'));
    expect(find.text('72.5 × 11'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Finish'),
      -200,
      scrollable: find.byType(Scrollable).last,
    );
    await _tap(tester, find.text('Finish'));
    expect(tester.takeException(), isNull);
  });
}
