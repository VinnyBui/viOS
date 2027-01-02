import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/active_workout.dart';
import '../domain/catalog.dart';
import '../domain/fitness.dart';
import '../domain/fitness_repository.dart';
import 'supabase_fitness_repository.dart';

final fitnessRepositoryProvider = Provider<FitnessRepository>(
  (ref) => SupabaseFitnessRepository(ref.watch(supabaseClientProvider)),
);

/// The bundled exercise library (assets/fitness/exercises.json).
final exerciseCatalogProvider = FutureProvider<ExerciseCatalog>(
  (ref) async => ExerciseCatalog.fromJson(
    await rootBundle.loadString('assets/fitness/exercises.json'),
  ),
);

/// The phone's storage. `main` provides it once SharedPreferences is ready.
final fitnessStoreProvider = Provider<FitnessStore>(
  (ref) => throw UnimplementedError('fitnessStoreProvider needs an override'),
);

/// The clock, overridable so tests can pin it.
final fitnessClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Keeps its own copy of what's stored: the wallet status calls
/// [SharedPreferences.reload], which can put back values read from the disk
/// just before a write and so lose that write.
class PrefsFitnessStore implements FitnessStore {
  PrefsFitnessStore(this._prefs);

  final SharedPreferences _prefs;

  late final _values = <String, String>{
    for (final key in _prefs.getKeys())
      if (key.startsWith('fitness.') || key.startsWith('finance.'))
        if (_prefs.get(key) case final String value) key: value,
  };

  @override
  Iterable<String> get keys => _values.keys;

  @override
  String? read(String key) => _values[key];

  @override
  Future<void> write(String key, String? value) {
    if (value == null) {
      _values.remove(key);
      return _prefs.remove(key);
    }
    _values[key] = value;
    return _prefs.setString(key, value);
  }
}

/// Everything kept on the phone is filed under this id, so a second person
/// on the same phone never sees or uploads the first's workouts.
final fitnessUserIdProvider = Provider<String?>((ref) {
  final auth = ref.watch(supabaseClientProvider).auth;
  final id = auth.currentUser?.id;
  final sub = auth.onAuthStateChange.listen((change) {
    if (change.session?.user.id != id) ref.invalidateSelf();
  });
  ref.onDispose(sub.cancel);
  return id;
});

class _Keys {
  _Keys(String? user)
    : active = 'fitness.${user ?? 'none'}.active',
      pending = 'fitness.${user ?? 'none'}.pending',
      log = 'fitness.${user ?? 'none'}.log',
      deleted = 'fitness.${user ?? 'none'}.deleted';

  final String active, pending, log, deleted;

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

/// Ids deleted on this phone that the server may still hold.
typedef _Deleted = ({Set<String> workouts, Set<String> exercises});

_Deleted _readDeleted(FitnessStore store, _Keys keys) {
  final raw = store.read(keys.deleted);
  if (raw != null) {
    try {
      final json = jsonDecode(raw) as Map;
      return (
        workouts: {...(json['workouts'] as List).cast<String>()},
        exercises: {...(json['exercises'] as List).cast<String>()},
      );
    } on Object {
      // Corrupt: start again.
    }
  }
  return (workouts: <String>{}, exercises: <String>{});
}

/// Counts changes to the workouts waiting to upload, for the retry timer.
final fitnessQueueChangesProvider = NotifierProvider<QueueChanges, int>(
  QueueChanges.new,
);

class QueueChanges extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// Whether anyone's workouts wait on this phone. Reads the phone only, so it
/// can be asked before there's a Supabase client.
bool anyWorkoutWaiting(FitnessStore store) =>
    store.keys.any((k) => k.startsWith('fitness.') && k.endsWith('pending'));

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
  Future<void> _mutatePending(List<Pending> Function(List<Pending>) change) {
    final written = _writePending(_store, _keys, change(_queue));
    ref.read(fitnessQueueChangesProvider.notifier).bump();
    return written;
  }

  /// Like [_mutatePending]: nothing awaits between the read and the write.
  Future<void> _mutateDeleted(void Function(_Deleted) change) {
    final deleted = _readDeleted(_store, _keys);
    change(deleted);
    return _store.write(
      _keys.deleted,
      deleted.workouts.isEmpty && deleted.exercises.isEmpty
          ? null
          : jsonEncode({
              'workouts': [...deleted.workouts],
              'exercises': [...deleted.exercises],
            }),
    );
  }

  /// The upload or edit running now.
  Future<void>? _busy;

  /// Uploads and edits take turns, so an upload can't send a workout back up
  /// while it's being renamed or deleted.
  Future<T> _inTurn<T>(Future<T> Function() run) async {
    // Checked and claimed here with no await between, so two waiters can't
    // both get the turn.
    while (_busy != null) {
      await _busy;
    }
    final done = Completer<void>();
    _busy = done.future;
    try {
      return await run();
    } finally {
      _busy = null;
      done.complete();
    }
  }

  @override
  Future<FitnessLog> build() async {
    final repo = ref.watch(fitnessRepositoryProvider);
    _keys = _Keys(ref.watch(fitnessUserIdProvider))..adoptLegacy(_store);
    _stuck.clear();
    await _upload(repo);
    FitnessLog log;
    var fromServer = true;
    try {
      log = await repo.load();
    } on FitnessFailure {
      final cached = _cached();
      if (cached == null) rethrow;
      log = cached;
      fromServer = false;
    }
    // Read after the load, so a delete made while it ran still counts.
    final deleted = _readDeleted(_store, _keys);
    final landed = [
      if (fromServer)
        for (final id in deleted.workouts)
          if (log.session(id) != null) id,
    ];
    log = deleted.workouts.fold(log, (l, id) => l.without(id));
    log = deleted.exercises.fold(log, (l, id) => l.withoutExercise(id));
    await _store.write(_keys.log, jsonEncode(log.toJson()));
    for (final id in landed) {
      try {
        await repo.delete(id);
      } on FitnessFailure {
        // The next load tries again.
      }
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
  Future<void> _upload(FitnessRepository repo, {bool skipStuck = false}) =>
      _inTurn(() async {
        final keys = _keys;
        // Before any workout: the server files a new exercise under one of
        // the same name, so a later delete would take the new sets with it.
        for (final id in _readDeleted(_store, keys).exercises) {
          if (keys.pending != _keys.pending) return;
          try {
            await repo.deleteExercise(id);
          } on FitnessFailure catch (f) {
            if (!f.permanent) return;
          }
          if (keys.pending != _keys.pending) return;
          await _mutateDeleted((d) => d.exercises.remove(id));
        }
        for (final next in _queue) {
          // Someone else signed in: these aren't theirs to send.
          if (keys.pending != _keys.pending) return;
          if (skipStuck && _stuck.contains(next.session.id)) continue;
          try {
            await repo.save(next.session, next.exercises);
          } on FitnessFailure catch (f) {
            if (!f.permanent) return;
            _stuck.add(next.session.id);
            continue;
          }
          if (keys.pending != _keys.pending) return;
          await _mutatePending(
            (all) => [
              for (final p in all)
                if (p.session.id != next.session.id) p,
            ],
          );
        }
      });

  /// Tries the waiting workouts again without reloading unless something
  /// changed. Returns whether any can still be uploaded.
  Future<bool> uploadWaiting() async {
    final keys = _keys.pending;
    final before = (_queue.length, _stuck.length);
    await _upload(ref.read(fitnessRepositoryProvider), skipStuck: true);
    if (keys != _keys.pending) return false;
    if (before != (_queue.length, _stuck.length)) {
      // The reload below falls back to this if it can't reach the server.
      if (state.value case final log?) {
        await _store.write(_keys.log, jsonEncode(log.toJson()));
      }
      ref.invalidateSelf();
    }
    return _queue.any((p) => !_stuck.contains(p.session.id));
  }

  Future<void> finished(Workout session, List<Exercise> exercises) async {
    await _mutatePending(
      (all) => [...all, (session: session, exercises: exercises)],
    );
    final now = state.value ?? FitnessLog.empty;
    state = AsyncData(now.merge([session], exercises).withColours());
    ref.invalidateSelf();
  }

  Future<void> retry() async => ref.invalidateSelf();

  static const _offline = FitnessFailure(
    "Can't save while offline. Your last workout hasn't uploaded yet.",
  );

  /// Uploads waiting workouts first: they hold exercise ids that linking may
  /// merge away. Throws when one still can't go (workouts the server refused
  /// for good don't count; they are rewritten instead).
  Future<FitnessRepository> _uploadFirst() async {
    final repo = ref.read(fitnessRepositoryProvider);
    await _upload(repo);
    if (_queue.any((p) => !_stuck.contains(p.session.id))) throw _offline;
    if (_readDeleted(_store, _keys).exercises.isNotEmpty) {
      throw const FitnessFailure(
        'No connection. Check your internet and try again.',
      );
    }
    return repo;
  }

  /// Links [exerciseId] to library entry [catalogId] under its [name],
  /// merging any other exercise already linked to it or called that. The
  /// open workout and any workout left on the phone follow the kept id.
  /// Returns the kept id.
  Future<String> link(String exerciseId, String catalogId, String name) async {
    final repo = await _uploadFirst();
    final before = state.value ?? FitnessLog.empty;
    final kept = await repo.link(exerciseId, catalogId, name);
    final key = nameKey(name);
    final gone = {
      for (final e in before.exercises)
        if (e.id != kept &&
            (e.id == exerciseId ||
                e.catalogId == catalogId ||
                nameKey(e.name) == key))
          e.id,
    };
    final keptBefore = before.exercise(kept) ?? before.exercise(exerciseId);
    final linked = Exercise(
      id: kept,
      name: name.trim(),
      catalogId: catalogId,
      muscles: keptBefore?.muscles ?? const [],
      parts: mergedParts(keptBefore, [
        for (final e in before.exercises)
          if (gone.contains(e.id)) e,
      ]),
    );
    final workout = ref.read(workoutProvider.notifier);
    for (final id in gone) {
      workout.remap(id, kept);
    }
    workout.refresh(linked);
    await _rewritePending(gone, linked);
    ref.invalidateSelf();
    return kept;
  }

  /// Another already called [name] is a failure, not a merge: matching is
  /// where exercises merge.
  Future<void> renameExercise(String exerciseId, String name) async {
    final trimmed = name.trim();
    final before = state.value ?? FitnessLog.empty;
    if (before.exercises.any(
      (e) => e.id != exerciseId && nameKey(e.name) == nameKey(trimmed),
    )) {
      throw FitnessFailure('You already have an exercise called $trimmed.');
    }
    final repo = await _uploadFirst();
    await repo.renameExercise(exerciseId, trimmed);
    _refreshCopies(exerciseId, (e) => e.copyWith(name: trimmed));
    ref.invalidateSelf();
  }

  /// The open workout and any workout left on the phone follow [intoId].
  Future<String> merge(String fromId, String intoId) async {
    final repo = await _uploadFirst();
    final before = state.value ?? FitnessLog.empty;
    final kept = await repo.merge(fromId, intoId);
    final target = before.exercise(kept);
    final workout = ref.read(workoutProvider.notifier);
    workout.remap(fromId, kept);
    if (target != null) {
      workout.refresh(target);
      await _rewritePending({fromId}, target);
    }
    ref.invalidateSelf();
    return kept;
  }

  /// Empty [muscles] or [parts] goes back to the library's.
  Future<void> setMuscles(
    String exerciseId,
    List<String> muscles, {
    List<String> parts = const [],
  }) async {
    final repo = await _uploadFirst();
    await repo.setMuscles(exerciseId, muscles, parts: parts);
    _refreshCopies(
      exerciseId,
      (e) => e.copyWith(muscles: muscles, parts: parts),
    );
    ref.invalidateSelf();
  }

  /// Tags library entry [catalogId], which the user hasn't done yet, with
  /// their own [muscles] and [parts]. It joins their exercises, with no sets,
  /// under the library's [name].
  Future<void> tagLibrary(
    String catalogId,
    String name,
    List<String> muscles, {
    List<String> parts = const [],
  }) async {
    final repo = await _uploadFirst();
    await repo.addExercise(
      Exercise(
        id: newId(),
        name: name,
        catalogId: catalogId,
        muscles: muscles,
        parts: parts,
      ),
    );
    ref.invalidateSelf();
  }

  Future<void> markCustom(
    String exerciseId,
    List<String> muscles, {
    List<String> parts = const [],
    String? name,
  }) async {
    final current = state.value?.exercise(exerciseId)?.name;
    if (name != null && name.trim().isNotEmpty && name.trim() != current) {
      await renameExercise(exerciseId, name);
    }
    final repo = await _uploadFirst();
    await repo.markCustom(exerciseId, muscles, parts: parts);
    _refreshCopies(
      exerciseId,
      (e) => e.copyWith(
        catalogId: null,
        muscles: muscles,
        parts: parts,
        custom: true,
      ),
    );
    ref.invalidateSelf();
  }

  /// Updates the open workout's copy of an exercise, so finishing it
  /// doesn't upload what it was before.
  void _refreshCopies(String exerciseId, Exercise Function(Exercise) change) {
    final open = ref.read(workoutProvider);
    for (final i in open?.items ?? const <WorkoutItem>[]) {
      if (i.exercise.id == exerciseId) {
        ref.read(workoutProvider.notifier).refresh(change(i.exercise));
        return;
      }
    }
  }

  /// Workouts still on the phone (refused by the server) with [gone]'s sets
  /// moved onto [kept].
  Future<void> _rewritePending(Set<String> gone, Exercise kept) =>
      _mutatePending(
        (all) => [
          for (final p in all)
            if (p.exercises.any((e) => gone.contains(e.id) || e.id == kept.id))
              (
                session: gone.fold(
                  p.session,
                  (w, id) => w.withExerciseId(id, kept.id),
                ),
                exercises: [
                  kept,
                  for (final e in p.exercises)
                    if (!gone.contains(e.id) && e.id != kept.id) e,
                ],
              )
            else
              p,
        ],
      );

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
    // Kept for good: a timed-out upload isn't cancelled and can land even
    // after a server delete. Workout ids are never reused.
    onQueued: () => _mutateDeleted((d) => d.workouts.add(workoutId)),
  );

  /// Deletes an exercise everywhere: the server (unless it never got
  /// there), the workouts waiting to upload, and the log. A failure puts the
  /// log back and rethrows.
  Future<void> deleteExercise(String exerciseId) async {
    final before = state.value ?? FitnessLog.empty;
    state = AsyncData(before.withoutExercise(exerciseId));
    final waited = _busy != null;
    await _inTurn(() async {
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
      if (onlyHere) {
        // A timed-out upload may have put it on the server all the same.
        await _mutateDeleted((d) => d.exercises.add(exerciseId));
      }
      // The queue may have changed while the server was answering.
      final emptied = [
        for (final p in _queue)
          if (p.session.withoutExercise(exerciseId).exercises.isEmpty)
            p.session.id,
      ];
      if (emptied.isNotEmpty) {
        unawaited(_mutateDeleted((d) => d.workouts.addAll(emptied)));
      }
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
      // The upload's reload may have read the server before the delete.
      if (waited || onlyHere) ref.invalidateSelf();
    });
  }

  /// Shows [onLog] at once. A workout still waiting to upload is changed in
  /// the queue ([onPending]; null drops it); an uploaded one goes to the
  /// server, and a failure puts the log back and rethrows.
  Future<void> _edit(
    String workoutId,
    FitnessLog Function(FitnessLog) onLog,
    Pending? Function(Pending) onPending,
    Future<void> Function(FitnessRepository) onServer, {
    Future<void> Function()? onQueued,
  }) async {
    final before = state.value ?? FitnessLog.empty;
    state = AsyncData(onLog(before));
    final waited = _busy != null;
    await _inTurn(() async {
      if (_queue.any((p) => p.session.id == workoutId)) {
        await onQueued?.call();
        await _mutatePending(
          (all) => [
            for (final p in all)
              if (p.session.id != workoutId) p else ?onPending(p),
          ],
        );
        // The server may hold a copy from an upload that timed out.
        if (onQueued != null) ref.invalidateSelf();
        return;
      }
      try {
        await onServer(ref.read(fitnessRepositoryProvider));
      } on FitnessFailure {
        state = AsyncData(before);
        rethrow;
      }
      await _store.write(_keys.log, jsonEncode(state.value!.toJson()));
      if (waited) ref.invalidateSelf();
    });
  }
}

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

  void remap(String from, String to) => change((w) => w.remap(from, to));

  void refresh(Exercise exercise) => change((w) => w.refresh(exercise));

  /// A workout with no sets is dropped. It ends now, or [length] after it
  /// started.
  Future<void> finish([Duration? length]) async {
    final w = state;
    if (w == null) return;
    final session = w.finish(
      length == null
          ? ref.read(fitnessClockProvider)()
          : w.startedAt.add(length),
    );
    if (session.exercises.isNotEmpty) {
      await ref
          .read(fitnessLogProvider.notifier)
          .finished(session, w.exercises);
    }
    _set(null);
  }
}
