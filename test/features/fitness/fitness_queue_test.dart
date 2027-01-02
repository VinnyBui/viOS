import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/domain/fitness_repository.dart';

import '../../fake_fitness.dart';

/// A repository whose uploads can be held mid-flight, or rejected for good.
class _Repo extends FakeFitnessRepository {
  _Repo(super.log);

  Completer<void>? gate;

  /// Workout ids the server refuses outright, like a constraint violation.
  final rejected = <String>{};

  /// The next upload reaches the server, but the connection drops before the
  /// answer gets back.
  var loseAnswer = false;

  @override
  Future<void> save(Workout session, List<Exercise> exercises) async {
    if (gate case final g?) await g.future;
    if (rejected.contains(session.id)) {
      throw const FitnessFailure(
        "Couldn't upload the workout. It's saved on this phone.",
        permanent: true,
      );
    }
    // Like save_workout: a new exercise is filed under one of the same name.
    var filed = session;
    final fresh = <Exercise>[];
    for (final e in exercises) {
      final same = this.exercises
          .where((x) => nameKey(x.name) == nameKey(e.name))
          .firstOrNull;
      if (same == null) {
        fresh.add(e);
      } else {
        filed = filed.withExerciseId(e.id, same.id);
      }
    }
    await super.save(filed, fresh);
    if (loseAnswer) {
      loseAnswer = false;
      failWith = _offline;
      throw const FitnessFailure(_offline);
    }
  }
}

const _offline = 'No connection. Check your internet and try again.';
const _curl = Exercise(id: 'curl', name: 'Curl');

Workout _workout(
  String id,
  String name,
  int day, {
  String exercise = 'bench',
}) => Workout(
  id: id,
  name: name,
  startedAt: DateTime(2026, 11, day, 18),
  finishedAt: DateTime(2026, 11, day, 19),
  exercises: [
    ExerciseSets(exerciseId: exercise, sets: [set('$id-a', 100, 10)]),
  ],
);

void main() {
  late _Repo repo;
  late MemoryFitnessStore store;

  ProviderContainer make({String? user = 'owner'}) {
    final c = ProviderContainer(
      overrides: [
        fitnessRepositoryProvider.overrideWithValue(repo),
        fitnessStoreProvider.overrideWithValue(store),
        fitnessUserIdProvider.overrideWithValue(user),
        fitnessClockProvider.overrideWithValue(
          () => DateTime(2026, 11, 16, 19),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    repo = _Repo(sampleLog());
    store = MemoryFitnessStore();
  });

  group('one phone, more than one person', () {
    test("a second user never sees or uploads the first user's data", () async {
      final owner = make();
      final log = await owner.read(fitnessLogProvider.future);
      repo.failWith = 'No connection. Check your internet and try again.';
      owner.read(workoutProvider.notifier)
        ..startFresh('Legs')
        ..change((w) => w.add(bench, log).logSet());
      await owner.read(workoutProvider.notifier).finish();
      await owner.read(fitnessLogProvider.future);
      owner.read(workoutProvider.notifier).startFresh('Unfinished');
      expect(owner.read(pendingUploadsProvider), 1);

      repo.failWith = null;
      final saves = repo.saves;
      final sibling = make(user: 'sibling');
      await sibling.read(fitnessLogProvider.future);
      expect(sibling.read(pendingUploadsProvider), 0);
      expect(sibling.read(workoutProvider), isNull);
      expect(repo.saves, saves, reason: "the owner's workout is not uploaded");

      // The owner's data is still theirs.
      final back = make();
      expect(back.read(workoutProvider)?.name, 'Unfinished');
      await back.read(fitnessLogProvider.future);
      expect(repo.saves, saves + 1);
    });

    test(
      'data kept before it was filed by user goes to the first user in',
      () async {
        store.values['fitness.pending'] = '[]';
        store.values['fitness.active'] =
            '{"name":"Old","startedAt":"2026-11-16T18:00:00.000"}';
        final first = make();
        first.read(workoutProvider);
        expect(store.values.containsKey('fitness.active'), isFalse);
        expect(store.values.containsKey('fitness.pending'), isFalse);

        final second = make(user: 'sibling');
        expect(second.read(workoutProvider), isNull);
      },
    );
  });

  group('the upload queue', () {
    test('a workout saved while another uploads is not lost', () async {
      final c = make();
      await c.read(fitnessLogProvider.future);
      repo.gate = Completer<void>();
      await c.read(fitnessLogProvider.notifier).finished(
        _workout('a', 'Alpha', 1),
        const [bench],
      );
      // The upload of A is now waiting on the gate. Save B meanwhile.
      await Future<void>.delayed(Duration.zero);
      await c.read(fitnessLogProvider.notifier).finished(
        _workout('b', 'Beta', 2),
        const [bench],
      );
      repo.gate!.complete();
      repo.gate = null;
      final log = await c.read(fitnessLogProvider.future);

      expect(
        repo.workouts.map((w) => w.id),
        containsAll(['a', 'b']),
        reason: 'both reach the server',
      );
      expect(log.sessions.map((w) => w.id), containsAll(['a', 'b']));
      expect(c.read(pendingUploadsProvider), 0);
    });

    test(
      'a workout the server refuses does not block the ones after it',
      () async {
        repo.rejected.add('bad');
        final c = make();
        await c.read(fitnessLogProvider.future);
        final notifier = c.read(fitnessLogProvider.notifier);
        repo.failWith = 'No connection. Check your internet and try again.';
        await notifier.finished(_workout('bad', 'Bad', 1), const [bench]);
        await notifier.finished(_workout('good', 'Good', 2), const [bench]);
        expect(c.read(pendingUploadsProvider), 2);

        repo.failWith = null;
        final again = make();
        final log = await again.read(fitnessLogProvider.future);

        expect(repo.workouts.map((w) => w.id), contains('good'));
        expect(repo.workouts.map((w) => w.id), isNot(contains('bad')));
        expect(again.read(stuckUploadsProvider), 1);
        expect(again.read(pendingUploadsProvider), 0);
        expect(
          log.sessions.map((w) => w.id),
          contains('bad'),
          reason: 'it stays visible, kept on the phone',
        );
      },
    );

    test('being offline still stops the queue where it is', () async {
      final c = make();
      await c.read(fitnessLogProvider.future);
      final notifier = c.read(fitnessLogProvider.notifier);
      repo.failWith = 'No connection. Check your internet and try again.';
      await notifier.finished(_workout('a', 'Alpha', 1), const [bench]);
      await notifier.finished(_workout('b', 'Beta', 2), const [bench]);
      await c.read(fitnessLogProvider.future);

      expect(c.read(pendingUploadsProvider), 2);
      expect(c.read(stuckUploadsProvider), 0);
    });
  });

  group('deleted after an upload whose answer was lost', () {
    Future<FitnessLog> read(ProviderContainer c) =>
        c.read(fitnessLogProvider.future);

    Iterable<String> ids(Iterable<Workout> workouts) =>
        workouts.map((w) => w.id);

    /// Finishes workout `a`, which reaches the server but stays queued.
    Future<ProviderContainer> lose({Exercise exercise = bench}) async {
      final c = make();
      await read(c);
      repo.loseAnswer = true;
      await c.read(fitnessLogProvider.notifier).finished(
        _workout('a', 'Alpha', 1, exercise: exercise.id),
        [exercise],
      );
      await read(c);
      expect(ids(repo.workouts), contains('a'));
      expect(c.read(pendingUploadsProvider), 1);
      return c;
    }

    test('a deleted workout does not come back', () async {
      final c = await lose();
      repo.failWith = null;
      await c.read(fitnessLogProvider.notifier).delete('a');
      await read(c);

      expect(ids((await read(make())).sessions), isNot(contains('a')));
      expect(ids(repo.workouts), isNot(contains('a')));
    });

    test('deleted offline, it leaves the server once back online', () async {
      final c = await lose();
      await c.read(fitnessLogProvider.notifier).delete('a');
      expect(ids((await read(c)).sessions), isNot(contains('a')));
      expect(ids((await read(make())).sessions), isNot(contains('a')));
      expect(ids(repo.workouts), contains('a'));

      repo.failWith = null;
      expect(ids((await read(make())).sessions), isNot(contains('a')));
      expect(ids(repo.workouts), isNot(contains('a')));
    });

    test('an upload landing after the delete is deleted too', () async {
      final c = make();
      await read(c);
      repo.failWith = _offline;
      final late = _workout('a', 'Alpha', 1);
      await c.read(fitnessLogProvider.notifier).finished(late, const [bench]);
      await read(c);
      repo.failWith = null;
      await c.read(fitnessLogProvider.notifier).delete('a');
      await read(c);
      await repo.save(late, const [bench]);

      expect(ids((await read(make())).sessions), isNot(contains('a')));
      expect(ids(repo.workouts), isNot(contains('a')));
    });

    test('a deleted exercise does not come back, nor its workout', () async {
      final c = await lose(exercise: _curl);
      await c.read(fitnessLogProvider.notifier).deleteExercise('curl');
      await read(c);
      repo.failWith = null;

      final log = await read(make());
      expect(log.exercise('curl'), isNull);
      expect(ids(log.sessions), isNot(contains('a')));
      expect(repo.exercises.map((e) => e.id), isNot(contains('curl')));
      expect(ids(repo.workouts), isNot(contains('a')));
    });

    test('a new exercise of the same name keeps its sets', () async {
      final c = await lose(exercise: _curl);
      final notifier = c.read(fitnessLogProvider.notifier);
      await notifier.deleteExercise('curl');
      await read(c);
      await notifier.finished(
        _workout('b', 'Beta', 2, exercise: 'curl2'),
        const [Exercise(id: 'curl2', name: 'Curl')],
      );
      await read(c);
      repo.failWith = null;

      await read(make());
      final log = await read(make());
      expect(log.session('b')?.exercises.single.exerciseId, 'curl2');
      expect(ids(repo.workouts), contains('b'));
      expect(ids(repo.workouts), isNot(contains('a')));
    });

    test('an open workout holding the deleted exercise is kept', () async {
      final c = await lose(exercise: _curl);
      final workout = c.read(workoutProvider.notifier)..startFresh('Arms');
      final before = await read(c);
      workout.change((w) => w.add(_curl, before).logSet());
      final open = c.read(workoutProvider)!.id;
      await c.read(fitnessLogProvider.notifier).deleteExercise('curl');
      await read(c);
      await workout.finish();
      await read(c);
      repo.failWith = null;

      await read(make());
      expect(ids((await read(make())).sessions), contains(open));
      expect(ids(repo.workouts), contains(open));
      expect(ids(repo.workouts), isNot(contains('a')));
    });
  });
}
