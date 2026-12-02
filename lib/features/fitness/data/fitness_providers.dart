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
    final merged = log.merge(
      [for (final p in pending) p.session],
      [for (final p in pending) ...p.exercises],
    );
    final full = merged.withColours();
    await _saveColours(repo, merged, full);
    return full;
  }

  /// Stores the colours [after] has that [before] lacks. A failure is
  /// ignored: the same colours are worked out again on the next load.
  Future<void> _saveColours(
    FitnessRepository repo,
    FitnessLog before,
    FitnessLog after,
  ) async {
    for (final e in after.colours.entries) {
      if (before.colours[e.key] == e.value) continue;
      try {
        await repo.saveColour(e.key, e.value);
      } on FitnessFailure {
        return;
      }
    }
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
    state = AsyncData(now.merge([session], exercises).withColours());
    ref.invalidateSelf();
  }

  Future<void> retry() async => ref.invalidateSelf();

  Future<void> rename(String workoutId, String name) async {
    final before = state.value ?? FitnessLog.empty;
    await _edit(
      workoutId,
      (log) => log.renamed(workoutId, name),
      (p) => (session: p.session.withName(name), exercises: p.exercises),
      (repo) => repo.rename(workoutId, name),
    );
    await _saveColours(
      ref.read(fitnessRepositoryProvider),
      before,
      state.value ?? before,
    );
  }

  Future<void> delete(String workoutId) => _edit(
    workoutId,
    (log) => log.without(workoutId),
    (_) => null,
    (repo) => repo.delete(workoutId),
  );

  /// Deletes an exercise everywhere: the server (unless it never got
  /// there), the workouts waiting to upload, and the log. A failure puts the
  /// log back and rethrows.
  Future<void> deleteExercise(String exerciseId) async {
    final before = state.value ?? FitnessLog.empty;
    state = AsyncData(before.withoutExercise(exerciseId));
    final pending = _readPending(_store);
    final onlyHere =
        pending.any((p) => p.exercises.any((e) => e.id == exerciseId)) &&
        _cached()?.exercise(exerciseId) == null;
    if (!onlyHere) {
      try {
        await ref.read(fitnessRepositoryProvider).deleteExercise(exerciseId);
      } on FitnessFailure {
        state = AsyncData(before);
        rethrow;
      }
    }
    await _writePending(_store, [
      for (final p in pending)
        if (p.session.withoutExercise(exerciseId) case final kept
            when kept.exercises.isNotEmpty)
          (
            session: kept,
            exercises: [
              for (final e in p.exercises)
                if (e.id != exerciseId) e,
            ],
          ),
    ]);
    await _store.write(_Keys.log, jsonEncode(state.value!.toJson()));
  }

  /// Shows [onLog] at once. A workout still waiting to upload is changed in
  /// the queue ([onPending]; null drops it); an uploaded one goes to the
  /// server, and a failure puts the log back and rethrows.
  Future<void> _edit(
    String workoutId,
    FitnessLog Function(FitnessLog) onLog,
    Pending? Function(Pending) onPending,
    Future<void> Function(FitnessRepository) onServer,
  ) async {
    final before = state.value ?? FitnessLog.empty;
    final pending = _readPending(_store);
    final queued = pending.indexWhere((p) => p.session.id == workoutId);
    state = AsyncData(onLog(before));
    if (queued >= 0) {
      final changed = onPending(pending[queued]);
      await _writePending(_store, [
        for (var i = 0; i < pending.length; i++)
          if (i != queued) pending[i] else ?changed,
      ]);
      return;
    }
    try {
      await onServer(ref.read(fitnessRepositoryProvider));
    } on FitnessFailure {
      state = AsyncData(before);
      rethrow;
    }
    await _store.write(_Keys.log, jsonEncode(state.value!.toJson()));
  }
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

  void startFresh(String name) =>
      _set(ActiveWorkout.fresh(name, ref.read(fitnessClockProvider)()));

  void repeat(Workout past, FitnessLog log) =>
      _set(ActiveWorkout.repeat(past, log, ref.read(fitnessClockProvider)()));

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
