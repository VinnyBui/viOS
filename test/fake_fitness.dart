import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/domain/fitness_repository.dart';

/// Keeps workouts in memory, the way the tables would.
class FakeFitnessRepository implements FitnessRepository {
  FakeFitnessRepository([FitnessLog log = FitnessLog.empty])
    : exercises = [...log.exercises],
      workouts = [...log.sessions],
      colours = {...log.colours};

  List<Exercise> exercises;
  List<Workout> workouts;
  Map<String, int> colours;

  /// Set to make every call fail with this message, like being offline.
  String? failWith;

  var saves = 0;
  var links = 0;

  void _check() {
    if (failWith case final message?) throw FitnessFailure(message);
  }

  @override
  Future<FitnessLog> load() async {
    _check();
    return FitnessLog(
      colours: {...colours},
      exercises: [...exercises],
      sessions: [...workouts]
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
    );
  }

  @override
  Future<void> save(Workout session, List<Exercise> exercises) async {
    _check();
    saves++;
    for (final e in exercises) {
      if (!this.exercises.any((x) => x.id == e.id)) this.exercises.add(e);
    }
    workouts = [
      for (final w in workouts)
        if (w.id != session.id) w,
      session,
    ];
  }

  @override
  Future<void> rename(String workoutId, String name) async {
    _check();
    workouts = [
      for (final w in workouts) w.id == workoutId ? w.withName(name) : w,
    ];
  }

  @override
  Future<void> saveColour(String nameKey, int paletteIndex) async {
    _check();
    colours[nameKey] = paletteIndex;
  }

  @override
  Future<void> delete(String workoutId) async {
    _check();
    workouts = [
      for (final w in workouts)
        if (w.id != workoutId) w,
    ];
  }

  @override
  Future<void> deleteExercise(String exerciseId) async {
    _check();
    exercises = [
      for (final e in exercises)
        if (e.id != exerciseId) e,
    ];
    workouts = [
      for (final w in workouts)
        if (w.withoutExercise(exerciseId) case final kept
            when kept.exercises.isNotEmpty)
          kept,
    ];
  }

  /// Links the way `link_exercise` does: any other exercise linked to
  /// [catalogId] or called [name] merges in. The kept one is the one already
  /// linked, else the one done most recently.
  @override
  Future<String> link(String exerciseId, String catalogId, String name) async {
    _check();
    links++;
    if (!exercises.any((e) => e.id == exerciseId)) {
      throw const FitnessFailure("Couldn't match the exercise. Try again.");
    }
    final key = nameKey(name);
    final all = [
      for (final e in exercises)
        if (e.id == exerciseId ||
            e.catalogId == catalogId ||
            nameKey(e.name) == key)
          e,
    ];
    DateTime? last(String id) {
      DateTime? at;
      for (final w in workouts) {
        if (w.exercises.any((x) => x.exerciseId == id && x.sets.isNotEmpty) &&
            (at == null || w.startedAt.isAfter(at))) {
          at = w.startedAt;
        }
      }
      return at;
    }

    int rank(bool b) => b ? 0 : 1;
    final kept =
        ([...all]..sort((a, b) {
              var c =
                  rank(a.catalogId == catalogId) -
                  rank(b.catalogId == catalogId);
              if (c != 0) return c;
              c =
                  rank(a.id != exerciseId && a.catalogId != null) -
                  rank(b.id != exerciseId && b.catalogId != null);
              if (c != 0) return c;
              final la = last(a.id), lb = last(b.id);
              if (la != lb) {
                if (la == null) return 1;
                if (lb == null) return -1;
                return lb.compareTo(la);
              }
              return rank(a.id == exerciseId) - rank(b.id == exerciseId);
            }))
            .first;
    final gone = {
      for (final e in all)
        if (e.id != kept.id) e.id,
    };
    workouts = [
      for (final w in workouts)
        gone.fold(w, (w, id) => w.withExerciseId(id, kept.id)),
    ];
    final parts = mergedParts(kept, all);
    exercises = [
      for (final e in exercises)
        if (e.id == kept.id)
          e.copyWith(
            name: name.trim(),
            catalogId: catalogId,
            parts: parts,
            custom: false,
          )
        else if (!gone.contains(e.id))
          e,
    ];
    return kept.id;
  }

  @override
  Future<void> renameExercise(String exerciseId, String name) async {
    _check();
    _update(exerciseId, (e) => e.copyWith(name: name.trim()));
  }

  @override
  Future<String> merge(String fromId, String intoId) async {
    _check();
    if (fromId == intoId ||
        !exercises.any((e) => e.id == fromId) ||
        !exercises.any((e) => e.id == intoId)) {
      throw const FitnessFailure("Couldn't merge the exercises. Try again.");
    }
    workouts = [for (final w in workouts) w.withExerciseId(fromId, intoId)];
    exercises = [
      for (final e in exercises)
        if (e.id != fromId) e,
    ];
    return intoId;
  }

  @override
  Future<void> setMuscles(
    String exerciseId,
    List<String> muscles, {
    List<String> parts = const [],
  }) async {
    _check();
    _update(exerciseId, (e) => e.copyWith(muscles: muscles, parts: parts));
  }

  @override
  Future<void> addExercise(Exercise exercise) async {
    _check();
    if (exercises.any(
      (e) =>
          e.id == exercise.id ||
          nameKey(e.name) == nameKey(exercise.name) ||
          (exercise.catalogId != null && e.catalogId == exercise.catalogId),
    )) {
      throw const FitnessFailure(
        "Couldn't save the exercise. Try again.",
        permanent: true,
      );
    }
    exercises.add(exercise);
  }

  @override
  Future<void> markCustom(
    String exerciseId,
    List<String> muscles, {
    List<String> parts = const [],
  }) async {
    _check();
    _update(
      exerciseId,
      (e) => e.copyWith(
        catalogId: null,
        muscles: muscles,
        parts: parts,
        custom: true,
      ),
    );
  }

  void _update(String id, Exercise Function(Exercise) change) {
    exercises = [for (final e in exercises) e.id == id ? change(e) : e];
  }
}

class MemoryFitnessStore implements FitnessStore {
  final values = <String, String>{};

  @override
  String? read(String key) => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

const bench = Exercise(id: 'bench', name: 'Bench press');
const incline = Exercise(id: 'incline', name: 'Incline press');
const delts = Exercise(id: 'delts', name: 'Cable side delts');

SetEntry set(String id, double weight, int reps) =>
    SetEntry(id: id, weight: weight, reps: reps);

/// Two "Chest day" workouts and a "Shoulders", newest first.
FitnessLog sampleLog() => FitnessLog(
  exercises: const [bench, incline, delts],
  sessions: [
    Workout(
      id: 'w2',
      name: 'Chest day',
      startedAt: DateTime(2026, 11, 12, 18),
      finishedAt: DateTime(2026, 11, 12, 19),
      exercises: [
        ExerciseSets(
          exerciseId: 'incline',
          sets: [set('a', 72.5, 12), set('b', 72.5, 12), set('c', 72.5, 11)],
        ),
        ExerciseSets(
          exerciseId: 'bench',
          sets: [set('d', 185, 12), set('e', 185, 12), set('f', 185, 12)],
        ),
      ],
    ),
    Workout(
      id: 'w1',
      name: 'Chest day',
      startedAt: DateTime(2026, 11, 9, 18),
      finishedAt: DateTime(2026, 11, 9, 19),
      exercises: [
        ExerciseSets(
          exerciseId: 'bench',
          sets: [set('g', 185, 11), set('h', 185, 11), set('i', 185, 10)],
        ),
      ],
    ),
    Workout(
      id: 'w3',
      name: 'Shoulders',
      startedAt: DateTime(2026, 11, 14, 7),
      finishedAt: DateTime(2026, 11, 14, 8),
      exercises: [
        ExerciseSets(exerciseId: 'delts', sets: [set('j', 25, 15)]),
      ],
    ),
  ]..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
);
