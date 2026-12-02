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

/// Who is signed in. Everything kept on the phone is filed under this id, so
/// a second person on the same phone never sees or uploads the first's
/// workouts.
final fitnessUserIdProvider = Provider<String?>((ref) {
  final auth = ref.watch(supabaseClientProvider).auth;
  final id = auth.currentUser?.id;
  final sub = auth.onAuthStateChange.listen((change) {
    if (change.session?.user.id != id) ref.invalidateSelf();
  });
  ref.onDispose(sub.cancel);
  return id;
});

/// The phone's keys for one user.
class _Keys {
  _Keys(String? user)
    : active = 'fitness.${user ?? 'none'}.active',
      pending = 'fitness.${user ?? 'none'}.pending',
      log = 'fitness.${user ?? 'none'}.log';

  final String active, pending, log;

  /// Data kept before it was filed by user goes to the first person to sign
  /// in afterwards, and is gone from the shared keys either way.
  void adoptLegacy(FitnessStore store) {
    final moves = {
      'fitness.active': active,
      'fitness.pending': pending,
      'fitness.log': log,
    };
    for (final MapEntry(key: old, value: mine) in moves.entries) {
      final raw = store.read(old);
      if (raw == null) continue;
      if (store.read(mine) == null) store.write(mine, raw);
      store.write(old, null);
    }
  }
}

/// A finished workout waiting to be uploaded.
typedef Pending = ({Workout session, List<Exercise> exercises});

List<Pending> _readPending(FitnessStore store, _Keys keys) {
  final raw = store.read(keys.pending);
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

Future<void> _writePending(
  FitnessStore store,
  _Keys keys,
  List<Pending> pending,
) => store.write(
  keys.pending,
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
  _Keys _keys = _Keys(null);

  /// Workouts the server refused for good this time through: kept on the
  /// phone, skipped so they don't hold up the ones after them.
  final _stuck = <String>{};
  int get stuck => _stuck.length;

  List<Pending> get _queue => _readPending(_store, _keys);

  /// Changes the queue from what is stored right now. Nothing awaits between
  /// the read and the write, so two changes never overwrite each other.
  Future<void> _mutatePending(List<Pending> Function(List<Pending>) change) =>
      _writePending(_store, _keys, change(_queue));

  @override
  Future<FitnessLog> build() async {
    final repo = ref.watch(fitnessRepositoryProvider);
    _keys = _Keys(ref.watch(fitnessUserIdProvider))..adoptLegacy(_store);
    _stuck.clear();
    await _upload(repo);
    FitnessLog log;
    try {
      log = await repo.load();
      await _store.write(_keys.log, jsonEncode(log.toJson()));
    } on FitnessFailure {
      final cached = _cached();
      if (cached == null) rethrow;
      log = cached;
    }
    final pending = _queue;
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
    final raw = _store.read(_keys.log);
    if (raw == null) return null;
    try {
      return FitnessLog.fromJson((jsonDecode(raw) as Map).cast());
    } on Object {
      return null;
    }
  }

  /// Uploads waiting workouts oldest first. Being offline stops the queue
  /// where it is, so none is skipped; a workout the server refuses for good
  /// is set aside so the ones after it still go.
  Future<void> _upload(FitnessRepository repo) async {
    for (final next in _queue) {
      try {
        await repo.save(next.session, next.exercises);
      } on FitnessFailure catch (f) {
        if (!f.permanent) return;
        _stuck.add(next.session.id);
        continue;
      }
      await _mutatePending(
        (all) => [
          for (final p in all)
            if (p.session.id != next.session.id) p,
        ],
      );
    }
  }

  /// Keeps [session] on the phone, then tries to upload it.
  Future<void> finished(Workout session, List<Exercise> exercises) async {
    await _mutatePending(
      (all) => [...all, (session: session, exercises: exercises)],
    );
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
    final onlyHere =
        _queue.any((p) => p.exercises.any((e) => e.id == exerciseId)) &&
        _cached()?.exercise(exerciseId) == null;
    if (!onlyHere) {
      try {
        await ref.read(fitnessRepositoryProvider).deleteExercise(exerciseId);
      } on FitnessFailure {
        state = AsyncData(before);
        rethrow;
      }
    }
    // The queue may have changed while the server was answering.
    await _mutatePending(
      (all) => [
        for (final p in all)
          if (p.session.withoutExercise(exerciseId) case final kept
              when kept.exercises.isNotEmpty)
            (
              session: kept,
              exercises: [
                for (final e in p.exercises)
                  if (e.id != exerciseId) e,
              ],
            ),
      ],
    );
    await _store.write(_keys.log, jsonEncode(state.value!.toJson()));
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
    final queued = _queue.any((p) => p.session.id == workoutId);
    state = AsyncData(onLog(before));
    if (queued) {
      await _mutatePending(
        (all) => [
          for (final p in all)
            if (p.session.id != workoutId) p else ?onPending(p),
        ],
      );
      return;
    }
    try {
      await onServer(ref.read(fitnessRepositoryProvider));
    } on FitnessFailure {
      state = AsyncData(before);
      rethrow;
    }
    await _store.write(_keys.log, jsonEncode(state.value!.toJson()));
  }
}

/// How many finished workouts are only on this phone and waiting to upload.
final pendingUploadsProvider = Provider<int>((ref) {
  ref.watch(fitnessLogProvider);
  final notifier = ref.read(fitnessLogProvider.notifier);
  return notifier._queue.length - notifier.stuck;
});

/// How many the server refused for good: kept on this phone, not uploaded.
final stuckUploadsProvider = Provider<int>((ref) {
  ref.watch(fitnessLogProvider);
  return ref.read(fitnessLogProvider.notifier).stuck;
});

final workoutProvider = NotifierProvider<WorkoutController, ActiveWorkout?>(
  WorkoutController.new,
);

/// The workout being logged, saved on the phone after every change so it
/// survives the app closing.
class WorkoutController extends Notifier<ActiveWorkout?> {
  FitnessStore get _store => ref.read(fitnessStoreProvider);
  _Keys _keys = _Keys(null);

  @override
  ActiveWorkout? build() {
    _keys = _Keys(ref.watch(fitnessUserIdProvider))..adoptLegacy(_store);
    final raw = ref.watch(fitnessStoreProvider).read(_keys.active);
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
      _keys.active,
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
