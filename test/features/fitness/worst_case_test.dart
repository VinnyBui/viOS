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
import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

// Worst realistic data for the fitness screens. Limits come from the schema:
// workout names 60 characters, exercise names 80.

const _longWorkout =
    'Back and biceps with the long finisher superset circuit'; // 55
const _longExercise =
    'Single-arm incline dumbbell Bulgarian split squat with pause at the '
    'bottom';

final _exercises = [
  const Exercise(id: 'long', name: _longExercise),
  const Exercise(id: 'bench', name: 'Bench press'),
  const Exercise(id: 'a', name: 'A'),
];

/// 12 sets, weights with decimals, a body-weight set and a four-digit total.
List<SetEntry> _twelveSets(String p) => [
  for (var i = 0; i < 12; i++)
    SetEntry(
      id: '$p$i',
      weight: i == 11 ? 0 : 1002.5 + i,
      reps: i == 0 ? 1 : 12 + i,
    ),
];

Workout _w(
  String id,
  String name,
  DateTime at, {
  int minutes = 64,
  String exercise = 'long',
}) => Workout(
  id: id,
  name: name,
  startedAt: at,
  finishedAt: at.add(Duration(minutes: minutes)),
  exercises: [
    ExerciseSets(exerciseId: exercise, sets: _twelveSets(id)),
    ExerciseSets(exerciseId: 'a', sets: _twelveSets('$id-a')),
  ],
);

/// Ten workouts on Monday 16 Nov (this week), eight distinct names (more
/// than the ten colours), the longest names, a one-letter name, an emoji
/// name, one that runs past midnight, and older weeks behind them.
FitnessLog worstLog() {
  final names = [
    _longWorkout,
    'A',
    'Legs 🦵',
    'Push',
    'push ', // same name as "Push": shares its colour
    'Pull',
    'Shoulders and arms',
    'Core',
    'Mobility',
    'Evening run',
  ];
  return FitnessLog(
    exercises: _exercises,
    sessions: [
      for (var i = 0; i < names.length; i++)
        _w(
          'today$i',
          names[i],
          DateTime(2026, 11, 16, 6 + i, 5),
          minutes: i == 9 ? 7 * 60 : 64,
          exercise: i.isEven ? 'long' : 'bench',
        ),
      for (var d = 1; d < 40; d++)
        _w('old$d', names[d % names.length], DateTime(2026, 11, 16 - d, 18)),
    ],
  );
}

Future<void> _pump(
  WidgetTester tester,
  FitnessLog log, {
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
        fitnessRepositoryProvider.overrideWithValue(FakeFitnessRepository(log)),
        fakeCatalogOverride,
        fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
        fitnessUserIdProvider.overrideWithValue('test-user'),
        fitnessClockProvider.overrideWithValue(
          () => DateTime(2026, 11, 16, 23, 40),
        ),
      ],
      child: const ViosApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

/// Scrolls the screen's list to the top, then down until [finder] shows.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.drag(find.byType(ListView).first, const Offset(0, 6000));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
}

Future<void> _openFitness(WidgetTester tester) async {
  await _tap(tester, find.bySemanticsLabel('Finance, switch module'));
  await _tap(tester, find.text('Fitness'));
}

Future<void> _walk(WidgetTester tester, {required bool openAll}) async {
  await _openFitness(tester);
  expect(tester.takeException(), isNull, reason: 'Activities');
  await tester.drag(find.byType(ListView).first, const Offset(0, -3000));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: 'Activities, scrolled');

  await _tap(tester, find.byTooltip('Progress'));
  expect(tester.takeException(), isNull, reason: 'Progress');
  await _tap(tester, find.byTooltip('Activities'));

  await _reveal(tester, find.text(_longWorkout));
  await _tap(tester, find.text(_longWorkout));
  expect(tester.takeException(), isNull, reason: 'Past workout, closed');
  if (openAll) {
    await _reveal(tester, find.text(_longExercise));
    await _tap(tester, find.text(_longExercise));
    await _reveal(tester, find.text('A'));
    await _tap(tester, find.text('A'));
    expect(tester.takeException(), isNull, reason: 'Past workout, open');
    await _reveal(tester, find.text(_longExercise));
    await _tap(tester, find.text(_longExercise));
    expect(
      tester.takeException(),
      isNull,
      reason: 'Past workout, closed again',
    );
  }
}

void main() {
  testWidgets('worst-case workouts fit at 390dp', (tester) async {
    await _pump(tester, worstLog());
    await _walk(tester, openAll: true);
  });

  testWidgets('worst-case workouts fit at 320dp and 200% text', (tester) async {
    await _pump(tester, worstLog(), size: const Size(320, 640), textScale: 2);
    await _walk(tester, openAll: true);
  });

  testWidgets('worst-case workouts fit at 320dp and 130% text', (tester) async {
    await _pump(tester, worstLog(), size: const Size(320, 640), textScale: 1.3);
    await _walk(tester, openAll: true);
  });

  for (final (label, size, scale) in [
    ('390dp', const Size(390, 844), 1.0),
    // Taller: Record's title and field alone overflow 640dp at 200%.
    ('320dp and 200% text', const Size(320, 1000), 2.0),
  ]) {
    testWidgets('Record cards, worst-case names, $label', (tester) async {
      await _pump(tester, worstLog(), size: size, textScale: scale);
      await _openFitness(tester);
      await _tap(tester, find.byTooltip('Record'));
      expect(tester.takeException(), isNull, reason: 'Record');
      expect(find.text(_longWorkout), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'bi');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Record, typed');
    });
  }

  testWidgets('no workouts: empty state and an empty Progress', (tester) async {
    await _pump(tester, FitnessLog.empty);
    await _openFitness(tester);
    expect(find.text('No workouts yet'), findsOneWidget);
    await _tap(tester, find.byTooltip('Progress'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('same name shares a colour: Push and "push "', (tester) async {
    final log = worstLog().withColours();
    expect(log.colourOf('Push'), log.colourOf(' PUSH'));
    // 9 distinct names (the two Pushes count once), each with its own colour.
    expect(log.colours.length, 9);
    expect(log.colours.values.every((i) => i >= 0 && i < 10), isTrue);
  });
}
