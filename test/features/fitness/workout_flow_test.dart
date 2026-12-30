import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/active_workout.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/domain/fitness_repository.dart';
import 'package:vi_os/features/fitness/presentation/fitness_widgets.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';
import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

Future<FakeFitnessRepository> _pump(
  WidgetTester tester, {
  FitnessLog? log,
  Size size = const Size(390, 844),
  double textScale = 1,
  DateTime Function()? clock,
  FitnessStore? store,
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
        fitnessStoreProvider.overrideWithValue(store ?? MemoryFitnessStore()),
        fitnessUserIdProvider.overrideWithValue('test-user'),
        // Monday 16 Nov.
        fitnessClockProvider.overrideWithValue(
          clock ?? () => DateTime(2026, 11, 16, 18, 34),
        ),
        fakeCatalogOverride,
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
  await _tap(tester, find.bySemanticsLabel('Menu'));
  await _tap(tester, find.text('Fitness'));
}

void main() {
  testWidgets('Activities groups past workouts by day, with no exercises', (
    tester,
  ) async {
    await _pump(tester);
    await _openFitness(tester);

    expect(find.text('Nothing yet'), findsOneWidget);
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
    await _tap(tester, find.text('Add “Lat pulldown” as your own'));
    // From the tiles the muscles are asked; skipping leaves it untagged.
    expect(find.text('Which muscles does it train?'), findsOneWidget);
    await _tap(tester, find.text('Skip'));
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

  testWidgets('opening "Last time" lists only the times before it', (
    tester,
  ) async {
    await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.byTooltip('Record'));
    await tester.enterText(find.byType(TextField), 'chest day');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Repeat Chest day'));

    Finder row(PastSession h) =>
        find.bySemanticsLabel(RegExp('^${shortDate(h.date)}:'));
    final line = find.bySemanticsLabel(RegExp('^Last time,'));

    // Done once: nothing before it, so nothing to open.
    expect(sampleLog().historyOf('incline'), hasLength(1));
    expect(
      find.bySemanticsLabel(RegExp('Show the [0-9]+ before')),
      findsNothing,
    );
    expect(find.byIcon(Icons.expand_more), findsOneWidget); // leave workout

    await _tap(tester, find.byTooltip('Next exercise'));
    final history = sampleLog().historyOf('bench');
    expect(history.length, greaterThan(1));
    await _tap(tester, line);
    expect(row(history.first), findsNothing);
    for (final h in history.skip(1)) {
      expect(row(h), findsOneWidget);
    }
  });

  testWidgets('drag an exercise up the list, and that order is saved', (
    tester,
  ) async {
    final repo = await _pump(tester);
    await _openFitness(tester);
    await _tap(tester, find.byTooltip('Record'));
    await tester.enterText(find.byType(TextField), 'chest day');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Repeat Chest day'));
    await _tap(tester, find.bySemanticsLabel(RegExp('Show the workout')));

    double top(String name) => tester.getTopLeft(find.text(name).first).dy;
    expect(top('Incline press'), lessThan(top('Bench press')));
    await tester.timedDrag(
      find.byIcon(Icons.drag_handle).at(1),
      const Offset(0, -100),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();
    expect(top('Bench press'), lessThan(top('Incline press')));

    // Log one of each; the saved workout keeps the new order.
    await _tap(tester, find.text('Bench press'));
    await _tap(tester, find.text('Log set 1'));
    await _tap(tester, find.byTooltip('Next exercise'));
    await _tap(tester, find.text('Log set 1'));
    await _tap(tester, find.text('Finish'));
    await _tap(tester, find.text('Save workout'));

    final saved = repo.workouts.reduce(
      (a, b) => a.startedAt.isAfter(b.startedAt) ? a : b,
    );
    expect(saved.exercises.map((e) => e.exerciseId), ['bench', 'incline']);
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
    await tester.enterText(find.byType(TextField), 'cable side');
    await tester.pumpAndSettle();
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

    // Undo brings it back. Unmatched exercises sit under no body part yet,
    // so they're found by search.
    await tester.enterText(find.byType(TextField), 'bench press');
    await tester.pumpAndSettle();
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

    await tester.enterText(find.byType(TextField), 'cable side');
    await tester.pumpAndSettle();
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
    // The sets per body part sit above the month now.
    await tester.scrollUntilVisible(
      find.text('This week: 0 days'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('This week: 0 days'), findsOneWidget);
    // The key lists each workout in the 12 weeks, once, in slot order.
    expect(find.text('Chest day'), findsOneWidget);
    // The key's label (12sp); the body-part card says it in 14sp.
    expect(
      find.byWidgetPredicate(
        (w) => w is Text && w.data == 'Shoulders' && w.style?.fontSize == 12,
      ),
      findsOneWidget,
    );
    final week = find.bySemanticsLabel(
      'Week of Nov 9, 3 days: Chest day, Shoulders',
    );
    await tester.scrollUntilVisible(
      week,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Clear of the bottom bar, which the bars would otherwise sit under.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    // The bar sits at the foot of its cell; the cell's middle is the chart.
    await tester.tapAt(
      tester.getBottomLeft(week) +
          Offset(tester.getSize(week).width / 2, 0) -
          const Offset(0, 8),
    );
    await tester.pumpAndSettle();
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
    // The match card pushes the days down at this size.
    await tester.scrollUntilVisible(
      find.text('Shoulders'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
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

  group('a workout left open', () {
    final start = DateTime(2026, 11, 16, 18, 24);
    final nextMorning = DateTime(2026, 11, 17, 6, 4);
    late DateTime now;

    /// Opens Shoulders, logs one set 48 minutes in, then moves to [then] and
    /// opens the finish screen.
    Future<FakeFitnessRepository> finishAt(
      WidgetTester tester,
      DateTime then,
    ) async {
      now = start;
      final repo = await _pump(tester, clock: () => now);
      await _openFitness(tester);
      await _tap(tester, find.byTooltip('Record'));
      await _tap(tester, find.text('Shoulders'));
      now = start.add(const Duration(minutes: 48));
      await _tap(tester, find.text('Log set 1'));
      now = then;
      await _tap(tester, find.text('Finish'));
      return repo;
    }

    Duration saved(FakeFitnessRepository repo) {
      final w = repo.workouts.singleWhere((w) => w.startedAt == start);
      return w.finishedAt.difference(w.startedAt);
    }

    Future<void> type(WidgetTester tester, String digits) async {
      for (final k in digits.split('')) {
        await _tap(tester, find.widgetWithText(TextButton, k));
      }
    }

    testWidgets('overnight ends at the last set', (tester) async {
      final repo = await finishAt(tester, nextMorning);
      expect(
        find.bySemanticsLabel(
          'Duration, 48 min. Ends at your last set, 7:12 pm. '
          'Open for 11 h 40 min.',
        ),
        findsOneWidget,
      );
      expect(find.text('1 exercise'), findsOneWidget);
      await _tap(tester, find.text('Save workout'));
      expect(saved(repo), const Duration(minutes: 48));
    });

    testWidgets('the duration can be typed, within the open time', (
      tester,
    ) async {
      final repo = await finishAt(tester, nextMorning);
      await _tap(tester, find.text('Duration'));
      FilledButton done() =>
          tester.widget(find.widgetWithText(FilledButton, 'Done'));
      await type(tester, '0');
      expect(find.text('At least 1 min'), findsOneWidget);
      expect(done().onPressed, isNull);
      await type(tester, '701');
      expect(find.text('At most 11 h 40 min'), findsOneWidget);
      expect(done().onPressed, isNull);
      for (var i = 0; i < 3; i++) {
        await _tap(tester, find.byTooltip('Delete'));
      }
      await type(tester, '75');
      expect(find.text('1 h 15 min'), findsOneWidget);
      await _tap(tester, find.text('Done'));
      expect(
        find.bySemanticsLabel('Duration, 1 h 15 min. Open for 11 h 40 min.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Save workout'));
      expect(saved(repo), const Duration(minutes: 75));
    });

    testWidgets('the full time can be kept from the sheet', (tester) async {
      final repo = await finishAt(tester, nextMorning);
      await _tap(tester, find.text('Duration'));
      await _tap(tester, find.text('Keep 11 h 40 min'));
      await _tap(tester, find.text('Save workout'));
      expect(saved(repo), const Duration(hours: 11, minutes: 40));
    });

    testWidgets('logging another set drops the earlier choice', (tester) async {
      final repo = await finishAt(tester, nextMorning);
      await _tap(tester, find.text('Duration'));
      await type(tester, '75');
      await _tap(tester, find.text('Done'));
      await _tap(tester, find.byTooltip('Back to the workout'));
      await _tap(tester, find.text('Log set 2'));
      await _tap(tester, find.text('Finish'));
      expect(
        find.bySemanticsLabel('Duration, 11 h 40 min. Open for 11 h 40 min.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Save workout'));
      expect(saved(repo), const Duration(hours: 11, minutes: 40));
    });

    testWidgets('a recent last set means the full time', (tester) async {
      final repo = await finishAt(
        tester,
        start.add(const Duration(hours: 1, minutes: 17)),
      );
      // 29 minutes after the set, but not yet long enough to question.
      expect(find.text('Duration'), findsNothing);
      await _tap(tester, find.byTooltip('Back to the workout'));
      now = start.add(const Duration(hours: 4));
      await _tap(tester, find.text('Log set 2'));
      now = now.add(const Duration(minutes: 29));
      await _tap(tester, find.text('Finish'));
      expect(
        find.bySemanticsLabel('Duration, 4 h 29 min. Open for 4 h 29 min.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Save workout'));
      expect(saved(repo), const Duration(hours: 4, minutes: 29));
    });

    testWidgets('three hours or less is left alone', (tester) async {
      final repo = await finishAt(tester, start.add(const Duration(hours: 3)));
      expect(find.text('Duration'), findsNothing);
      expect(find.text('1 exercise · 3 h 0 min'), findsOneWidget);
      await _tap(tester, find.text('Save workout'));
      expect(saved(repo), const Duration(hours: 3));
    });

    for (final then in [
      const Duration(minutes: 48),
      const Duration(hours: 4),
    ]) {
      testWidgets(
        'Save keeps what is shown after a night on the screen, at $then',
        (tester) async {
          final repo = await finishAt(tester, start.add(then));
          now = now.add(const Duration(hours: 11));
          await _tap(tester, find.text('Save workout'));
          // At 4 h the last set is long past, so it shows the 48 minutes.
          expect(saved(repo), const Duration(minutes: 48));
        },
      );
    }

    Future<FakeFitnessRepository> finishWithNoSetTimes(
      WidgetTester tester,
    ) async {
      final store = MemoryFitnessStore();
      final old = ActiveWorkout.repeat(
        sampleLog().sessions.firstWhere((w) => w.name == 'Shoulders'),
        sampleLog(),
        start,
      ).logSet();
      await store.write('fitness.test-user.active', jsonEncode(old.toJson()));
      final repo = await _pump(tester, store: store, clock: () => nextMorning);
      await _openFitness(tester);
      await _tap(tester, find.byTooltip('Resume workout'));
      await _tap(tester, find.text('Finish'));
      return repo;
    }

    for (final keep in [false, true]) {
      testWidgets('with no set times it asks: ${keep ? 'keep' : 'add'}', (
        tester,
      ) async {
        final repo = await finishWithNoSetTimes(tester);
        expect(find.text('Not set'), findsOneWidget);
        expect(find.text('Save workout'), findsNothing);
        if (keep) {
          await _tap(tester, find.text('Keep 11 h 40 min'));
        } else {
          await _tap(tester, find.text('Add duration'));
          await type(tester, '50');
          await _tap(tester, find.text('Done'));
          expect(find.text('Keep 11 h 40 min'), findsNothing);
          await _tap(tester, find.text('Save workout'));
        }
        expect(
          saved(repo),
          keep
              ? const Duration(hours: 11, minutes: 40)
              : const Duration(minutes: 50),
        );
      });
    }

    testWidgets('Add duration and Keep fit at 320dp with 200% text', (
      tester,
    ) async {
      await finishWithNoSetTimes(tester);
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Not set'), findsOneWidget);
      expect(find.text('Add duration').hitTestable(), findsOneWidget);
      expect(find.text('Keep 11 h 40 min').hitTestable(), findsOneWidget);
    });

    testWidgets('card and sheet fit at 320dp with 200% text', (tester) async {
      await finishAt(tester, nextMorning);
      // Set here: the Record screen on the way has its own overflow at this
      // size.
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pumpAndSettle();
      expect(find.text('48 min'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Duration'));
      await type(tester, '700');
      await _tap(tester, find.text('Done'));
      expect(find.text('11 h 40 min'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
