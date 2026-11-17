import 'dart:async';
import 'dart:io';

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

  /// How many recent workouts come back: enough for the last week, the last
  /// of each day type and three sessions of most exercises, while staying
  /// under the server's row cap for their sets.
  static const recent = 40;

  static const _offline = 'No connection. Check your internet and try again.';
  static const _noResponse = "Supabase didn't respond. Try again.";

  @override
  Future<FitnessLog> load() =>
      _guard("Couldn't load your workouts. Try again.", () async {
        final [exercises, workouts] = await Future.wait([
          _client.from('fitness_exercises').select('id, name'),
          _client
              .from('fitness_workouts')
              .select('id, day_type, started_at, finished_at')
              .order('started_at', ascending: false)
              .limit(recent),
        ]);
        final ids = [for (final w in workouts) w['id'] as String];
        final sets = ids.isEmpty
            ? const <Map<String, dynamic>>[]
            : await _client
                  .from('fitness_sets')
                  .select(
                    'id, workout_id, exercise_id, exercise_position, position, '
                    'weight, reps, note',
                  )
                  .inFilter('workout_id', ids);

        final byWorkout = <String, List<Map<String, dynamic>>>{};
        for (final s in sets) {
          (byWorkout[s['workout_id'] as String] ??= []).add(s);
        }

        return FitnessLog(
          exercises: [
            for (final e in exercises)
              Exercise(id: e['id'] as String, name: e['name'] as String),
          ],
          sessions: [
            for (final w in workouts)
              Workout(
                id: w['id'] as String,
                dayType: DayType.values.byName(w['day_type'] as String),
                startedAt: DateTime.parse(w['started_at'] as String).toLocal(),
                finishedAt: DateTime.parse(w['finished_at'] as String)
                    .toLocal(),
                exercises: _group(byWorkout[w['id']] ?? const []),
              ),
          ],
        );
      });

  /// A workout's set rows as exercises in order, each with its sets in order.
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
          'day_type': session.dayType.name,
          'started_at': session.startedAt.toUtc().toIso8601String(),
          'finished_at': session.finishedAt.toUtc().toIso8601String(),
          'exercises': [
            for (final e in exercises) {'id': e.id, 'name': e.name.trim()},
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

  /// Runs [call] and turns every way it can fail into a [FitnessFailure].
  /// Server wording is never shown; [failed] says what didn't happen.
  Future<T> _guard<T>(String failed, Future<T> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on TimeoutException {
      throw const FitnessFailure(_noResponse);
    } on SocketException {
      throw const FitnessFailure(_offline);
    } on AuthException {
      throw const FitnessFailure('Your session ended. Sign in again.');
    } on PostgrestException {
      throw FitnessFailure(failed);
    } on FormatException {
      throw FitnessFailure(failed);
    } on TypeError {
      throw FitnessFailure(failed);
    } on ArgumentError {
      throw FitnessFailure(failed);
    }
  }
}
