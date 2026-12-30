import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/fitness/domain/active_workout.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';

import '../../fake_fitness.dart';

void main() {
  final now = DateTime(2026, 11, 16, 18, 10);
  ActiveWorkout chest() => ActiveWorkout.repeat(
    sampleLog().lastNamed('Chest day')!,
    sampleLog(),
    now,
  );

  group('formatWeight', () {
    test('drops a trailing .0 and keeps halves and quarters', () {
      expect(formatWeight(185), '185');
      expect(formatWeight(72.5), '72.5');
      expect(formatWeight(187.25), '187.25');
      expect(formatWeight(0), '0');
    });

    test('groups thousands', () {
      expect(formatWeight(1002.5), '1,002.5');
      expect(formatWeight(99999), '99,999');
    });
  });

  test('notesLine says which number is the weight and which the reps', () {
    expect(
      notesLine([set('a', 72.5, 12), set('b', 72.5, 11)]),
      '72.5 lbs × 12, 11 reps',
    );
    expect(
      notesLine([set('a', 185, 12), set('b', 187.5, 10)]),
      '185 lbs × 12 · 187.5 lbs × 10',
    );
    expect(notesLine([set('a', 0, 12)]), 'Body weight × 12 reps');
    expect(notesLine(const []), '');
  });

  test('sets at the same weight share a line, so a changed weight is one line each', () {
    final sets = [
      set('a', 120, 12),
      set('b', 130, 10),
      set('c', 130, 10),
      set('d', 132.5, 8),
    ];
    expect(compactLine(sets), '120 × 12 · 130 × 10, 10 · 132.5 × 8');
    expect(notesLine(sets), '120 lbs × 12 · 130 lbs × 10, 10 · 132.5 lbs × 8');
    expect(
      compactLine([set('a', 0, 10), set('b', 0, 8)]),
      'Body weight × 10, 8',
    );
    expect(compactLine(const []), '');
  });

  group('FitnessLog', () {
    final log = sampleLog();

    test('lastNamed finds the newest workout by name, any case', () {
      expect(log.lastNamed(' chest DAY ')?.id, 'w2');
      expect(log.lastNamed('Legs'), isNull);
    });

    test('pastByName keeps the newest of each name', () {
      expect(log.pastByName().map((w) => w.id), ['w3', 'w2']);
    });

    test('trainedDays, timeIn and daysPerWeek count the calendar', () {
      final nov = DateTime(2026, 11);
      expect(log.trainedDays(nov), {9, 12, 14});
      expect(log.timeIn(nov), const Duration(hours: 3));
      expect(log.trainedDays(DateTime(2026, 10)), isEmpty);
      // Tue Nov 17: this week (from Mon 16) is empty; Nov 9–15 had three.
      final weeks = log.daysPerWeek(DateTime(2026, 11, 17, 9));
      expect(weeks, hasLength(12));
      expect(weeks.sublist(10), [3, 0]);
      expect(weeks.take(10).every((n) => n == 0), isTrue);
    });

    test('bestSet picks the heaviest, most reps on a tie', () {
      final best = bestSet([
        set('a', 140, 10),
        set('b', 145, 6),
        set('c', 145, 8),
      ]);
      expect((best.weight, best.reps), (145.0, 8));
    });

    test(
      'historyOf lists the latest sessions of an exercise, newest first',
      () {
        final h = log.historyOf('bench');
        expect(h.map((s) => s.date.day), [12, 9]);
        expect(h.first.sets.map((s) => s.reps), [12, 12, 12]);
        expect(log.historyOf('bench', limit: 1), hasLength(1));
      },
    );

    test('withoutExercise drops its sets and workouts left empty', () {
      expect(log.usage('bench'), (workouts: 2, sets: 6));
      final out = log.withoutExercise('bench');
      expect(out.exercise('bench'), isNull);
      expect(out.sessions.map((s) => s.id), ['w3', 'w2']);
      expect(out.session('w2')!.exercises.single.exerciseId, 'incline');
      expect(out.usage('bench'), (workouts: 0, sets: 0));
    });

    test('named ignores case and edge spaces', () {
      expect(log.named('  bench PRESS ')?.id, 'bench');
      expect(log.named('Squat'), isNull);
    });

    test('round-trips through JSON', () {
      final back = FitnessLog.fromJson(
        (jsonDecode(jsonEncode(log.toJson())) as Map).cast(),
      );
      expect(back.sessions.map((s) => s.id), log.sessions.map((s) => s.id));
      expect(back.historyOf('bench').first.sets.first.weight, 185);
    });
  });

  group('ActiveWorkout', () {
    test('the last set time survives a save, edits and deletes', () {
      final at = DateTime(2026, 11, 16, 19, 12);
      final w = chest()
          .logSet(at)
          .replaceSet(0)
          .deleteSet(0)
          .goTo(1)
          .setWeight(50);
      expect(w.lastSetAt, at);
      final back = ActiveWorkout.fromJson(
        (jsonDecode(jsonEncode(w.toJson())) as Map).cast(),
      );
      expect(back.lastSetAt, at);
    });

    test('a workout saved without a last set time still loads', () {
      final json = chest().logSet().toJson();
      expect(json, isNot(contains('last_set_at')));
      expect(ActiveWorkout.fromJson(json).lastSetAt, isNull);
    });

    test(
      'repeat brings the past exercises, no sets, numbers from last time',
      () {
        final w = chest();
        expect(w.items.map((i) => i.exercise.name), [
          'Incline press',
          'Bench press',
        ]);
        expect(w.items[0].weight, 72.5);
        expect(w.items[0].reps, 11);
        expect(w.items[1].weight, 185);
        expect(w.items.every((i) => i.sets.isEmpty), isTrue);
      },
    );

    test('a fresh workout starts empty and named', () {
      final w = ActiveWorkout.fresh('  Legs ', now);
      expect(w.name, 'Legs');
      expect(w.items, isEmpty);
      expect(w.current, isNull);
      expect(w.logSet().items, isEmpty);
    });

    test('logging copies the ready numbers, steps adjust them', () {
      var w = chest();
      w = w.logSet().stepWeight(2.5).stepReps(-2).logSet();
      expect(w.items[0].sets.map((s) => (s.weight, s.reps)), [
        (72.5, 11),
        (75.0, 9),
      ]);
      expect(w.setCount, 2);
    });

    test('weight and reps stay in range', () {
      var w = chest();
      w = w.setWeight(-10).stepReps(-100);
      expect(w.current!.weight, 0);
      expect(w.current!.reps, 0);
      w = w.setWeight(1e9).stepReps(5000);
      expect(w.current!.weight, ActiveWorkout.maxWeight);
      expect(w.current!.reps, ActiveWorkout.maxReps);
    });

    test('a picked set can be changed or deleted', () {
      var w = chest();
      w = w.logSet().logSet();
      final first = w.items[0].sets[0].id;
      w = w.pickSet(0).setWeight(80).replaceSet(0);
      expect(w.items[0].sets[0].id, first);
      expect(w.items[0].sets[0].weight, 80);
      w = w.deleteSet(0);
      expect(w.items[0].sets.single.weight, 72.5);
    });

    test('add moves to the new exercise; remove keeps the one on screen', () {
      var w = chest();
      w = w.add(delts, sampleLog());
      expect(w.index, 2);
      expect(w.current!.weight, 25);
      w = w.remove(0);
      expect(w.current!.exercise.id, 'delts');
      expect(w.index, 1);
      w = w.remove(1);
      expect(w.current!.exercise.id, 'bench');
    });

    test('move reorders, keeping the sets and the exercise on screen', () {
      var w = chest().logSet().add(delts, sampleLog()).goTo(0);
      w = w.move(2, 0);
      expect(w.items.map((i) => i.exercise.id), ['delts', 'incline', 'bench']);
      expect(w.current!.exercise.id, 'incline');
      expect(w.current!.sets, hasLength(1));
      w = w.move(0, 2);
      expect(w.items.map((i) => i.exercise.id), ['incline', 'bench', 'delts']);
      expect(w.index, 0);
    });

    test('swap replaces the exercise and starts it fresh', () {
      var w = chest().logSet();
      w = w.swap(0, delts, sampleLog());
      expect(w.items[0].exercise.id, 'delts');
      expect(w.items[0].sets, isEmpty);
    });

    test('finish leaves out exercises with no sets', () {
      final w = chest().goTo(1).logSet();
      final done = w.finish(now.add(const Duration(minutes: 50)));
      expect(done.exercises.map((e) => e.exerciseId), ['bench']);
      expect(done.name, 'Chest day');
      expect(done.id, w.id);
    });

    test('round-trips through JSON so it survives the app closing', () {
      final w = chest().logSet().goTo(1);
      final back = ActiveWorkout.fromJson(
        (jsonDecode(jsonEncode(w.toJson())) as Map).cast(),
      );
      expect(back.id, w.id);
      expect(back.name, 'Chest day');
      expect(back.index, 1);
      expect(back.items[0].sets.single.weight, 72.5);
      expect(back.startedAt, now);
    });

    test('one saved before workouts had names is not restored', () {
      expect(
        () => ActiveWorkout.fromJson({
          'id': 'old',
          'day_type': 'push',
          'started_at': now.toUtc().toIso8601String(),
          'items': <Object?>[],
        }),
        throwsA(anything),
      );
    });
  });

  test('newId makes v4 UUIDs', () {
    final id = newId();
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(id),
      isTrue,
    );
    expect(newId(), isNot(id));
  });
}
