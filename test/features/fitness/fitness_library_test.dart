import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/active_workout.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/domain/fitness_repository.dart';

import '../../fake_fitness.dart';

const latPulldown = Exercise(id: 'lp', name: 'Lat pulldown');
const wideGrip = Exercise(
  id: 'wg',
  name: 'Wide-Grip Lat Pulldown',
  catalogId: 'Wide-Grip_Lat_Pulldown',
  muscles: ['lats'],
);
const row = Exercise(id: 'row', name: 'Machine row');

Workout _workout(String id, DateTime at, List<ExerciseSets> exercises) =>
    Workout(
      id: id,
      name: 'Back',
      startedAt: at,
      finishedAt: at.add(const Duration(hours: 1)),
      exercises: exercises,
    );

/// "Lat pulldown" and the linked "Wide-Grip Lat Pulldown" were both done on
/// the 8th, with a row between them.
FitnessLog _log() => FitnessLog(
  exercises: const [latPulldown, wideGrip, row],
  sessions: [
    _workout('w2', DateTime(2026, 12, 8, 18), [
      ExerciseSets(
        exerciseId: 'lp',
        sets: [set('a', 100, 10), set('b', 100, 9)],
      ),
      ExerciseSets(exerciseId: 'row', sets: [set('c', 120, 10)]),
      ExerciseSets(exerciseId: 'wg', sets: [set('d', 110, 8)]),
    ]),
    _workout('w1', DateTime(2026, 12, 1, 18), [
      ExerciseSets(exerciseId: 'lp', sets: [set('e', 95, 10)]),
    ]),
  ],
);

void main() {
  late FakeFitnessRepository repo;
  late MemoryFitnessStore store;

  ProviderContainer make() {
    final c = ProviderContainer(
      overrides: [
        fitnessRepositoryProvider.overrideWithValue(repo),
        fitnessStoreProvider.overrideWithValue(store),
        fitnessUserIdProvider.overrideWithValue('owner'),
        fitnessClockProvider.overrideWithValue(() => DateTime(2026, 12, 9, 19)),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    repo = FakeFitnessRepository(_log());
    store = MemoryFitnessStore();
  });

  test('link without a clash renames and links in place', () async {
    final c = make();
    await c.read(fitnessLogProvider.future);
    final kept = await c
        .read(fitnessLogProvider.notifier)
        .link('row', 'Seated_Cable_Rows', 'Seated Cable Rows');
    expect(kept, 'row');
    final log = await c.read(fitnessLogProvider.future);
    final e = log.exercise('row')!;
    expect(e.name, 'Seated Cable Rows');
    expect(e.catalogId, 'Seated_Cable_Rows');
    expect(log.usage('row').sets, 1);
    expect(log.unmatched.map((e) => e.id), ['lp']);
  });

  test('link merges into the linked one and remaps the open workout', () async {
    final c = make();
    final before = await c.read(fitnessLogProvider.future);
    final workout = c.read(workoutProvider.notifier)
      ..startFresh('Back')
      ..change((w) => w.add(latPulldown, before).logSet());

    final kept = await c
        .read(fitnessLogProvider.notifier)
        .link('lp', 'Wide-Grip_Lat_Pulldown', 'Wide-Grip Lat Pulldown');
    expect(kept, 'wg');

    final log = await c.read(fitnessLogProvider.future);
    expect(log.exercise('lp'), isNull);
    expect(log.exercise('wg')!.muscles, ['lats']);
    // The merged exercise takes the earlier slot; its sets keep their order.
    final w2 = log.session('w2')!;
    expect(w2.exercises.map((e) => e.exerciseId), ['wg', 'row']);
    expect(w2.exercises.first.sets.map((s) => s.id), ['a', 'b', 'd']);
    expect(log.usage('wg'), (workouts: 2, sets: 4));

    final open = c.read(workoutProvider)!;
    expect(open.items.single.exercise.id, 'wg');
    expect(open.items.single.exercise.name, 'Wide-Grip Lat Pulldown');
    expect(open.items.single.sets, hasLength(1));
    // Finishing uploads the kept id, so the deleted one doesn't come back.
    await workout.finish();
    await c.read(fitnessLogProvider.future);
    expect(repo.exercises.map((e) => e.id), isNot(contains('lp')));
  });

  test('linking waits for workouts still on the phone', () async {
    final c = make();
    final before = await c.read(fitnessLogProvider.future);
    repo.failWith = 'No connection. Check your internet and try again.';
    c.read(workoutProvider.notifier)
      ..startFresh('Back')
      ..change((w) => w.add(row, before).logSet());
    await c.read(workoutProvider.notifier).finish();

    final notifier = c.read(fitnessLogProvider.notifier);
    await expectLater(
      notifier.link('lp', 'Wide-Grip_Lat_Pulldown', 'Wide-Grip Lat Pulldown'),
      throwsA(
        isA<FitnessFailure>().having(
          (f) => f.message,
          'message',
          "Can't save while offline. Your last workout hasn't uploaded yet.",
        ),
      ),
    );
    await expectLater(
      notifier.markCustom('lp', const []),
      throwsA(isA<FitnessFailure>()),
    );
    expect(repo.links, 0);
    expect(repo.exercises.firstWhere((e) => e.id == 'lp').custom, false);

    // Back online, the workout goes first and then the link.
    repo.failWith = null;
    await notifier.link('row', 'Seated_Cable_Rows', 'Seated Cable Rows');
    expect(repo.saves, 1);
    expect(repo.links, 1);
  });

  test('markCustom takes it off the to-do list with its tags', () async {
    final c = make();
    await c.read(fitnessLogProvider.future);
    await c.read(fitnessLogProvider.notifier).markCustom('lp', const ['lats']);
    final log = await c.read(fitnessLogProvider.future);
    expect(log.unmatched.map((e) => e.id), ['row']);
    final e = log.exercise('lp')!;
    expect(e.custom, true);
    expect(e.catalogId, isNull);
    expect(e.muscles, ['lats']);
  });

  test('markCustom unlinks, and setMuscles corrects a linked one', () async {
    final c = make();
    await c.read(fitnessLogProvider.future);
    final notifier = c.read(fitnessLogProvider.notifier);
    await notifier.setMuscles('wg', const ['lats', 'biceps']);
    var log = await c.read(fitnessLogProvider.future);
    expect(log.exercise('wg')!.muscles, ['lats', 'biceps']);
    expect(log.exercise('wg')!.catalogId, 'Wide-Grip_Lat_Pulldown');

    await notifier.markCustom('wg', const []);
    log = await c.read(fitnessLogProvider.future);
    expect(log.exercise('wg')!.catalogId, isNull);
    expect(log.exercise('wg')!.custom, true);
  });

  group('ActiveWorkout.remap', () {
    ActiveWorkout open(int index) => ActiveWorkout(
      id: 'x',
      name: 'Back',
      startedAt: DateTime(2026, 12, 9),
      index: index,
      items: [
        for (final (e, n) in [(latPulldown, 2), (row, 1), (wideGrip, 1)])
          WorkoutItem(
            exercise: e,
            sets: [for (var i = 0; i < n; i++) set('${e.id}$i', 100, 10)],
            weight: 100,
            reps: 10,
          ),
      ],
    );

    test('merges into the earlier place, sets in the order logged', () {
      final w = open(2).remap('lp', 'wg');
      expect(w.items.map((i) => i.exercise.id), ['wg', 'row']);
      expect(w.items.first.sets.map((s) => s.id), ['lp0', 'lp1', 'wg0']);
      // The merged exercise was on screen and still is.
      expect(w.index, 0);
    });

    test('keeps the exercise on screen when another one moves', () {
      expect(open(1).remap('lp', 'wg').current!.exercise.id, 'row');
      expect(open(1).remap('nope', 'wg').items, hasLength(3));
    });

    test('renames in place when only one is there', () {
      final w = open(0).remap('row', 'r2');
      expect(w.items.map((i) => i.exercise.id), ['lp', 'r2', 'wg']);
    });
  });

  test('Workout.withExerciseId merges into the earlier slot', () {
    final w = _log().session('w2')!.withExerciseId('wg', 'lp');
    expect(w.exercises.map((e) => e.exerciseId), ['lp', 'row']);
    expect(w.exercises.first.sets.map((s) => s.id), ['a', 'b', 'd']);
  });
}
