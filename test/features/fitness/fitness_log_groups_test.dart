import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/fitness/domain/catalog.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';

import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

const pulldown = Exercise(
  id: 'pd',
  name: 'Wide-Grip Lat Pulldown',
  catalogId: 'Wide-Grip_Lat_Pulldown',
);
const benchPress = Exercise(
  id: 'bp',
  name: 'Barbell Bench Press - Medium Grip',
  catalogId: 'Barbell_Bench_Press_-_Medium_Grip',
);
// The library says middle back; the user corrected it.
const mixedChin = Exercise(
  id: 'mgc',
  name: 'Mixed Grip Chin',
  catalogId: 'Mixed_Grip_Chin',
  muscles: ['lats', 'middle back', 'biceps'],
);
const chinUp = Exercise(id: 'chin', name: 'Chin-Up', catalogId: 'Chin-Up');
const pendulum = Exercise(
  id: 'pend',
  name: 'Pendulum squat',
  muscles: ['quadriceps'],
  custom: true,
);
const mystery = Exercise(id: 'mys', name: 'Sled thing', custom: true);
const oldRow = Exercise(id: 'old', name: 'Machine row');
const aaa = Exercise(id: 'aaa', name: 'Arm thing');
const zzz = Exercise(id: 'zzz', name: 'Zottman curl');

Workout workout(
  String id,
  String name,
  DateTime at,
  List<ExerciseSets> exercises,
) => Workout(
  id: id,
  name: name,
  startedAt: at,
  finishedAt: at.add(const Duration(hours: 1)),
  exercises: exercises,
);

ExerciseSets sets(String exerciseId, int n, double weight, int reps) =>
    ExerciseSets(
      exerciseId: exerciseId,
      sets: [for (var i = 0; i < n; i++) set('$exerciseId-$i', weight, reps)],
    );

final monday = DateTime(2026, 12, 7);
final now = DateTime(2026, 12, 9, 20);

FitnessLog log() => FitnessLog(
  exercises: const [
    pulldown,
    benchPress,
    mixedChin,
    chinUp,
    pendulum,
    mystery,
    oldRow,
    aaa,
    zzz,
  ],
  sessions: [
    workout('w2', 'Push', DateTime(2026, 12, 9, 18), [
      sets('bp', 3, 185, 5),
      sets('pend', 2, 90, 10),
    ]),
    workout('w1', 'Back and biceps', DateTime(2026, 12, 8, 18), [
      sets('pd', 3, 100, 10),
      sets('mgc', 2, 50, 8),
      sets('chin', 2, 0, 10),
      sets('mys', 1, 40, 10),
    ]),
    workout('w0', 'Back and biceps', DateTime(2026, 11, 30, 18), [
      sets('pd', 2, 90, 10),
      sets('old', 1, 120, 10),
    ]),
  ],
);

void main() {
  test('primaryMuscles: the user\'s own win over the library\'s', () {
    final l = log();
    expect(l.primaryMuscles(pulldown, fakeCatalog), [Muscle.lats]);
    expect(l.primaryMuscles(mixedChin, fakeCatalog), [
      Muscle.lats,
      Muscle.middleBack,
      Muscle.biceps,
    ]);
    expect(l.primaryMuscles(mystery, fakeCatalog), isEmpty);
    expect(l.primaryMuscles(oldRow, fakeCatalog), isEmpty);
    // A link the library no longer has reads as untagged.
    expect(
      l.primaryMuscles(
        const Exercise(id: 'x', name: 'X', catalogId: 'Gone_From_Library'),
        fakeCatalog,
      ),
      isEmpty,
    );
  });

  group('suggestedGroups', () {
    test('a past workout with the name wins over its words', () {
      // "Push" would read as chest, shoulders, arms.
      expect(log().suggestedGroups('push ', fakeCatalog), [
        BodyGroup.chest,
        BodyGroup.legs,
      ]);
      expect(log().suggestedGroups('Back and biceps', fakeCatalog), [
        BodyGroup.back,
        BodyGroup.arms,
      ]);
    });

    test('a new name falls back to its words, else nothing', () {
      expect(log().suggestedGroups('Pull', fakeCatalog), [
        BodyGroup.back,
        BodyGroup.arms,
      ]);
      expect(log().suggestedGroups('Friday', fakeCatalog), isEmpty);
    });
  });

  test('unmatched: neither linked nor custom, most sets first, then A–Z', () {
    expect([for (final e in log().unmatched) e.id], ['old', 'aaa', 'zzz']);
  });

  test('lastDone: the latest workout with sets of it', () {
    expect(log().lastDone('pd'), DateTime(2026, 12, 8, 18));
    expect(log().lastDone('aaa'), isNull);
  });

  test('mergeTarget: the exercise a link would merge with', () {
    final l = log();
    expect(
      l.mergeTarget('old', 'Wide-Grip_Lat_Pulldown', 'Wide-Grip Lat Pulldown'),
      same(pulldown),
    );
    expect(
      l.mergeTarget('old', 'Seated_Cable_Rows', 'Seated Cable Rows'),
      isNull,
    );
    expect(l.mergeTarget('aaa', 'Hammer_Curls', 'machine row')?.id, 'old');
  });

  test('Exercise.fromJson reads what phones cached before the library', () {
    final old = Exercise.fromJson({'id': 'e', 'name': 'Bench'});
    expect(old.catalogId, isNull);
    expect(old.muscles, isEmpty);
    expect(old.custom, false);
    final back = Exercise.fromJson(mixedChin.toJson());
    expect(back.catalogId, 'Mixed_Grip_Chin');
    expect(back.muscles, mixedChin.muscles);
    expect(Exercise.fromJson(pendulum.toJson()).custom, true);
  });
}
