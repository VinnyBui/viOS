import 'fitness.dart';

abstract interface class FitnessRepository {
  /// Every exercise and the recent finished workouts, newest first.
  Future<FitnessLog> load();

  /// Saves a finished workout and any new exercises in it. Safe to call
  /// again for the same workout.
  Future<void> save(Workout session, List<Exercise> exercises);
}

/// Something went wrong reaching the workouts; [message] is safe to show.
class FitnessFailure implements Exception {
  const FitnessFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Where the phone keeps the workout in progress, finished workouts not
/// uploaded yet, and the last log it loaded.
abstract interface class FitnessStore {
  String? read(String key);
  Future<void> write(String key, String? value);
}
