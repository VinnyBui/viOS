import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/catalog.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/body_figure.dart';
import 'package:vi_os/features/fitness/presentation/exercise_picker.dart';
import 'package:vi_os/features/fitness/presentation/library_widgets.dart';
import 'package:vi_os/features/fitness/presentation/exercises_screen.dart';

import '../../fake_fitness.dart';

// The Exercises screen with the real catalogue (assets/fitness/exercises.json,
// ~534 entries): long lists, wide search, 320dp at 200% text, the Custom
// filter, and retagging a library entry the user hasn't done.

final _now = DateTime(2026, 11, 18, 12);
final _real = ExerciseCatalog.fromJson(
  File('assets/fitness/exercises.json').readAsStringSync(),
);

Future<FakeFitnessRepository> _pump(
  WidgetTester tester,
  FitnessLog log, {
  double textScale = 1,
  Size size = const Size(390, 844),
  Widget screen = const ExercisesScreen(),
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
        exerciseCatalogProvider.overrideWithValue(AsyncData(_real)),
      ],
      child: MaterialApp(theme: AppTheme.fitness(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _tagTriceps(WidgetTester t) async {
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
}

void main() {
  const empty = FitnessLog(exercises: [], sessions: []);

  test('the real catalogue is the size the spec says', () {
    expect(_real.all.length, greaterThan(500));
  });

  for (final (label, size, scale) in <(String, Size, double)>[
    ('390 at 100%', const Size(390, 844), 1.0),
    ('320 at 200%', const Size(320, 640), 2.0),
  ]) {
    group('real catalogue, $label', () {
      testWidgets('overview: counts add up and nothing overflows', (t) async {
        await _pump(t, empty, size: size, textScale: scale);
        expect(find.text('${_real.all.length} exercises'), findsOneWidget);
        expect(t.takeException(), isNull);
      });

      testWidgets('every group opens, its header count is the list, scrolls', (
        t,
      ) async {
        await _pump(t, empty, size: size, textScale: scale);
        for (final g in BodyGroup.values) {
          final n = _real.all
              .where((c) => c.primary.any(g.muscles.contains))
              .length;
          final tile = find.text(g.label);
          await t.ensureVisible(tile.first);
          await t.pumpAndSettle();
          await t.tap(tile.first);
          await t.pumpAndSettle();
          expect(
            find.text(n == 1 ? '1 exercise' : '$n exercises'),
            findsWidgets,
            reason: '${g.label} header count',
          );
          // Each tile in the group (muscle or part) opens its own list.
          final tiles = find.byType(BodyTile).evaluate().length;
          for (var i = 0; i < tiles; i++) {
            final tile = find.byType(BodyTile).at(i);
            await t.ensureVisible(tile);
            await t.pumpAndSettle();
            await t.tap(tile);
            await t.pumpAndSettle();
            await t.fling(find.byType(ListView), const Offset(0, -4000), 6000);
            await t.pumpAndSettle();
            await t.fling(find.byType(ListView), const Offset(0, 4000), 6000);
            await t.pumpAndSettle();
            expect(t.takeException(), isNull, reason: '${g.label} tile $i');
            await t.scrollUntilVisible(
              find.byType(BackBar),
              -400,
              scrollable: find.byType(Scrollable).first,
              maxScrolls: 400,
            );
            await t.tap(
              find.descendant(
                of: find.byType(BackBar),
                matching: find.byType(IconButton),
              ),
            );
            await t.pumpAndSettle();
          }
          await t.fling(find.byType(ListView), const Offset(0, 4000), 6000);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: g.label);
          await t.scrollUntilVisible(
            find.byTooltip('Back to body parts'),
            -400,
            scrollable: find.byType(Scrollable).first,
            maxScrolls: 400,
          );
          await t.tap(find.byTooltip('Back to body parts'));
          await t.pumpAndSettle();
        }
      });

      testWidgets('search matching hundreds', (t) async {
        await _pump(t, empty, size: size, textScale: scale);
        final sw = Stopwatch()..start();
        await t.enterText(find.byType(TextField), 'a');
        await t.pump();
        final hits = _real.all
            .where((c) => ExerciseCatalog.matches('a', c.name))
            .length;
        // ignore: avoid_print
        print(
          'search "a": $hits hits, first frame ${sw.elapsedMilliseconds}ms',
        );
        expect(find.text('$hits exercises'), findsOneWidget);
        expect(t.takeException(), isNull);
        sw.reset();
        for (final q in ['ab', 'abc', 'abcd']) {
          await t.enterText(find.byType(TextField), q);
          await t.pump();
        }
        // ignore: avoid_print
        print('3 more keystrokes: ${sw.elapsedMilliseconds}ms');
        expect(
          find.text('No exercise matches. Try another word.'),
          findsOneWidget,
        );
      });

      testWidgets('Custom on with none of yours: copy, tiles, search', (
        t,
      ) async {
        await _pump(t, empty, size: size, textScale: scale);
        await t.tap(find.bySemanticsLabel('Custom'));
        await t.pumpAndSettle();
        // ignore: avoid_print
        print(
          'Custom on, none made: tiles say "None": '
          '${find.text('None').evaluate().length}',
        );
        final chest = _real.all
            .where((c) => c.primary.any(BodyGroup.chest.muscles.contains))
            .length;
        await t.ensureVisible(find.text('Chest'));
        await t.pumpAndSettle();
        await t.tap(find.text('Chest'));
        await t.pumpAndSettle();
        // Below the grid of "None" tiles, so out of sight at 200%.
        await t.scrollUntilVisible(
          find.text('Show all $chest'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('No custom chest exercises.'), findsOneWidget);
        await t.tap(find.text('Show all $chest'));
        await t.pumpAndSettle();
        expect(find.text('No custom chest exercises.'), findsNothing);
        expect(t.takeException(), isNull);
      });
    });
  }

  for (final (label, size, scale) in <(String, Size, double)>[
    ('390 at 100%', const Size(390, 844), 1.0),
    ('320 at 200%', const Size(320, 640), 2.0),
  ]) {
    testWidgets('Custom on with one custom biceps exercise, $label', (t) async {
      const log = FitnessLog(
        exercises: [
          Exercise(
            id: 'c',
            name: 'Cable Curl Thing',
            custom: true,
            muscles: ['biceps'],
          ),
        ],
        sessions: [],
      );
      await _pump(t, log, size: size, textScale: scale);
      await t.tap(find.bySemanticsLabel('Custom'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Arms'));
      await t.pumpAndSettle();
      expect(find.text('1 custom'), findsOneWidget);
      await t.tap(find.text('Arms'));
      await t.pumpAndSettle();
      expect(find.text('1 custom'), findsWidgets);
      await t.tap(find.text('Biceps'));
      await t.pumpAndSettle();
      expect(find.text('Cable Curl Thing'), findsOneWidget);
      expect(find.text('1 exercise'), findsOneWidget);
      // A sibling muscle with none custom.
      await t.tap(
        find.byType(BackBar).first.evaluate().isEmpty
            ? find.byType(IconButton).first
            : find.descendant(
                of: find.byType(BackBar),
                matching: find.byType(IconButton),
              ),
      );
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Triceps'));
      await t.pumpAndSettle();
      await t.tap(find.text('Triceps'));
      await t.pumpAndSettle();
      expect(find.text('No custom triceps exercises.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  group('retagging a library entry', () {
    Future<void> openHammer(WidgetTester t) async {
      await t.enterText(find.byType(TextField), 'hammer curls');
      await t.pumpAndSettle();
    }

    testWidgets('then reopening: one row, yours, with the muscles', (t) async {
      final repo = await _pump(t, empty);
      await openHammer(t);
      expect(
        find.byKey(const ValueKey('exercise-library:Hammer_Curls')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const ValueKey('exercise-library:Hammer_Curls')));
      await t.pumpAndSettle();
      await _tagTriceps(t);
      final row = repo.exercises.singleWhere((e) => e.name == 'Hammer Curls');
      expect(row.catalogId, 'Hammer_Curls');
      expect(
        find.byKey(const ValueKey('exercise-library:Hammer_Curls')),
        findsNothing,
      );
      expect(find.byKey(ValueKey('exercise-${row.id}')), findsOneWidget);
      expect(find.textContaining('your muscles'), findsWidgets);
      // The header count stays at the library's size.
      await t.enterText(find.byType(TextField), '');
      await t.pumpAndSettle();
      expect(find.text('${_real.all.length} exercises'), findsOneWidget);
      // Reopen: it's a normal linked row now, so a second save is an update.
      await openHammer(t);
      await t.tap(find.byKey(ValueKey('exercise-${row.id}')));
      await t.pumpAndSettle();
      expect(find.text('Library match'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('the picker reuses that row, not a second one', (t) async {
      final repo = await _pump(t, empty);
      await openHammer(t);
      await t.tap(find.byKey(const ValueKey('exercise-library:Hammer_Curls')));
      await t.pumpAndSettle();
      await _tagTriceps(t);
      final row = repo.exercises.single;
      final log = FitnessLog(
        exercises: [...repo.exercises],
        sessions: const [],
      );
      Exercise? picked;
      await _pump(
        t,
        log,
        screen: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await pickExercise(
                context,
                log: log,
                catalog: _real,
                workoutName: 'Arms',
                skip: const {},
                now: _now,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'hammer curls');
      await t.pumpAndSettle();
      expect(find.text('Hammer Curls'), findsOneWidget);
      await t.tap(find.text('Hammer Curls'));
      await t.pumpAndSettle();
      expect(picked?.id, row.id);
      expect(picked?.muscles, row.muscles);
    });

    testWidgets('the name is already one of your custom exercises', (t) async {
      const log = FitnessLog(
        exercises: [
          Exercise(
            id: 'c',
            name: 'hammer curls',
            custom: true,
            muscles: ['biceps'],
          ),
        ],
        sessions: [],
      );
      await _pump(t, log);
      await openHammer(t);
      // Their own stands in for the library entry: listed once, not twice.
      expect(find.byKey(const ValueKey('exercise-c')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('exercise-library:Hammer_Curls')),
        findsNothing,
      );
      expect(t.takeException(), isNull);
    });

    testWidgets('offline: says so, the row stays unused', (t) async {
      final repo = await _pump(t, empty);
      await openHammer(t);
      await t.tap(find.byKey(const ValueKey('exercise-library:Hammer_Curls')));
      await t.pumpAndSettle();
      repo.failWith = 'No connection. Check your internet and try again.';
      await _tagTriceps(t);
      expect(find.text(repo.failWith!), findsOneWidget);
      expect(repo.exercises, isEmpty);
      expect(
        find.byKey(const ValueKey('exercise-library:Hammer_Curls')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });
  });
}
