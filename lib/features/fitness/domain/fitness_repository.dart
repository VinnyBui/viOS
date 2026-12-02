import 'fitness.dart';

abstract interface class FitnessRepository {
  /// Every exercise and the recent finished workouts, newest first.
  Future<FitnessLog> load();

  /// Saves a finished workout and any new exercises in it. Safe to call
  /// again for the same workout.
  Future<void> save(Workout session, List<Exercise> exercises);

  Future<void> rename(String workoutId, String name);

  /// Stores the colour [paletteIndex] for workouts named [nameKey].
  Future<void> saveColour(String nameKey, int paletteIndex);

  /// Deletes a workout and its sets.
  Future<void> delete(String workoutId);

  /// Deletes an exercise, its sets, and any workout left with none.
  Future<void> deleteExercise(String exerciseId);
}

/// Something went wrong reaching the workouts; [message] is safe to show.
class FitnessFailure implements Exception {
  const FitnessFailure(this.message, {this.permanent = false});

  final String message;

  /// The server refused this for good (a constraint, a bad request): trying
  /// again won't help, unlike being offline.
  final bool permanent;

  @override
  String toString() => message;
}

/// Where the phone keeps the workout in progress, finished workouts not
/// uploaded yet, and the last log it loaded.
abstract interface class FitnessStore {
  String? read(String key);
  Future<void> write(String key, String? value);
}
