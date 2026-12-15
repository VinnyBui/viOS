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

  /// Links [exerciseId] to library entry [catalogId] and renames it [name]
  /// (the library's name). Another exercise already linked to that entry or
  /// already called [name] merges with it: its sets join one history.
  /// Returns the id that was kept, which may be the other one's.
  Future<String> link(String exerciseId, String catalogId, String name);

  /// Renames the user's own exercise [exerciseId]. Fails when another of
  /// theirs already has that name.
  Future<void> renameExercise(String exerciseId, String name);

  /// Merges [fromId] into the user's own exercise [intoId]: its sets join
  /// that one's history and it is deleted. Returns [intoId].
  Future<String> merge(String fromId, String intoId);

  /// Sets the user's own primary [muscles] (library muscle ids) and chest or
  /// shoulder [parts] on an exercise, replacing both; empty means "use the
  /// library's".
  Future<void> setMuscles(
    String exerciseId,
    List<String> muscles, {
    List<String> parts = const [],
  });

  /// Stores [exercise] with no sets yet: a library exercise the user retagged
  /// before ever doing it.
  Future<void> addExercise(Exercise exercise);

  /// Makes [exerciseId] the user's own: unlinked, tagged with [muscles] and
  /// [parts].
  Future<void> markCustom(
    String exerciseId,
    List<String> muscles, {
    List<String> parts = const [],
  });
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
