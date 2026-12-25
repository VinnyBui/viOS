import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/data/supabase_fitness_repository.dart';
import 'package:vi_os/features/fitness/data/workout_upload_sync.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/domain/fitness_repository.dart';

import '../../fake_fitness.dart';

/// Counts the tries, and can hold one open.
class _Repo extends FakeFitnessRepository {
  _Repo() : super(sampleLog());

  var tries = 0;
  var running = 0;
  var mostAtOnce = 0;
  Completer<void>? hold;

  @override
  Future<void> save(Workout session, List<Exercise> exercises) async {
    tries++;
    running++;
    if (running > mostAtOnce) mostAtOnce = running;
    try {
      await hold?.future;
      await super.save(session, exercises);
    } finally {
      running--;
    }
  }
}

const _offline = 'No connection.';

void main() {
  late _Repo repo;
  late MemoryFitnessStore store;
  late ProviderContainer container;
  late List<AsyncValue<FitnessLog>> states;

  setUp(() {
    repo = _Repo();
    store = MemoryFitnessStore();
    states = [];
  });

  Future<void> pump(WidgetTester tester) async {
    container = ProviderContainer(
      overrides: [
        fitnessRepositoryProvider.overrideWithValue(repo),
        fitnessStoreProvider.overrideWithValue(store),
        fitnessUserIdProvider.overrideWithValue('u'),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const WorkoutUploadSync(child: SizedBox()),
      ),
    );
    await tester.pump();
  }

  /// Finishes a workout with no signal, the log on screen.
  Future<void> finishOffline(WidgetTester tester) async {
    container.listen(fitnessLogProvider, (_, next) => states.add(next));
    final log = await container.read(fitnessLogProvider.future);
    repo.failWith = _offline;
    container.read(workoutProvider.notifier)
      ..startFresh('Legs')
      ..change((w) => w.add(bench, log).logSet());
    await container.read(workoutProvider.notifier).finish();
    await tester.pump();
    repo.tries = 0;
    states.clear();
  }

  Future<void> wait(WidgetTester tester) async {
    await tester.pump(WorkoutUploadSync.every);
    await tester.pump();
  }

  testWidgets('the timer uploads it, then stops', (tester) async {
    await pump(tester);
    await finishOffline(tester);

    await wait(tester);
    expect(repo.tries, 1);
    // Nothing changed, so nothing on screen did.
    expect(states, isEmpty);

    repo.failWith = null;
    // An open workout is left alone.
    container.read(workoutProvider.notifier).startFresh('Arms');
    final open = container.read(workoutProvider);
    await wait(tester);

    expect(repo.saves, 1);
    expect(container.read(pendingUploadsProvider), 0);
    expect(container.read(workoutProvider), same(open));
    expect(states.every((s) => s.value?.lastNamed('Legs') != null), isTrue);
    expect(states.any((s) => s.hasError), isFalse);

    await wait(tester);
    expect(repo.tries, 2);
  });

  testWidgets('coming back to the app uploads it', (tester) async {
    await pump(tester);
    await finishOffline(tester);
    final binding = tester.binding;
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      binding.handleAppLifecycleStateChanged(s);
    }
    await wait(tester);
    expect(repo.tries, 0);

    repo.failWith = null;
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    await tester.pump();
    expect(repo.saves, 1);
  });

  testWidgets('one left from last time uploads without opening Fitness', (
    tester,
  ) async {
    await pump(tester);
    await finishOffline(tester);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    repo.tries = 0;

    await pump(tester);
    await tester.pump();
    expect(repo.tries, greaterThan(0));
    repo.failWith = null;
    await wait(tester);
    expect(repo.saves, 1);
  });

  testWidgets('never runs two uploads at once', (tester) async {
    await pump(tester);
    await finishOffline(tester);
    repo
      ..failWith = null
      ..hold = Completer();
    await wait(tester);
    await wait(tester);
    expect(repo.tries, 1);

    repo.hold!.complete();
    await tester.pump();
    await tester.pump();
    expect(repo.saves, 1);
  });

  testWidgets('two callers waiting on one upload still take turns', (
    tester,
  ) async {
    await pump(tester);
    await finishOffline(tester);
    repo
      ..failWith = null
      ..hold = Completer();
    await wait(tester);
    final notifier = container.read(fitnessLogProvider.notifier);
    final waiting = [notifier.uploadWaiting(), notifier.uploadWaiting()];
    repo.hold!.complete();
    await Future.wait(waiting);
    await tester.pumpAndSettle();
    expect(repo.mostAtOnce, 1);
    expect(repo.saves, 1);
  });

  testWidgets('a delete during a try does not come back', (tester) async {
    await pump(tester);
    await finishOffline(tester);
    repo
      ..failWith = null
      ..hold = Completer();
    await wait(tester);
    final log = container.read(fitnessLogProvider).value!;
    final deleting = container
        .read(fitnessLogProvider.notifier)
        .delete(log.lastNamed('Legs')!.id);
    repo.hold!.complete();
    await deleting;
    await tester.pumpAndSettle();
    expect(repo.workouts.any((w) => w.name == 'Legs'), isFalse);
  });

  testWidgets('nothing waiting means no timer', (tester) async {
    await pump(tester);
    await wait(tester);
    expect(repo.tries, 0);
    // A pending timer would fail the test as it ends.
  });

  test('a dropped connection is a failure worth retrying', () async {
    final repo = SupabaseFitnessRepository(
      SupabaseClient(
        'https://worst.case.supabase.co',
        'publishable-key',
        httpClient: MockClient(
          (_) async => throw http.ClientException('Connection closed'),
        ),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );
    await expectLater(
      repo.save(sampleLog().sessions.first, const []),
      throwsA(
        isA<FitnessFailure>().having((f) => f.permanent, 'permanent', false),
      ),
    );
  });
}
