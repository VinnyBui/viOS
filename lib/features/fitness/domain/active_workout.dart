import 'fitness.dart';

/// One exercise in the workout being logged, with the numbers ready for its
/// next set.
class WorkoutItem {
  const WorkoutItem({
    required this.exercise,
    required this.sets,
    required this.weight,
    required this.reps,
  });

  factory WorkoutItem.start(Exercise exercise, FitnessLog log) {
    final last = log.historyOf(exercise.id, limit: 1);
    final set = last.isEmpty ? null : last.first.sets.last;
    return WorkoutItem(
      exercise: exercise,
      sets: const [],
      weight: set?.weight ?? 0,
      reps: set?.reps ?? 10,
    );
  }

  final Exercise exercise;
  final List<SetEntry> sets;
  final double weight;
  final int reps;

  WorkoutItem copyWith({
    Exercise? exercise,
    List<SetEntry>? sets,
    double? weight,
    int? reps,
  }) => WorkoutItem(
    exercise: exercise ?? this.exercise,
    sets: sets ?? this.sets,
    weight: weight ?? this.weight,
    reps: reps ?? this.reps,
  );

  Map<String, Object?> toJson() => {
    'exercise': exercise.toJson(),
    'sets': [for (final s in sets) s.toJson()],
    'weight': weight,
    'reps': reps,
  };

  static WorkoutItem fromJson(Map<String, Object?> json) => WorkoutItem(
    exercise: Exercise.fromJson(
      (json['exercise']! as Map).cast<String, Object?>(),
    ),
    sets: [
      for (final s in json['sets']! as List)
        SetEntry.fromJson((s as Map).cast<String, Object?>()),
    ],
    weight: (json['weight']! as num).toDouble(),
    reps: (json['reps']! as num).toInt(),
  );
}

/// Every change makes a new one, so the phone can save it after each set.
class ActiveWorkout {
  const ActiveWorkout({
    required this.id,
    required this.name,
    required this.startedAt,
    required this.items,
    required this.index,
    this.lastSetAt,
  });

  factory ActiveWorkout.fresh(String name, DateTime now) => ActiveWorkout(
    id: newId(),
    name: name.trim(),
    startedAt: now,
    items: const [],
    index: 0,
  );

  factory ActiveWorkout.repeat(Workout past, FitnessLog log, DateTime now) =>
      ActiveWorkout(
        id: newId(),
        name: past.name,
        startedAt: now,
        items: [
          for (final e in past.exercises)
            if (log.exercise(e.exerciseId) case final ex?)
              WorkoutItem.start(ex, log),
        ],
        index: 0,
      );

  static const maxWeight = 99999.0;
  static const maxReps = 999;

  /// Open longer than this, the time since [startedAt] is in doubt.
  static const longOpen = Duration(hours: 3);

  /// No set for this long and the workout is taken to have ended at the last.
  static const idle = Duration(minutes: 30);

  static const minLength = Duration(minutes: 1);

  final String id;
  final String name;
  final DateTime startedAt;
  final List<WorkoutItem> items;

  final int index;

  /// Null when no set has been logged, or the workout was saved by a version
  /// that didn't keep it.
  final DateTime? lastSetAt;

  WorkoutItem? get current => items.isEmpty ? null : items[index];

  int get setCount => items.fold(0, (n, i) => n + i.sets.length);

  ActiveWorkout _with({
    List<WorkoutItem>? items,
    int? index,
    DateTime? lastSetAt,
  }) {
    final next = items ?? this.items;
    final at = index ?? this.index;
    return ActiveWorkout(
      id: id,
      name: name,
      startedAt: startedAt,
      items: next,
      index: next.isEmpty ? 0 : at.clamp(0, next.length - 1),
      lastSetAt: lastSetAt ?? this.lastSetAt,
    );
  }

  ActiveWorkout _current(WorkoutItem Function(WorkoutItem) change) {
    if (items.isEmpty) return this;
    return _with(
      items: [
        for (var i = 0; i < items.length; i++)
          i == index ? change(items[i]) : items[i],
      ],
    );
  }

  ActiveWorkout goTo(int i) => _with(index: i);

  ActiveWorkout setWeight(double lb) =>
      _current((x) => x.copyWith(weight: lb.clamp(0, maxWeight).toDouble()));

  ActiveWorkout stepWeight(double by) => setWeight((current?.weight ?? 0) + by);

  ActiveWorkout stepReps(int by) => _current(
    (x) => x.copyWith(reps: (x.reps + by).clamp(0, maxReps).toInt()),
  );

  ActiveWorkout logSet([DateTime? at]) {
    if (items.isEmpty) return this;
    return _current(
      (x) => x.copyWith(
        sets: [
          ...x.sets,
          SetEntry(id: newId(), weight: x.weight, reps: x.reps),
        ],
      ),
    )._with(lastSetAt: at);
  }

  ActiveWorkout replaceSet(int i) => _current(
    (x) => x.copyWith(
      sets: [
        for (var k = 0; k < x.sets.length; k++)
          k == i
              ? x.sets[k].copyWith(weight: x.weight, reps: x.reps)
              : x.sets[k],
      ],
    ),
  );

  ActiveWorkout pickSet(int i) => _current((x) {
    final s = x.sets[i];
    return x.copyWith(weight: s.weight, reps: s.reps);
  });

  ActiveWorkout deleteSet(int i) =>
      _current((x) => x.copyWith(sets: [...x.sets]..removeAt(i)));

  /// Puts a deleted [set] back at [at] on [exerciseId], wherever the
  /// workout has moved since.
  ActiveWorkout restoreSet(String exerciseId, int at, SetEntry set) => _with(
    items: [
      for (final x in items)
        x.exercise.id == exerciseId
            ? x.copyWith(
                sets: [...x.sets]..insert(at.clamp(0, x.sets.length), set),
              )
            : x,
    ],
  );

  ActiveWorkout add(Exercise exercise, FitnessLog log) {
    final next = [...items, WorkoutItem.start(exercise, log)];
    return _with(items: next, index: next.length - 1);
  }

  /// Puts [exercise] where item [i] was. Its sets go with the old exercise.
  ActiveWorkout swap(int i, Exercise exercise, FitnessLog log) => _with(
    items: [
      for (var k = 0; k < items.length; k++)
        k == i ? WorkoutItem.start(exercise, log) : items[k],
    ],
  );

  /// Moves item [from] so it ends up at [to]. The exercise on screen stays
  /// on screen.
  ActiveWorkout move(int from, int to) {
    final next = [...items];
    next.insert(to, next.removeAt(from));
    return _with(
      items: next,
      index: next.indexWhere((x) => x.exercise.id == current?.exercise.id),
    );
  }

  ActiveWorkout remove(int i) => _with(
    items: [...items]..removeAt(i),
    index: i < index ? index - 1 : index,
  );

  /// Exercise [from] filed under [to], after the two were merged. If both
  /// are in the workout they become one item in the earlier place, its sets
  /// in the order they were logged; the exercise on screen stays on screen.
  ActiveWorkout remap(String from, String to) {
    if (from == to || !items.any((i) => i.exercise.id == from)) return this;
    final out = <WorkoutItem>[];
    var at = 0;
    for (var k = 0; k < items.length; k++) {
      var item = items[k];
      if (item.exercise.id == from) {
        item = item.copyWith(exercise: item.exercise.copyWith(id: to));
      }
      final same = item.exercise.id == to
          ? out.indexWhere((x) => x.exercise.id == to)
          : -1;
      if (same >= 0) {
        out[same] = out[same].copyWith(sets: [...out[same].sets, ...item.sets]);
        if (k == index) at = same;
      } else {
        if (k == index) at = out.length;
        out.add(item);
      }
    }
    return _with(items: out, index: at);
  }

  ActiveWorkout refresh(Exercise exercise) => _with(
    items: [
      for (final x in items)
        x.exercise.id == exercise.id ? x.copyWith(exercise: exercise) : x,
    ],
  );

  /// Exercises with no sets are left out.
  Workout finish(DateTime at) => Workout(
    id: id,
    name: name,
    startedAt: startedAt,
    finishedAt: at,
    exercises: [
      for (final i in items)
        if (i.sets.isNotEmpty)
          ExerciseSets(exerciseId: i.exercise.id, sets: i.sets),
    ],
  );

  List<Exercise> get exercises => [for (final i in items) i.exercise];

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'started_at': startedAt.toUtc().toIso8601String(),
    'items': [for (final i in items) i.toJson()],
    'index': index,
    if (lastSetAt case final at?) 'last_set_at': at.toUtc().toIso8601String(),
  };

  /// Throws on a workout saved before workouts had names, so the caller
  /// drops it.
  static ActiveWorkout fromJson(Map<String, Object?> json) => ActiveWorkout(
    id: json['id']! as String,
    name: json['name']! as String,
    startedAt: DateTime.parse(json['started_at']! as String).toLocal(),
    items: [
      for (final i in json['items']! as List)
        WorkoutItem.fromJson((i as Map).cast<String, Object?>()),
    ],
    index: (json['index'] as num?)?.toInt() ?? 0,
    lastSetAt: switch (json['last_set_at']) {
      final String at => DateTime.parse(at).toLocal(),
      _ => null,
    },
  );
}
