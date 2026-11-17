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
      ..start(DayType.push, log)
      ..change((w) => w.logSet());

    final again = make();
    final w = again.read(workoutProvider);
    expect(w?.dayType, DayType.push);
    expect(w?.setCount, 1);
  });

  test('finishing online uploads the workout', () async {
    final c = make();
    final log = await c.read(fitnessLogProvider.future);
    c.read(workoutProvider.notifier)
      ..start(DayType.push, log)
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
      ..start(DayType.legs, log)
      ..change((w) => w.add(bench, log).logSet());
    await c.read(workoutProvider.notifier).finish();
    final offline = await c.read(fitnessLogProvider.future);

    expect(repo.saves, 0);
    expect(c.read(pendingUploadsProvider), 1);
    // The cached log stands in, with the new workout on top.
    expect(offline.lastOf(DayType.legs), isNotNull);

    repo.failWith = null;
    final back = make();
    await back.read(fitnessLogProvider.future);
    expect(repo.saves, 1);
    expect(back.read(pendingUploadsProvider), 0);
    expect(repo.workouts.any((w) => w.dayType == DayType.legs), isTrue);
  });

  test('a workout with no sets is dropped, not saved', () async {
    final c = make();
    final log = await c.read(fitnessLogProvider.future);
    c.read(workoutProvider.notifier).start(DayType.push, log);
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
