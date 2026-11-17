import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/active_workout.dart';
import '../domain/fitness.dart';
import '../domain/fitness_repository.dart';
import 'supabase_fitness_repository.dart';

final fitnessRepositoryProvider = Provider<FitnessRepository>(
  (ref) => SupabaseFitnessRepository(ref.watch(supabaseClientProvider)),
);

/// The phone's storage. `main` provides it once SharedPreferences is ready.
final fitnessStoreProvider = Provider<FitnessStore>(
  (ref) => throw UnimplementedError('fitnessStoreProvider needs an override'),
);

/// The clock, overridable so tests can pin it.
final fitnessClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

class PrefsFitnessStore implements FitnessStore {
  PrefsFitnessStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  String? read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String? value) =>
      value == null ? _prefs.remove(key) : _prefs.setString(key, value);
}

abstract final class _Keys {
  static const active = 'fitness.active';
  static const pending = 'fitness.pending';
  static const log = 'fitness.log';
}

/// A finished workout waiting to be uploaded.
typedef Pending = ({Workout session, List<Exercise> exercises});

List<Pending> _readPending(FitnessStore store) {
  final raw = store.read(_Keys.pending);
  if (raw == null) return const [];
  try {
    return [
      for (final p in jsonDecode(raw) as List)
        (
          session: Workout.fromJson((p['session'] as Map).cast()),
          exercises: [
            for (final e in p['exercises'] as List)
              Exercise.fromJson((e as Map).cast()),
          ],
        ),
    ];
  } on Object {
    return const [];
  }
}

Future<void> _writePending(FitnessStore store, List<Pending> pending) =>
    store.write(
      _Keys.pending,
      pending.isEmpty
          ? null
          : jsonEncode([
              for (final p in pending)
                {
                  'session': p.session.toJson(),
                  'exercises': [for (final e in p.exercises) e.toJson()],
                },
            ]),
    );

final fitnessLogProvider =
    AsyncNotifierProvider<FitnessLogNotifier, FitnessLog>(
      FitnessLogNotifier.new,
      // Home says what failed and offers Try again; silent retries would
      // leave it loading with no word on why.
      retry: (_, _) => null,
    );

/// The recent workouts. Finished workouts the server hasn't got yet are
/// uploaded first and show either way; offline, the last loaded log stands
/// in.
class FitnessLogNotifier extends AsyncNotifier<FitnessLog> {
  FitnessStore get _store => ref.read(fitnessStoreProvider);

  @override
  Future<FitnessLog> build() async {
    final repo = ref.watch(fitnessRepositoryProvider);
    await _upload(repo);
    FitnessLog log;
    try {
      log = await repo.load();
      await _store.write(_Keys.log, jsonEncode(log.toJson()));
    } on FitnessFailure {
      final cached = _cached();
      if (cached == null) rethrow;
      log = cached;
    }
    final pending = _readPending(_store);
    return log.merge(
      [for (final p in pending) p.session],
      [for (final p in pending) ...p.exercises],
    );
  }

  FitnessLog? _cached() {
    final raw = _store.read(_Keys.log);
    if (raw == null) return null;
    try {
      return FitnessLog.fromJson((jsonDecode(raw) as Map).cast());
    } on Object {
      return null;
    }
  }

  /// Uploads waiting workouts oldest first, stopping at the first failure so
  /// none is skipped.
  Future<void> _upload(FitnessRepository repo) async {
    final pending = [..._readPending(_store)];
    while (pending.isNotEmpty) {
      try {
        await repo.save(pending.first.session, pending.first.exercises);
      } on FitnessFailure {
        return;
      }
      pending.removeAt(0);
      await _writePending(_store, pending);
    }
  }

  /// Keeps [session] on the phone, then tries to upload it.
  Future<void> finished(Workout session, List<Exercise> exercises) async {
    await _writePending(_store, [
      ..._readPending(_store),
      (session: session, exercises: exercises),
    ]);
    final now = state.value ?? FitnessLog.empty;
    state = AsyncData(now.merge([session], exercises));
    ref.invalidateSelf();
  }

  Future<void> retry() async => ref.invalidateSelf();
}

/// How many finished workouts are only on this phone.
final pendingUploadsProvider = Provider<int>((ref) {
  ref.watch(fitnessLogProvider);
  return _readPending(ref.read(fitnessStoreProvider)).length;
});

final workoutProvider = NotifierProvider<WorkoutController, ActiveWorkout?>(
  WorkoutController.new,
);

/// The workout being logged, saved on the phone after every change so it
/// survives the app closing.
class WorkoutController extends Notifier<ActiveWorkout?> {
  FitnessStore get _store => ref.read(fitnessStoreProvider);

  @override
  ActiveWorkout? build() {
    final raw = ref.watch(fitnessStoreProvider).read(_Keys.active);
    if (raw == null) return null;
    try {
      return ActiveWorkout.fromJson((jsonDecode(raw) as Map).cast());
    } on Object {
      return null;
    }
  }

  void _set(ActiveWorkout? workout) {
    state = workout;
    _store.write(
      _Keys.active,
      workout == null ? null : jsonEncode(workout.toJson()),
    );
  }

  void start(DayType type, FitnessLog log) =>
      _set(ActiveWorkout.start(type, log, ref.read(fitnessClockProvider)()));

  void change(ActiveWorkout Function(ActiveWorkout) edit) {
    if (state case final w?) _set(edit(w));
  }

  void discard() => _set(null);

  /// Ends the workout. One with no sets is simply dropped.
  Future<void> finish() async {
    final w = state;
    if (w == null) return;
    final session = w.finish(ref.read(fitnessClockProvider)());
    if (session.exercises.isNotEmpty) {
      await ref
          .read(fitnessLogProvider.notifier)
          .finished(session, w.exercises);
    }
    _set(null);
  }
}
