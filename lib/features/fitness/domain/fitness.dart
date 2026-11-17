import 'dart:math';

/// The longest workout name the database takes.
const maxWorkoutName = 60;

class Exercise {
  const Exercise({required this.id, required this.name});

  final String id;

  /// Includes the variation ("Iso cable rear delts"), so each variation has
  /// its own history.
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};

  static Exercise fromJson(Map<String, Object?> json) =>
      Exercise(id: json['id']! as String, name: json['name']! as String);
}

/// One set as logged: pounds and reps.
class SetEntry {
  const SetEntry({
    required this.id,
    required this.weight,
    required this.reps,
    this.note = '',
  });

  final String id;
  final double weight;
  final int reps;
  final String note;

  SetEntry copyWith({double? weight, int? reps, String? note}) => SetEntry(
    id: id,
    weight: weight ?? this.weight,
    reps: reps ?? this.reps,
    note: note ?? this.note,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'weight': weight,
    'reps': reps,
    if (note.isNotEmpty) 'note': note,
  };

  static SetEntry fromJson(Map<String, Object?> json) => SetEntry(
    id: json['id']! as String,
    weight: (json['weight']! as num).toDouble(),
    reps: (json['reps']! as num).toInt(),
    note: json['note'] as String? ?? '',
  );
}

/// The sets of one exercise in one workout.
class ExerciseSets {
  const ExerciseSets({required this.exerciseId, required this.sets});

  final String exerciseId;
  final List<SetEntry> sets;

  Map<String, Object?> toJson() => {
    'exercise_id': exerciseId,
    'sets': [for (final s in sets) s.toJson()],
  };

  static ExerciseSets fromJson(Map<String, Object?> json) => ExerciseSets(
    exerciseId: json['exercise_id']! as String,
    sets: [
      for (final s in json['sets']! as List)
        SetEntry.fromJson((s as Map).cast<String, Object?>()),
    ],
  );
}

/// A finished workout.
class Workout {
  const Workout({
    required this.id,
    required this.name,
    required this.startedAt,
    required this.finishedAt,
    required this.exercises,
  });

  final String id;

  /// What the owner called it ("Back and biceps").
  final String name;
  final DateTime startedAt;
  final DateTime finishedAt;

  /// In the order they were done.
  final List<ExerciseSets> exercises;

  int get setCount => exercises.fold(0, (n, e) => n + e.sets.length);

  Workout withName(String name) => Workout(
    id: id,
    name: name.trim(),
    startedAt: startedAt,
    finishedAt: finishedAt,
    exercises: exercises,
  );

  Duration get length => finishedAt.difference(startedAt);

  Workout withoutExercise(String exerciseId) => Workout(
    id: id,
    name: name,
    startedAt: startedAt,
    finishedAt: finishedAt,
    exercises: [
      for (final e in exercises)
        if (e.exerciseId != exerciseId) e,
    ],
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'started_at': startedAt.toUtc().toIso8601String(),
    'finished_at': finishedAt.toUtc().toIso8601String(),
    'exercises': [for (final e in exercises) e.toJson()],
  };

  static Workout fromJson(Map<String, Object?> json) => Workout(
    id: json['id']! as String,
    name: json['name']! as String,
    startedAt: DateTime.parse(json['started_at']! as String).toLocal(),
    finishedAt: DateTime.parse(json['finished_at']! as String).toLocal(),
    exercises: [
      for (final e in json['exercises']! as List)
        ExerciseSets.fromJson((e as Map).cast<String, Object?>()),
    ],
  );
}

/// What one exercise looked like on one past day.
class PastSession {
  const PastSession({required this.date, required this.sets});

  final DateTime date;
  final List<SetEntry> sets;
}

/// Every exercise and the recent workouts, newest first.
class FitnessLog {
  const FitnessLog({required this.exercises, required this.sessions});

  static const empty = FitnessLog(exercises: [], sessions: []);

  final List<Exercise> exercises;
  final List<Workout> sessions;

  Exercise? exercise(String id) {
    for (final e in exercises) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// The exercise already called [name], ignoring case and edge spaces.
  Exercise? named(String name) {
    final key = name.trim().toLowerCase();
    for (final e in exercises) {
      if (e.name.trim().toLowerCase() == key) return e;
    }
    return null;
  }

  Workout? session(String id) {
    for (final s in sessions) {
      if (s.id == id) return s;
    }
    return null;
  }

  FitnessLog without(String workoutId) => FitnessLog(
    exercises: exercises,
    sessions: [
      for (final s in sessions)
        if (s.id != workoutId) s,
    ],
  );

  FitnessLog renamed(String workoutId, String name) => FitnessLog(
    exercises: exercises,
    sessions: [
      for (final s in sessions) s.id == workoutId ? s.withName(name) : s,
    ],
  );

  /// This log with [exerciseId] gone, its sets too, and any workout left
  /// with no sets.
  FitnessLog withoutExercise(String exerciseId) => FitnessLog(
    exercises: [
      for (final e in exercises)
        if (e.id != exerciseId) e,
    ],
    sessions: [
      for (final s in sessions)
        if (s.withoutExercise(exerciseId) case final kept
            when kept.exercises.isNotEmpty)
          kept,
    ],
  );

  /// How many workouts [exerciseId] was logged in, and its sets in them.
  ({int workouts, int sets}) usage(String exerciseId) {
    var workouts = 0, sets = 0;
    for (final s in sessions) {
      final n = s.exercises
          .where((e) => e.exerciseId == exerciseId)
          .fold(0, (n, e) => n + e.sets.length);
      if (n > 0) {
        workouts++;
        sets += n;
      }
    }
    return (workouts: workouts, sets: sets);
  }

  /// The latest workout under each name, newest first: what Record offers
  /// to repeat.
  List<Workout> pastByName() {
    final seen = <String>{};
    return [
      for (final s in sessions)
        if (seen.add(s.name.trim().toLowerCase())) s,
    ];
  }

  /// The workout last done under [name], ignoring case and edge spaces.
  Workout? lastNamed(String name) {
    final key = name.trim().toLowerCase();
    for (final s in sessions) {
      if (s.name.trim().toLowerCase() == key) return s;
    }
    return null;
  }

  /// The days [month] (any day in it) had a workout.
  Set<int> trainedDays(DateTime month) => {
    for (final s in sessions)
      if (s.startedAt.year == month.year && s.startedAt.month == month.month)
        s.startedAt.day,
  };

  /// Total time trained in [month].
  Duration timeIn(DateTime month) => sessions
      .where(
        (s) =>
            s.startedAt.year == month.year && s.startedAt.month == month.month,
      )
      .fold(Duration.zero, (t, s) => t + s.length);

  /// Days trained in each of the last [weeks] weeks, oldest first, the
  /// current week (Monday to [now]) last.
  List<int> daysPerWeek(DateTime now, {int weeks = 12}) {
    final monday = weekStart(now);
    final out = List.filled(weeks, 0);
    for (var k = 0; k < weeks; k++) {
      final from = DateTime(monday.year, monday.month, monday.day - 7 * k);
      final to = DateTime(from.year, from.month, from.day + 7);
      out[weeks - 1 - k] = {
        for (final s in sessions)
          if (!s.startedAt.isBefore(from) && s.startedAt.isBefore(to))
            s.startedAt.day,
      }.length;
    }
    return out;
  }

  /// The latest [limit] days [exerciseId] was done, newest first.
  List<PastSession> historyOf(String exerciseId, {int limit = 3}) => [
    for (final s in sessions)
      for (final e in s.exercises)
        if (e.exerciseId == exerciseId && e.sets.isNotEmpty)
          PastSession(date: s.startedAt, sets: e.sets),
  ].take(limit).toList();

  /// Exercises, the ones done most recently first.
  List<Exercise> byRecent() {
    final seen = <String>{};
    final out = <Exercise>[];
    for (final s in sessions) {
      for (final e in s.exercises) {
        final ex = exercise(e.exerciseId);
        if (ex != null && seen.add(ex.id)) out.add(ex);
      }
    }
    final rest = [
      for (final e in exercises)
        if (!seen.contains(e.id)) e,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return [...out, ...rest];
  }

  /// This log with [extra] sessions and exercises merged in, newest first.
  FitnessLog merge(List<Workout> extra, List<Exercise> extraExercises) {
    final ids = {for (final s in sessions) s.id};
    final exIds = {for (final e in exercises) e.id};
    return FitnessLog(
      exercises: [
        ...exercises,
        for (final e in extraExercises)
          if (exIds.add(e.id)) e,
      ],
      sessions: [
        ...sessions,
        for (final s in extra)
          if (ids.add(s.id)) s,
      ]..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
    );
  }

  Map<String, Object?> toJson() => {
    'exercises': [for (final e in exercises) e.toJson()],
    'sessions': [for (final s in sessions) s.toJson()],
  };

  static FitnessLog fromJson(Map<String, Object?> json) => FitnessLog(
    exercises: [
      for (final e in json['exercises']! as List)
        Exercise.fromJson((e as Map).cast<String, Object?>()),
    ],
    sessions: [
      for (final s in json['sessions']! as List)
        Workout.fromJson((s as Map).cast<String, Object?>()),
    ],
  );
}

final _random = Random.secure();

/// A random v4 UUID, so rows made on the phone keep their id when they
/// reach the database.
String newId() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Pounds as the owner writes them: "185", "72.5", "1,002.5".
String formatWeight(double lb) {
  final cents = (lb * 100).round();
  final whole = cents ~/ 100;
  var frac = (cents % 100).toString().padLeft(2, '0');
  if (frac.endsWith('0')) frac = frac.substring(0, 1);
  final digits = whole.toString();
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write(',');
    grouped.write(digits[i]);
  }
  return frac == '0' ? '$grouped' : '$grouped.$frac';
}

/// Midnight on the Monday of [d]'s week.
DateTime weekStart(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// The heaviest set, the most reps breaking a tie.
SetEntry bestSet(List<SetEntry> sets) => sets.reduce(
  (b, s) =>
      s.weight > b.weight || (s.weight == b.weight && s.reps > b.reps) ? s : b,
);

/// "72.5 lb", or "Body weight" for 0.
String weightLabel(double lb) =>
    lb == 0 ? 'Body weight' : '${formatWeight(lb)} lb';

/// One exercise's sets with their units, so weight and reps can't be
/// mixed up: "72.5 lb × 12, 12, 11 reps" when the weight held,
/// "185 lb × 12 · 187.5 lb × 10" when it changed.
String notesLine(List<SetEntry> sets) {
  if (sets.isEmpty) return '';
  final first = sets.first.weight;
  if (sets.every((s) => s.weight == first)) {
    final reps = sets.map((s) => s.reps).join(', ');
    final unit = sets.length == 1 && sets.first.reps == 1 ? 'rep' : 'reps';
    return '${weightLabel(first)} × $reps $unit';
  }
  return sets.map((s) => '${weightLabel(s.weight)} × ${s.reps}').join(' · ');
}
