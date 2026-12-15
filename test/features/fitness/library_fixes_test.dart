import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/activities_screen.dart';
import 'package:vi_os/features/fitness/presentation/exercise_picker.dart';
import 'package:vi_os/features/fitness/presentation/exercises_screen.dart';
import 'package:vi_os/features/fitness/presentation/match_screen.dart';

import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

// What the library screens do when the library is missing, and with ties; one place for the fixes QA asked for.

final _now = DateTime(2026, 11, 18, 12);
const _message = "Couldn't load the exercise library. Try again.";

Future<FakeFitnessRepository> _pump(
  WidgetTester tester,
  Widget screen,
  FitnessLog log, {
  bool catalogFails = false,
  double textScale = 1,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final repo = FakeFitnessRepository(log);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        fitnessRepositoryProvider.overrideWithValue(repo),
        fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
        fitnessUserIdProvider.overrideWithValue('u'),
        fitnessClockProvider.overrideWithValue(() => _now),
        if (catalogFails)
          exerciseCatalogProvider.overrideWith(
            (ref) async => throw Exception('asset missing'),
          )
        else
          fakeCatalogOverride,
      ],
      child: MaterialApp(theme: AppTheme.fitness(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

class _Host extends StatelessWidget {
  const _Host(this.log);

  final FitnessLog log;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => pickExercise(
          context,
          log: log,
          catalog: null,
          workoutName: 'Back',
          skip: const {},
          now: _now,
        ),
        child: const Text('open'),
      ),
    ),
  );
}

void main() {
  const mine = FitnessLog(
    exercises: [
      Exercise(id: 'a', name: 'Chin-Up', catalogId: 'Chin-Up'),
      Exercise(id: 'b', name: 'Wide lat pulldown'),
    ],
    sessions: [],
  );

  group('catalogue missing', () {
    for (final (name, screen) in <(String, Widget)>[
      ('match', const MatchScreen()),
      ('exercises', const ExercisesScreen()),
    ]) {
      testWidgets('$name says so and offers Retry', (t) async {
        await _pump(t, screen, mine, catalogFails: true);
        expect(find.text(_message), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(find.text('No match found'), findsNothing);
        await t.tap(find.text('Retry'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('titles stay', (t) async {
      await _pump(t, const MatchScreen(), mine, catalogFails: true);
      expect(find.text('Match exercises'), findsOneWidget);
      await _pump(t, const ExercisesScreen(), mine, catalogFails: true);
      expect(find.text('Exercises'), findsWidgets);
    });

    testWidgets('Activities leaves out the match card', (t) async {
      await _pump(t, const ActivitiesScreen(), mine, catalogFails: true);
      expect(find.textContaining('to the library'), findsNothing);
    });

    testWidgets('Activities has it once the library is there', (t) async {
      await _pump(t, const ActivitiesScreen(), mine);
      expect(find.textContaining('to the library'), findsOneWidget);
    });

    testWidgets('the picker has no counts, and search of your own works', (
      t,
    ) async {
      await _pump(t, const _Host(mine), mine, catalogFails: true);
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      expect(find.textContaining('this week'), findsNothing);
      expect(find.text('Back'), findsWidgets);
      await t.enterText(find.byType(TextField), 'chin');
      await t.pumpAndSettle();
      expect(find.text('Chin-Up'), findsOneWidget);
    });

    testWidgets('the picker gets the library when it arrives', (t) async {
      await _pump(t, const _Host(mine), mine);
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      // The provider has it even though the sheet opened without it.
      await t.enterText(find.byType(TextField), 'barbell');
      await t.pumpAndSettle();
      expect(find.textContaining('Barbell'), findsWidgets);
    });
  });

  group('match ties', () {
    testWidgets('a tied suggestion has no one-tap tick', (t) async {
      const log = FitnessLog(
        exercises: [
          Exercise(id: 'a', name: 'Lat pulldown'),
          Exercise(id: 'b', name: 'Hammer curl'),
        ],
        sessions: [],
      );
      await _pump(t, const MatchScreen(), log);
      expect(
        find.byTooltip('Accept Hammer Curls for Hammer curl'),
        findsOneWidget,
      );
      expect(find.byTooltip(RegExp('for Lat pulldown')), findsNothing);
      await t.tap(find.text('Lat pulldown'));
      await t.pumpAndSettle();
      expect(find.text('SUGGESTED'), findsOneWidget);
      expect(find.text('Pick another'), findsOneWidget);
    });
  });

  group('exercises: fix muscles', () {
    Future<void> openMuscles(WidgetTester t) async {
      await t.tap(find.text('Back'));
      await t.pumpAndSettle();
      await t.tap(find.text('Lats'));
      await t.pumpAndSettle();
      await t.tap(find.text('Chin-Up'));
      await t.pumpAndSettle();
      await t.tap(find.text('Muscles'));
      await t.pumpAndSettle();
    }

    testWidgets("Save with the library's muscles leaves no override", (
      t,
    ) async {
      final repo = await _pump(t, const ExercisesScreen(), mine);
      await openMuscles(t);
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(repo.exercises.firstWhere((e) => e.id == 'a').muscles, isEmpty);
      expect(find.textContaining('your muscles'), findsNothing);
    });

    testWidgets('Save with something else does set it', (t) async {
      final repo = await _pump(t, const ExercisesScreen(), mine);
      await openMuscles(t);
      for (final label in ['Arms', 'Biceps', 'Done']) {
        await t.ensureVisible(find.text(label));
        await t.pumpAndSettle();
        await t.tap(find.text(label));
        await t.pumpAndSettle();
      }
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(repo.exercises.firstWhere((e) => e.id == 'a').muscles, [
        'biceps',
        'lats',
      ]);
    });
  });

  group('exercises: the whole library', () {
    Future<void> openHammer(WidgetTester t) async {
      await t.enterText(find.byType(TextField), 'hammer');
      await t.pumpAndSettle();
      await t.tap(find.text('Hammer Curls'));
      await t.pumpAndSettle();
    }

    testWidgets('lists library exercises not done yet, without a match row', (
      t,
    ) async {
      await _pump(t, const ExercisesScreen(), mine);
      await openHammer(t);
      expect(find.textContaining('Not done yet'), findsOneWidget);
      expect(find.text('Library match'), findsNothing);
      expect(find.text('Make it custom'), findsNothing);
    });

    testWidgets('retagging one adds it to yours with those muscles', (t) async {
      final repo = await _pump(t, const ExercisesScreen(), mine);
      await openHammer(t);
      await t.tap(find.text('Muscles'));
      await t.pumpAndSettle();
      for (final label in ['Arms', 'Triceps', 'Done']) {
        await t.ensureVisible(find.text(label));
        await t.pumpAndSettle();
        await t.tap(find.text(label));
        await t.pumpAndSettle();
      }
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      final added = repo.exercises.singleWhere((e) => e.name == 'Hammer Curls');
      expect(added.catalogId, isNotNull);
      expect(added.custom, isFalse);
      expect(added.muscles, contains('triceps'));
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('inside a muscle, search finds only that muscle\'s exercises', (
    t,
  ) async {
    await _pump(t, const ExercisesScreen(), mine);
    await t.tap(find.text('Back'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lats'));
    await t.pumpAndSettle();
    expect(find.text('Search lats'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'chin');
    await t.pumpAndSettle();
    expect(find.text('Chin-Up'), findsWidgets);
    expect(find.text('Wide lat pulldown'), findsNothing);
    await t.enterText(find.byType(TextField), 'zzzz');
    await t.pumpAndSettle();
    expect(find.text('No exercise matches. Try another word.'), findsOneWidget);
    // Going back and in again starts with an empty search.
    await t.tap(find.byTooltip('Back to back'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lats'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'zzzz'), findsNothing);
  });

  testWidgets('Activities says "1 exercise"', (t) async {
    const log = FitnessLog(
      exercises: [Exercise(id: 'b', name: 'Wide lat pulldown')],
      sessions: [],
    );
    await _pump(t, const ActivitiesScreen(), log);
    expect(find.text('Match your 1 exercise to the library'), findsOneWidget);
  });

  testWidgets('the filter segments are 48dp to hit', (t) async {
    await _pump(t, const ExercisesScreen(), mine);
    for (final label in ['All', 'Library', 'Custom']) {
      final segment = find.bySemanticsLabel(label);
      expect(
        t.getSize(segment).height,
        greaterThanOrEqualTo(48),
        reason: label,
      );
    }
  });

  testWidgets('Library and Custom filter the groups, All brings them back', (
    t,
  ) async {
    const log = FitnessLog(
      exercises: [
        Exercise(id: 'a', name: 'Chin-Up', catalogId: 'Chin-Up'),
        Exercise(id: 'c', name: 'Rope Row', custom: true, muscles: ['lats']),
      ],
      sessions: [],
    );
    await _pump(t, const ExercisesScreen(), log);
    await t.tap(find.bySemanticsLabel('Custom'));
    await t.pumpAndSettle();
    await t.tap(find.text('Back'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lats'));
    await t.pumpAndSettle();
    expect(find.text('Rope Row'), findsOneWidget);
    expect(find.text('Chin-Up'), findsNothing);
    await t.tap(find.bySemanticsLabel('Library'));
    await t.pumpAndSettle();
    expect(find.text('Chin-Up'), findsOneWidget);
    expect(find.text('Rope Row'), findsNothing);
    await t.tap(find.bySemanticsLabel('All'));
    await t.pumpAndSettle();
    expect(find.text('Chin-Up'), findsOneWidget);
    expect(find.text('Rope Row'), findsOneWidget);
  });
}
