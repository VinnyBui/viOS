import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/fitness/domain/active_workout.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';

import '../../fake_fitness.dart';

void main() {
  final now = DateTime(2026, 11, 16, 18, 10);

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

  test('notesLine reads like the notes app', () {
    expect(notesLine([set('a', 72.5, 12), set('b', 72.5, 11)]), '72.5 / 12 11');
    expect(
      notesLine([set('a', 185, 12), set('b', 187.5, 10)]),
      '185×12  187.5×10',
    );
    expect(notesLine(const []), '');
  });

  group('FitnessLog', () {
    final log = sampleLog();

    test('lastOf finds the newest workout of a day type', () {
      expect(log.lastOf(DayType.push)?.id, 'w2');
      expect(log.lastOf(DayType.legs), isNull);
    });

    test('historyOf lists the latest sessions of an exercise, newest first', () {
      final h = log.historyOf('bench');
      expect(h.map((s) => s.date.day), [12, 9]);
      expect(h.first.sets.map((s) => s.reps), [12, 12, 12]);
      expect(log.historyOf('bench', limit: 1), hasLength(1));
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
    test(
      'starts with the last workout of the type, numbers from last time',
      () {
        final w = ActiveWorkout.start(DayType.push, sampleLog(), now);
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

    test('a day type never done starts empty', () {
      final w = ActiveWorkout.start(DayType.legs, sampleLog(), now);
      expect(w.items, isEmpty);
      expect(w.current, isNull);
      expect(w.logSet().items, isEmpty);
    });

    test('logging copies the ready numbers, steps adjust them', () {
      var w = ActiveWorkout.start(DayType.push, sampleLog(), now);
      w = w.logSet().stepWeight(2.5).stepReps(-2).logSet();
      expect(w.items[0].sets.map((s) => (s.weight, s.reps)), [
        (72.5, 11),
        (75.0, 9),
      ]);
      expect(w.setCount, 2);
    });

    test('weight and reps stay in range', () {
      var w = ActiveWorkout.start(DayType.push, sampleLog(), now);
      w = w.setWeight(-10).stepReps(-100);
      expect(w.current!.weight, 0);
      expect(w.current!.reps, 0);
      w = w.setWeight(1e9).stepReps(5000);
      expect(w.current!.weight, ActiveWorkout.maxWeight);
      expect(w.current!.reps, ActiveWorkout.maxReps);
    });

    test('a picked set can be changed or deleted', () {
      var w = ActiveWorkout.start(DayType.push, sampleLog(), now);
      w = w.logSet().logSet();
      final first = w.items[0].sets[0].id;
      w = w.pickSet(0).setWeight(80).replaceSet(0);
      expect(w.items[0].sets[0].id, first);
      expect(w.items[0].sets[0].weight, 80);
      w = w.deleteSet(0);
      expect(w.items[0].sets.single.weight, 72.5);
    });

    test('add moves to the new exercise; remove keeps the one on screen', () {
      var w = ActiveWorkout.start(DayType.push, sampleLog(), now);
      w = w.add(delts, sampleLog());
      expect(w.index, 2);
      expect(w.current!.weight, 25);
      w = w.remove(0);
      expect(w.current!.exercise.id, 'delts');
      expect(w.index, 1);
      w = w.remove(1);
      expect(w.current!.exercise.id, 'bench');
    });

    test('swap replaces the exercise and starts it fresh', () {
      var w = ActiveWorkout.start(DayType.push, sampleLog(), now).logSet();
      w = w.swap(0, delts, sampleLog());
      expect(w.items[0].exercise.id, 'delts');
      expect(w.items[0].sets, isEmpty);
    });

    test('finish leaves out exercises with no sets', () {
      final w = ActiveWorkout.start(
        DayType.push,
        sampleLog(),
        now,
      ).goTo(1).logSet();
      final done = w.finish(now.add(const Duration(minutes: 50)));
      expect(done.exercises.map((e) => e.exerciseId), ['bench']);
      expect(done.dayType, DayType.push);
      expect(done.id, w.id);
    });

    test('round-trips through JSON so it survives the app closing', () {
      final w = ActiveWorkout.start(
        DayType.push,
        sampleLog(),
        now,
      ).logSet().goTo(1);
      final back = ActiveWorkout.fromJson(
        (jsonDecode(jsonEncode(w.toJson())) as Map).cast(),
      );
      expect(back.id, w.id);
      expect(back.index, 1);
      expect(back.items[0].sets.single.weight, 72.5);
      expect(back.startedAt, now);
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
