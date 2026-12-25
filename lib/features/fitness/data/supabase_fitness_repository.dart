import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/fitness.dart';
import '../domain/fitness_repository.dart';

class SupabaseFitnessRepository implements FitnessRepository {
  SupabaseFitnessRepository(
    this._client, {
    this.timeout = const Duration(seconds: 15),
  });

  final SupabaseClient _client;
  final Duration timeout;

  /// How many recent workouts come back: enough for Progress's 12 weeks
  /// even training every day.
  static const recent = 84;

  /// Workouts per sets request, so one request stays well under the
  /// server's 1,000-row cap.
  static const _setsBatch = 15;

  static const _offline = 'No connection. Check your internet and try again.';
  static const _noResponse = "Supabase didn't respond. Try again.";

  @override
  Future<FitnessLog>
  load() => _guard("Couldn't load your workouts. Try again.", () async {
    final [exercises, workouts, colours] = await Future.wait([
      // Every column, so loading doesn't depend on the newest one.
      _client.from('fitness_exercises').select(),
      _client
          .from('fitness_workouts')
          .select('id, name, started_at, finished_at')
          .order('started_at', ascending: false)
          .limit(recent),
      _client.from('fitness_workout_colours').select('name_key, palette_index'),
    ]);
    final ids = [for (final w in workouts) w['id'] as String];
    final batches = await Future.wait([
      for (var i = 0; i < ids.length; i += _setsBatch)
        _client
            .from('fitness_sets')
            .select(
              'id, workout_id, exercise_id, exercise_position, position, '
              'weight, reps, note',
            )
            .inFilter(
              'workout_id',
              ids.sublist(i, (i + _setsBatch).clamp(0, ids.length)),
            ),
    ]);
    final sets = [for (final b in batches) ...b];

    final byWorkout = <String, List<Map<String, dynamic>>>{};
    for (final s in sets) {
      (byWorkout[s['workout_id'] as String] ??= []).add(s);
    }

    return FitnessLog(
      colours: {
        for (final c in colours)
          c['name_key'] as String: (c['palette_index'] as num).toInt(),
      },
      exercises: [
        for (final e in exercises)
          Exercise(
            id: e['id'] as String,
            name: e['name'] as String,
            catalogId: e['catalog_id'] as String?,
            muscles: [
              for (final m in (e['muscles'] as List?) ?? const []) m as String,
            ],
            parts: [
              for (final p in (e['parts'] as List?) ?? const []) p as String,
            ],
            custom: e['custom'] as bool? ?? false,
          ),
      ],
      sessions: [
        for (final w in workouts)
          Workout(
            id: w['id'] as String,
            name: w['name'] as String,
            startedAt: DateTime.parse(w['started_at'] as String).toLocal(),
            finishedAt: DateTime.parse(w['finished_at'] as String).toLocal(),
            exercises: _group(byWorkout[w['id']] ?? const []),
          ),
      ],
    );
  });

  static List<ExerciseSets> _group(List<Map<String, dynamic>> rows) {
    int n(Object? v) => (v as num).toInt();
    final sorted = [...rows]
      ..sort((a, b) {
        final byExercise =
            n(a['exercise_position']) - n(b['exercise_position']);
        return byExercise != 0
            ? byExercise
            : n(a['position']) - n(b['position']);
      });
    final out = <ExerciseSets>[];
    for (final r in sorted) {
      final set = SetEntry(
        id: r['id'] as String,
        weight: (r['weight'] as num).toDouble(),
        reps: n(r['reps']),
        note: r['note'] as String? ?? '',
      );
      final id = r['exercise_id'] as String;
      if (out.isNotEmpty && out.last.exerciseId == id) {
        out.last.sets.add(set);
      } else {
        out.add(ExerciseSets(exerciseId: id, sets: [set]));
      }
    }
    return out;
  }

  @override
  Future<void> save(Workout session, List<Exercise> exercises) => _guard(
    "Couldn't upload the workout. It's saved on this phone.",
    () => _client.rpc<void>(
      'save_workout',
      params: {
        'p_workout': {
          'id': session.id,
          'name': session.name.trim(),
          'started_at': session.startedAt.toUtc().toIso8601String(),
          'finished_at': session.finishedAt.toUtc().toIso8601String(),
          'exercises': [
            for (final e in exercises)
              {
                'id': e.id,
                'name': e.name.trim(),
                'catalog_id': e.catalogId,
                'muscles': e.muscles,
                'parts': e.parts,
                'custom': e.custom,
              },
          ],
          'sets': [
            for (final (i, e) in session.exercises.indexed)
              for (final (k, s) in e.sets.indexed)
                {
                  'id': s.id,
                  'exercise_id': e.exerciseId,
                  'exercise_position': i,
                  'position': k,
                  'weight': s.weight,
                  'reps': s.reps,
                  'note': s.note.trim(),
                },
          ],
        },
      },
    ),
  );

  @override
  Future<void> rename(String workoutId, String name) => _guard(
    "Couldn't rename the workout. Try again.",
    () => _client
        .from('fitness_workouts')
        .update({'name': name.trim()})
        .eq('id', workoutId),
  );

  @override
  Future<void> saveColour(String nameKey, int paletteIndex) => _guard(
    "Couldn't save the workout colour. Try again.",
    () => _client.from('fitness_workout_colours').upsert({
      'name_key': nameKey,
      'palette_index': paletteIndex,
    }),
  );

  // Its sets go with it (on delete cascade).
  @override
  Future<void> delete(String workoutId) => _guard(
    "Couldn't delete the workout. Try again.",
    () => _client.from('fitness_workouts').delete().eq('id', workoutId),
  );

  @override
  Future<void> deleteExercise(String exerciseId) => _guard(
    "Couldn't delete the exercise. Try again.",
    () => _client.rpc<void>(
      'delete_exercise',
      params: {'p_exercise_id': exerciseId},
    ),
  );

  @override
  Future<String> link(String exerciseId, String catalogId, String name) =>
      _guard(
        "Couldn't match the exercise. Try again.",
        () async => await _client.rpc<Object?>(
          'link_exercise',
          params: {
            'p_exercise_id': exerciseId,
            'p_catalog_id': catalogId,
            'p_name': name.trim(),
          },
        ) as String,
      );

  @override
  Future<void> renameExercise(String exerciseId, String name) =>
      _guard("Couldn't rename the exercise. Try again.", () async {
        await _client
            .from('fitness_exercises')
            .update({'name': name.trim()})
            .eq('id', exerciseId);
      });

  @override
  Future<String> merge(String fromId, String intoId) => _guard(
    "Couldn't merge the exercises. Try again.",
    () async => await _client.rpc<Object?>(
      'merge_exercise',
      params: {'p_from': fromId, 'p_into': intoId},
    ) as String,
  );

  @override
  Future<void> setMuscles(
    String exerciseId,
    List<String> muscles, {
    List<String> parts = const [],
  }) => _guard(
    "Couldn't save the muscles. Try again.",
    () => _tag(exerciseId, {'muscles': muscles}, parts),
  );

  @override
  Future<void> addExercise(Exercise exercise) => _guard(
    "Couldn't save the exercise. Try again.",
    () => _client.from('fitness_exercises').insert({
      'id': exercise.id,
      'name': exercise.name.trim(),
      'catalog_id': exercise.catalogId,
      'muscles': exercise.muscles,
      'parts': exercise.parts,
      'custom': exercise.custom,
    }),
  );

  @override
  Future<void> markCustom(
    String exerciseId,
    List<String> muscles, {
    List<String> parts = const [],
  }) => _guard(
    "Couldn't save the muscles. Try again.",
    () => _tag(exerciseId, {
      'custom': true,
      'catalog_id': null,
      'muscles': muscles,
    }, parts),
  );

  Future<void> _tag(
    String exerciseId,
    Map<String, Object?> values,
    List<String> parts,
  ) async {
    await _client
        .from('fitness_exercises')
        .update({...values, 'parts': parts})
        .eq('id', exerciseId);
  }

  /// Runs [call] and turns every way it can fail into a [FitnessFailure].
  /// Server wording is never shown; [failed] says what didn't happen.
  Future<T> _guard<T>(String failed, Future<T> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on TimeoutException {
      throw const FitnessFailure(_noResponse);
    } on SocketException {
      throw const FitnessFailure(_offline);
    } on ClientException {
      // The connection dropped mid-request.
      throw const FitnessFailure(_offline);
    } on AuthException {
      throw const FitnessFailure('Your session ended. Sign in again.');
    } on PostgrestException catch (e) {
      throw FitnessFailure(failed, permanent: _refusedForGood(e));
    } on FormatException {
      throw FitnessFailure(failed, permanent: true);
    } on TypeError {
      throw FitnessFailure(failed, permanent: true);
    } on ArgumentError {
      throw FitnessFailure(failed, permanent: true);
    }
  }

  /// Postgres says no for good with a data exception (22), a constraint
  /// violation (23) or a syntax or privilege error (42, which includes row
  /// security); a 4xx from the gateway is the same, except being told to
  /// slow down or that the request timed out.
  static bool _refusedForGood(PostgrestException e) {
    final code = e.code ?? '';
    if (code.startsWith('22') ||
        code.startsWith('23') ||
        code.startsWith('42')) {
      return true;
    }
    final status = int.tryParse(code);
    return status != null &&
        status >= 400 &&
        status < 500 &&
        status != 408 &&
        status != 429;
  }
}
