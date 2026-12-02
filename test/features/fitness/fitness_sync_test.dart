import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/domain/fitness_repository.dart';

import '../../fake_fitness.dart';

void main() {
  late FakeFitnessRepository repo;
  late MemoryFitnessStore store;

  ProviderContainer make() {
    final c = ProviderContainer(
      overrides: [
        fitnessRepositoryProvider.overrideWithValue(repo),
        fitnessStoreProvider.overrideWithValue(store),
        fitnessUserIdProvider.overrideWithValue('test-user'),
        fitnessClockProvider.overrideWithValue(
          () => DateTime(2026, 11, 16, 19),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    repo = FakeFitnessRepository(sampleLog());
    store = MemoryFitnessStore();
  });

  test('the workout in progress survives a restart', () async {
    final first = make();
    final log = await first.read(fitnessLogProvider.future);
    first.read(workoutProvider.notifier)
      ..repeat(log.lastNamed('Chest day')!, log)
      ..change((w) => w.logSet());

    final again = make();
    final w = again.read(workoutProvider);
    expect(w?.name, 'Chest day');
    expect(w?.setCount, 1);
  });

  test('finishing online uploads the workout', () async {
    final c = make();
    final log = await c.read(fitnessLogProvider.future);
    c.read(workoutProvider.notifier)
      ..repeat(log.lastNamed('Chest day')!, log)
      ..change((w) => w.logSet());
    await c.read(workoutProvider.notifier).finish();
    await c.read(fitnessLogProvider.future);

    expect(c.read(workoutProvider), isNull);
    expect(repo.saves, 1);
    expect(c.read(pendingUploadsProvider), 0);
    expect(repo.workouts, hasLength(4));
  });

  test('finishing offline keeps it on the phone until it uploads', () async {
    final c = make();
    final log = await c.read(fitnessLogProvider.future);
    repo.failWith = 'No connection. Check your internet and try again.';
    c.read(workoutProvider.notifier)
      ..startFresh('Legs')
      ..change((w) => w.add(bench, log).logSet());
    await c.read(workoutProvider.notifier).finish();
    final offline = await c.read(fitnessLogProvider.future);

    expect(repo.saves, 0);
    expect(c.read(pendingUploadsProvider), 1);
    // The cached log stands in, with the new workout on top.
    expect(offline.lastNamed('Legs'), isNotNull);

    repo.failWith = null;
    final back = make();
    await back.read(fitnessLogProvider.future);
    expect(repo.saves, 1);
    expect(back.read(pendingUploadsProvider), 0);
    expect(repo.workouts.any((w) => w.name == 'Legs'), isTrue);
  });

  test('renaming or deleting one not uploaded yet changes the queue', () async {
    final c = make();
    await c.read(fitnessLogProvider.future);
    repo.failWith = 'No connection. Check your internet and try again.';
    c.read(workoutProvider.notifier)
      ..startFresh('Legs')
      ..change((w) => w.add(bench, FitnessLog.empty).logSet());
    final id = c.read(workoutProvider)!.id;
    await c.read(workoutProvider.notifier).finish();
    await c.read(fitnessLogProvider.future);

    await c.read(fitnessLogProvider.notifier).rename(id, 'Leg day');
    expect(c.read(fitnessLogProvider).value!.session(id)?.name, 'Leg day');
    await c.read(fitnessLogProvider.notifier).delete(id);
    expect(c.read(fitnessLogProvider).value!.session(id), isNull);
    expect(c.read(pendingUploadsProvider), 0);

    repo.failWith = null;
    await make().read(fitnessLogProvider.future);
    expect(repo.saves, 0);
  });

  test('deleting an exercise only on the phone needs no connection', () async {
    final c = make();
    await c.read(fitnessLogProvider.future);
    repo.failWith = 'No connection. Check your internet and try again.';
    const typo = Exercise(id: 'typo', name: 'Lat pulldwon');
    c.read(workoutProvider.notifier)
      ..startFresh('Back day')
      ..change((w) => w.add(typo, FitnessLog.empty).logSet());
    await c.read(workoutProvider.notifier).finish();
    await c.read(fitnessLogProvider.future);

    await c.read(fitnessLogProvider.notifier).deleteExercise('typo');
    expect(c.read(fitnessLogProvider).value!.exercise('typo'), isNull);
    expect(c.read(fitnessLogProvider).value!.lastNamed('Back day'), isNull);
    expect(c.read(pendingUploadsProvider), 0);
  });

  test('deleting an uploaded exercise offline puts it back', () async {
    final c = make();
    await c.read(fitnessLogProvider.future);
    repo.failWith = 'No connection. Check your internet and try again.';
    await expectLater(
      c.read(fitnessLogProvider.notifier).deleteExercise('bench'),
      throwsA(isA<FitnessFailure>()),
    );
    expect(c.read(fitnessLogProvider).value!.exercise('bench'), isNotNull);
  });

  test('a workout with no sets is dropped, not saved', () async {
    final c = make();
    await c.read(fitnessLogProvider.future);
    c.read(workoutProvider.notifier).startFresh('Chest day');
    await c.read(workoutProvider.notifier).finish();
    expect(c.read(workoutProvider), isNull);
    expect(repo.saves, 0);
  });

  test('offline with nothing cached says why', () async {
    repo.failWith = 'No connection. Check your internet and try again.';
    final c = make();
    await expectLater(
      c.read(fitnessLogProvider.future),
      throwsA(isA<FitnessFailure>()),
    );
  });
}
