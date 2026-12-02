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
        fitnessUserIdProvider.overrideWithValue('test-user'),
        // Monday 16 Nov.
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
  testWidgets('Activities groups past workouts by day, with no exercises', (
    tester,
  ) async {
    await _pump(tester);
    await _openFitness(tester);

    expect(find.text('Nothing yet'), findsOneWidget); // this week
    expect(find.text('Shoulders'), findsOneWidget);
    expect(find.text('Chest day'), findsNWidgets(2));
    expect(find.text('THU 12 NOV'), findsOneWidget);
    expect(find.text('6:00 pm · 1h 0m · 6 sets'), findsOneWidget);
    expect(find.text('Bench press'), findsNothing);
  });

  testWidgets('Record a fresh workout by name, log it and save it', (
    tester,
  ) async {
    final repo = await _pump(tester);
    await _openFitness(tester);

    await _tap(tester, find.byTooltip('Record'));
    expect(find.text('What are you training?'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Back day');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Start “Back day”'));

    expect(find.text('Back day'), findsOneWidget);
    expect(find.text('No exercises yet'), findsOneWidget);
    await _tap(tester, find.text('Add exercise'));
    await tester.enterText(find.byType(TextField), 'Lat pulldown');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Add “Lat pulldown”'));
    await _tap(tester, find.bySemanticsLabel(RegExp('Type a weight')));
    for (final k in ['1', '4', '0']) {
      await _tap(tester, find.text(k));
    }
    await _tap(tester, find.text('Done'));
    await _tap(tester, find.text('Log set 1'));
    expect(find.text('140 × 10', findRichText: true), findsOneWidget);

    await _tap(tester, find.text('Finish'));
    expect(find.text('1 set'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Set 1,')), findsOneWidget);
    await _tap(tester, find.text('Save workout'));

    expect(find.text('Back day'), findsOneWidget);
    expect(find.text('1 day · 0m'), findsOneWidget);
    expect(repo.saves, 1);
    expect(repo.workouts.any((w) => w.name == 'Back day'), isTrue);
  });

  testWidgets('repeat from Record: exercises ready, last time greyed', (
    tester,
  ) async {
    await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.byTooltip('Record'));

    // Part of a name starts a new one; the match waits under "Or repeat".
    await tester.enterText(find.byType(TextField), 'ches');
    await tester.pumpAndSettle();
    expect(find.text('Start “ches”'), findsOneWidget);
    expect(find.text('OR REPEAT'), findsOneWidget);
    expect(find.text('Repeat Chest day'), findsNothing);

    // The exact name: Repeat first, starting empty under it.
    await tester.enterText(find.byType(TextField), 'chest day');
    await tester.pumpAndSettle();
    expect(find.text('Repeat Chest day'), findsOneWidget);
    expect(find.text('Start “chest day” empty'), findsOneWidget);
    await _tap(tester, find.text('Repeat Chest day'));

    expect(find.text('Incline press'), findsOneWidget);
    expect(find.text('1 of 2'), findsOneWidget);
    // Last time's sets wait greyed under Today until they're matched.
    expect(find.text('No sets yet'), findsNothing);
    expect(
      find.bySemanticsLabel('Set 3 last time: 72.5 pounds, 11 reps'),
      findsOneWidget,
    );

    await _tap(tester, find.bySemanticsLabel(RegExp('Show the workout')));
    expect(find.text('Chest day so far'), findsOneWidget);
    expect(find.text('Last time 72.5 × 12, 12, 11'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);

    // Logging a set takes the place of last time's.
    await _tap(tester, find.byTooltip('Back to the exercise'));
    await _tap(tester, find.text('Log set 1'));
    expect(
      find.bySemanticsLabel('Set 1 last time: 72.5 pounds, 12 reps'),
      findsNothing,
    );
    expect(
      find.bySemanticsLabel('Set 2 last time: 72.5 pounds, 12 reps'),
      findsOneWidget,
    );
  });

  testWidgets('a past workout shows every set and repeats', (tester) async {
    await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.text('Shoulders'));

    expect(find.text('Cable side delts'), findsOneWidget);
    expect(find.bySemanticsLabel('Set 1, 25 pounds, 15 reps'), findsNothing);
    await _tap(tester, find.text('Cable side delts'));
    expect(find.bySemanticsLabel('Set 1, 25 pounds, 15 reps'), findsOneWidget);
    await _tap(tester, find.text('Cable side delts'));
    expect(find.bySemanticsLabel('Set 1, 25 pounds, 15 reps'), findsNothing);
    await _tap(tester, find.text('Repeat this workout'));
    expect(find.text('Shoulders'), findsOneWidget);
    expect(find.text('Cable side delts'), findsOneWidget);
    expect(find.text('Log set 1'), findsOneWidget);
  });

  testWidgets('⋮ renames a past workout, then deletes it', (tester) async {
    final repo = await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.text('Shoulders'));

    await _tap(tester, find.byTooltip('More for Shoulders'));
    await _tap(tester, find.text('Rename'));
    await tester.enterText(find.byType(TextField), 'Delts');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Save'));
    expect(find.text('Delts'), findsOneWidget);
    expect(repo.workouts.any((w) => w.name == 'Delts'), isTrue);

    await _tap(tester, find.byTooltip('More for Delts'));
    await _tap(tester, find.text('Delete workout'));
    expect(find.text('Delete Delts?'), findsOneWidget);
    await _tap(tester, find.text('Delete workout'));
    expect(find.text('Deleted Delts'), findsOneWidget);
    expect(find.text('Delts'), findsNothing);
    expect(repo.workouts.any((w) => w.id == 'w3'), isFalse);
  });

  testWidgets('a delete that fails keeps the workout and says why', (
    tester,
  ) async {
    final repo = await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.text('Shoulders'));
    repo.failWith = 'No connection. Check your internet and try again.';
    await _tap(tester, find.byTooltip('More for Shoulders'));
    await _tap(tester, find.text('Delete workout'));
    await _tap(tester, find.text('Delete workout'));
    expect(
      find.text('No connection. Check your internet and try again.'),
      findsOneWidget,
    );
    expect(find.text('Cable side delts'), findsOneWidget);
  });

  testWidgets('last time is one line; tapping it shows the last three', (
    tester,
  ) async {
    await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.byTooltip('Record'));
    await _tap(tester, find.text('Chest day'));
    await _tap(tester, find.byTooltip('Next exercise'));

    final line = find.bySemanticsLabel(RegExp('^Last time, '));
    expect(line, findsOneWidget);
    expect(find.text('185 × 11, 11, 10'), findsNothing);
    await _tap(tester, line);
    expect(find.text('185 × 11, 11, 10'), findsOneWidget);
  });

  testWidgets('the last exercise turns › into Add exercise', (tester) async {
    await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.byTooltip('Record'));
    await _tap(tester, find.text('Chest day'));

    expect(find.byTooltip('Next exercise'), findsOneWidget);
    expect(find.byTooltip('Add exercise'), findsNothing);
    await _tap(tester, find.byTooltip('Next exercise'));
    expect(find.text('2 of 2'), findsOneWidget);
    expect(find.byTooltip('Next exercise'), findsNothing);
    await _tap(tester, find.byTooltip('Add exercise'));
    expect(find.text('Cable side delts'), findsOneWidget); // the picker
  });

  testWidgets('a set deletes by a swipe or tap then bin, and undoes', (
    tester,
  ) async {
    await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.byTooltip('Record'));
    await _tap(tester, find.text('Shoulders'));
    await _tap(tester, find.text('Log set 1'));
    await _tap(tester, find.text('Log set 2'));

    expect(find.byTooltip('Delete set 2'), findsNothing);
    await _tap(tester, find.bySemanticsLabel(RegExp('^Set 2,')));
    await _tap(tester, find.byTooltip('Delete set 2'));
    expect(find.text('Deleted set 2'), findsOneWidget);
    expect(find.text('Log set 2'), findsOneWidget);
    await _tap(tester, find.text('Undo'));
    expect(find.text('Log set 3'), findsOneWidget);

    await tester.drag(
      find.bySemanticsLabel(RegExp('^Set 1,')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Deleted set 1'), findsOneWidget);
    expect(find.text('Log set 2'), findsOneWidget);
  });

  testWidgets('swipe deletes an exercise: asks when it has sets, undoes', (
    tester,
  ) async {
    final repo = await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.byTooltip('Record'));
    await tester.enterText(find.byType(TextField), 'Back day');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Start “Back day”'));
    await _tap(tester, find.text('Add exercise'));

    // Undo brings it back.
    await tester.drag(find.text('Bench press'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Delete Bench press?'), findsOneWidget);
    expect(
      find.text('It’s in 2 past workouts. Its 6 sets there go too.'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Delete exercise'));
    expect(find.text('Deleted Bench press'), findsOneWidget);
    await _tap(tester, find.text('Undo'));
    expect(find.text('Bench press'), findsOneWidget);

    // Cancel keeps it.
    await tester.drag(find.text('Cable side delts'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Cancel'));
    expect(find.text('Cable side delts'), findsOneWidget);

    // Deleted for real once the sheet closes; its only workout goes too.
    await tester.drag(find.text('Cable side delts'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Delete exercise'));
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(repo.exercises.any((e) => e.id == 'delts'), isFalse);
    expect(repo.workouts.any((w) => w.id == 'w3'), isFalse);
    expect(repo.exercises.any((e) => e.id == 'bench'), isTrue);
  });

  testWidgets('leaving keeps the workout; Record resumes it; discard asks', (
    tester,
  ) async {
    await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.byTooltip('Record'));
    await _tap(tester, find.text('Shoulders'));
    await _tap(tester, find.text('Log set 1'));
    await _tap(tester, find.byTooltip('Leave workout'));

    expect(find.text('Resume Shoulders'), findsOneWidget);
    expect(find.text('Recording · 1 set so far'), findsOneWidget);
    await _tap(tester, find.byTooltip('Resume workout'));
    expect(
      find.bySemanticsLabel(RegExp('^Set 1, 25 pounds, 15 reps.')),
      findsOneWidget,
    );

    await _tap(tester, find.byTooltip('Leave workout'));
    await _tap(tester, find.byTooltip('Discard Shoulders'));
    expect(find.text('1 set will be lost.'), findsOneWidget);
    await _tap(tester, find.text('Discard workout'));
    expect(find.text('Resume Shoulders'), findsNothing);
  });

  testWidgets('Progress counts the month and the last 12 weeks', (
    tester,
  ) async {
    await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.byTooltip('Progress'));

    expect(find.text('November'), findsOneWidget);
    expect(find.bySemanticsLabel('Days trained, 3'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Trained on the 9 (Chest day), 12 (Chest day), 14 (Shoulders)',
      ),
      findsOneWidget,
    );
    expect(find.text('This week: 0 days'), findsOneWidget);
    // The key lists each workout in the 12 weeks, once, in slot order.
    expect(find.text('Chest day'), findsOneWidget);
    expect(find.text('Shoulders'), findsOneWidget);
    await _tap(
      tester,
      find.bySemanticsLabel('Week of Nov 9, 3 days: Chest day, Shoulders'),
    );
    expect(find.text('Week of Nov 9: 3 days'), findsOneWidget);

    // Sliding across the chart picks the week under the finger.
    final chart = find.bySemanticsLabel(RegExp('^This week, 0 days'));
    await tester.dragFrom(tester.getCenter(chart), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('Week of Oct'), findsOneWidget);
  });

  testWidgets('fits at 320dp with 200% text', (tester) async {
    await _pump(tester, size: const Size(320, 640), textScale: 2);
    await _openFitness(tester);
    expect(tester.takeException(), isNull);
    await _tap(tester, find.byTooltip('Progress'));
    expect(tester.takeException(), isNull);
    await _tap(tester, find.byTooltip('Activities'));
    await _tap(tester, find.text('Shoulders'));
    expect(tester.takeException(), isNull);
    await _tap(tester, find.text('Repeat this workout'));
    // Big text: the controls scroll with the exercise instead of pinning.
    await tester.scrollUntilVisible(
      find.text('Log set 1'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await _tap(tester, find.text('Log set 1'));
    expect(
      find.bySemanticsLabel(RegExp('^Set 1, 25 pounds, 15 reps.')),
      findsOneWidget,
    );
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
