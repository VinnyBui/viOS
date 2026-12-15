import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/catalog.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/activities_screen.dart';
import 'package:vi_os/features/fitness/presentation/exercise_picker.dart';
import 'package:vi_os/features/fitness/presentation/exercises_screen.dart';
import 'package:vi_os/features/fitness/presentation/match_screen.dart';
import 'package:vi_os/features/fitness/presentation/progress_screen.dart';
import 'package:vi_os/features/fitness/presentation/tag_sheet.dart';

import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

// Worst case for the exercise library screens. Pictures go to
// build/break_ui/ for a look; the asserts are "nothing overflows or throws".

final _now = DateTime(2026, 11, 18, 12); // a Wednesday
const _long =
    'Single-arm incline dumbbell Bulgarian split squat with pause at the '
    'bottom'; // 74

/// 200 exercises (most unmatched, long names), one linked exercise with 25
/// sets of 500 reps at 100 lb this week (1,250,000 lbs).
FitnessLog _big() {
  final exercises = [
    for (var i = 0; i < 200; i++)
      Exercise(
        id: 'e$i',
        name: i % 3 == 0 ? '$_long $i' : 'Machine row variation $i',
        custom: i % 17 == 0,
        muscles: i % 17 == 0 ? const ['lats', 'traps'] : const [],
      ),
    const Exercise(
      id: 'heavy',
      name: 'Barbell Squat',
      catalogId: 'Barbell_Squat',
    ),
  ];
  SetEntry s(String id) => SetEntry(id: id, weight: 100, reps: 500);
  return FitnessLog(
    exercises: exercises,
    sessions: [
      for (var w = 0; w < 8; w++)
        Workout(
          id: 'w$w',
          name: 'Legs',
          startedAt: DateTime(2026, 11, 16 - 7 * w, 9),
          finishedAt: DateTime(2026, 11, 16 - 7 * w, 10),
          exercises: [
            ExerciseSets(
              exerciseId: 'heavy',
              sets: [for (var k = 0; k < 25; k++) s('h$w-$k')],
            ),
            ExerciseSets(exerciseId: 'e3', sets: [s('x$w')]),
          ],
        ),
    ],
  );
}

/// Linked and custom only: nothing left to match.
FitnessLog _allMatched() => const FitnessLog(
  exercises: [
    Exercise(id: 'a', name: 'Chin-Up', catalogId: 'Chin-Up'),
    Exercise(id: 'b', name: 'Mine', custom: true),
  ],
  sessions: [],
);

final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  final b =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await b.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/break_ui')..createSync(recursive: true);
    await File('${dir.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
}

/// Scrolls the list on top until [f] can be tapped.
Future<void> _scrollTo(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    f,
    200,
    scrollable: find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen,
  FitnessLog log, {
  bool catalogFails = false,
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
        fitnessRepositoryProvider.overrideWithValue(FakeFitnessRepository(log)),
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
      child: RepaintBoundary(
        key: _boundary,
        child: MaterialApp(theme: AppTheme.fitness(), home: screen),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// A button that opens the picker (or tag sheet) over [log].
class _Host extends StatelessWidget {
  const _Host(this.log, {this.catalog, this.tag = false});

  final FitnessLog log;
  final ExerciseCatalog? catalog;
  final bool tag;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => tag
            ? showTagSheet(
                context,
                name: _long,
                initial: const ['chest', 'shoulders', 'triceps'],
                fix: true,
                note: 'Library: Middle back',
              )
            : pickExercise(
                context,
                log: log,
                catalog: catalog,
                workoutName: 'Back and biceps',
                skip: const {},
                usage: (_) => (workouts: 3, sets: 9),
                onDelete: (_) {},
                now: _now,
              ),
        child: const Text('open'),
      ),
    ),
  );
}

const _sizes = <(String, Size, double)>[
  ('390', Size(390, 844), 1),
  ('320_200', Size(320, 640), 2),
];

void main() {
  for (final (tag, size, scale) in _sizes) {
    group('at $tag', () {
      Future<void> go(
        WidgetTester t,
        Widget w,
        FitnessLog l, {
        bool fails = false,
      }) => _pump(t, w, l, catalogFails: fails, size: size, textScale: scale);

      testWidgets('match list: 200 unmatched, long names', (t) async {
        await go(t, const MatchScreen(), _big());
        expect(t.takeException(), isNull);
        await _shot(t, 'match_big_$tag');
        await t.tap(find.textContaining('Done'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'match_big_done_$tag');
      });

      testWidgets('match list: all matched, none at all', (t) async {
        await go(t, const MatchScreen(), _allMatched());
        expect(find.text('Everything is matched.'), findsOneWidget);
        expect(t.takeException(), isNull);
        await go(t, const MatchScreen(), FitnessLog.empty);
        expect(find.text('No exercises yet.'), findsOneWidget);
        expect(t.takeException(), isNull);
      });

      testWidgets('match choices sheet with the longest name', (t) async {
        await go(t, const MatchScreen(), _big());
        await t.tap(find.textContaining(_long).first);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'match_choices_$tag');
      });

      testWidgets('exercises: 200 rows, none', (t) async {
        await go(t, const ExercisesScreen(), _big());
        expect(t.takeException(), isNull);
        await _shot(t, 'exercises_big_$tag');
        await go(t, const ExercisesScreen(), FitnessLog.empty);
        expect(t.takeException(), isNull);
      });

      testWidgets('exercises: a group, search, Custom', (t) async {
        await go(t, const ExercisesScreen(), _big());
        await _scrollTo(t, find.text('Back'));
        await t.tap(find.text('Back'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'exercises_group_$tag');
      });

      testWidgets('exercises: Custom filter and an empty group', (t) async {
        await go(t, const ExercisesScreen(), _allMatched());
        await t.tap(find.bySemanticsLabel('Custom'));
        await t.pumpAndSettle();
        await _shot(t, 'exercises_custom_$tag');
        await _scrollTo(t, find.text('Legs'));
        await t.tap(find.text('Legs'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'exercises_empty_$tag');
      });

      testWidgets('progress and activities with 200 unmatched', (t) async {
        await go(t, const ProgressScreen(), _big());
        expect(t.takeException(), isNull);
        await _shot(t, 'progress_big_$tag');
        await go(t, const ActivitiesScreen(), _big());
        expect(t.takeException(), isNull);
        await _shot(t, 'activities_big_$tag');
      });

      testWidgets('picker: tiles, a group, typing, 200 own', (t) async {
        final log = _big();
        await go(t, _Host(log, catalog: fakeCatalog), log);
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'picker_tiles_$tag');
        await _scrollTo(t, find.text('Legs'));
        await t.tap(find.text('Legs'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'picker_group_$tag');
        await _scrollTo(t, find.text('Hamstrings'));
        await t.tap(find.text('Hamstrings'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'picker_muscle_$tag');
        await t.tap(find.byTooltip('Back to legs'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), _long);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'picker_typing_$tag');
      });

      testWidgets('picker: no exercises at all, no catalogue', (t) async {
        await go(
          t,
          const _Host(FitnessLog.empty),
          FitnessLog.empty,
          fails: true,
        );
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.textContaining('this week'), findsNothing);
        await _shot(t, 'picker_nocatalog_$tag');
        // The note about the library pushes the tiles down at 200% text.
        await _scrollTo(t, find.text('Back'));
        await t.tap(find.text('Back'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'picker_nocatalog_group_$tag');
      });

      testWidgets('tag sheet with the longest name', (t) async {
        await go(t, const _Host(FitnessLog.empty, tag: true), FitnessLog.empty);
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'tag_$tag');
        await _scrollTo(t, find.text('Legs'));
        await t.tap(find.text('Legs'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await _shot(t, 'tag_legs_$tag');
      });

      testWidgets('catalogue failed to load: every library screen', (t) async {
        final log = _big();
        for (final (name, w) in <(String, Widget)>[
          ('match', const MatchScreen()),
          ('exercises', const ExercisesScreen()),
          ('activities', const ActivitiesScreen()),
        ]) {
          await go(t, w, log, fails: true);
          expect(t.takeException(), isNull, reason: name);
          await _shot(t, 'failed_${name}_$tag');
        }
      });
    });
  }

  testWidgets('picker with 200 own exercises stays quick while typing', (
    t,
  ) async {
    final log = _big();
    await _pump(t, _Host(log, catalog: fakeCatalog), log);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    final sw = Stopwatch()..start();
    for (final q in ['r', 'ro', 'row', 'row v']) {
      await t.enterText(find.byType(TextField), q);
      await t.pump();
    }
    sw.stop();
    // ignore: avoid_print
    print(
      'typing 4 keystrokes over 200 exercises: ${sw.elapsedMilliseconds} ms',
    );
    expect(sw.elapsedMilliseconds, lessThan(3000));
  });
}
