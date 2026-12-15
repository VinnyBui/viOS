import 'dart:math';

import 'catalog.dart';

/// The longest workout name the database takes.
const maxWorkoutName = 60;

/// How many colours workouts take turns in.
const workoutPaletteSize = 10;

/// A workout name as compared: edge spaces and case ignored.
String nameKey(String name) => name.trim().toLowerCase();

const _keep = Object();

/// The parts a merge leaves on [kept]: its own, or, when it has none, those of
/// the exercises merged into it (as `link_exercise` does).
List<String> mergedParts(Exercise? kept, Iterable<Exercise> gone) {
  if (kept != null && kept.parts.isNotEmpty) return kept.parts;
  return {for (final e in gone) ...e.parts}.toList();
}

/// One of the user's exercises. Linked to a library entry ([catalogId]), it
/// carries the library's name; otherwise it's either still to be matched or,
/// once [custom], the user's own.
class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    this.catalogId,
    this.muscles = const [],
    this.parts = const [],
    this.custom = false,
  });

  final String id;

  /// Includes the variation ("Iso cable rear delts", "Wide-Grip Lat
  /// Pulldown"), so each variation has its own history.
  final String name;

  /// The library entry it's linked to, if any.
  final String? catalogId;

  /// The user's own primary muscles, as library muscle ids. A custom
  /// exercise's tags; on a linked one, empty means the library's muscles and
  /// anything else is the user's correction.
  final List<String> muscles;

  /// The chest and shoulder parts the user picked ([MusclePart] ids); empty
  /// means the library's, if any.
  final List<String> parts;

  /// The user said it's their own, not a library exercise.
  final bool custom;

  bool get linked => catalogId != null;

  Exercise copyWith({
    String? id,
    String? name,
    Object? catalogId = _keep,
    List<String>? muscles,
    List<String>? parts,
    bool? custom,
  }) => Exercise(
    id: id ?? this.id,
    name: name ?? this.name,
    catalogId: identical(catalogId, _keep)
        ? this.catalogId
        : catalogId as String?,
    muscles: muscles ?? this.muscles,
    parts: parts ?? this.parts,
    custom: custom ?? this.custom,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    if (catalogId != null) 'catalog_id': catalogId,
    if (muscles.isNotEmpty) 'muscles': muscles,
    if (parts.isNotEmpty) 'parts': parts,
    if (custom) 'custom': true,
  };

  /// Reads exercises saved on the phone before they had library fields too.
  static Exercise fromJson(Map<String, Object?> json) => Exercise(
    id: json['id']! as String,
    name: json['name']! as String,
    catalogId: json['catalog_id'] as String?,
    muscles: [
      for (final m in (json['muscles'] as List?) ?? const []) m as String,
    ],
    parts: [for (final p in (json['parts'] as List?) ?? const []) p as String],
    custom: json['custom'] as bool? ?? false,
  );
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

  /// [from]'s sets filed under [to]. Where both were done, they become one
  /// exercise in the earlier slot, its sets in the order they were done.
  Workout withExerciseId(String from, String to) {
    if (from == to || !exercises.any((e) => e.exerciseId == from)) return this;
    final out = <ExerciseSets>[];
    for (final e in exercises) {
      final id = e.exerciseId == from ? to : e.exerciseId;
      final at = id == to ? out.indexWhere((x) => x.exerciseId == to) : -1;
      if (at >= 0) {
        out[at] = ExerciseSets(
          exerciseId: to,
          sets: [...out[at].sets, ...e.sets],
        );
      } else {
        out.add(ExerciseSets(exerciseId: id, sets: e.sets));
      }
    }
    return Workout(
      id: id,
      name: name,
      startedAt: startedAt,
      finishedAt: finishedAt,
      exercises: out,
    );
  }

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
  const FitnessLog({
    required this.exercises,
    required this.sessions,
    this.colours = const {},
  });

  static const empty = FitnessLog(exercises: [], sessions: []);

  final List<Exercise> exercises;
  final List<Workout> sessions;

  /// Palette index per workout name key (see [nameKey]).
  final Map<String, int> colours;

  /// The palette index for [name]: its stored one, or, until it's stored,
  /// where it falls among the names in order of first use.
  int colourOf(String name) {
    final key = nameKey(name);
    final stored = colours[key];
    if (stored != null) return stored;
    final at = _namesByFirstUse().indexOf(key);
    return (at < 0 ? colours.length : at) % workoutPaletteSize;
  }

  /// Name keys of the workouts, oldest name first.
  List<String> _namesByFirstUse() {
    final byOldest = [...sessions]
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final seen = <String>[];
    for (final s in byOldest) {
      final k = nameKey(s.name);
      if (!seen.contains(k)) seen.add(k);
    }
    return seen;
  }

  /// This log with a colour stored for every workout name that has none,
  /// handed out in order of first use and repeating after ten.
  FitnessLog withColours() {
    final next = {...colours};
    for (final k in _namesByFirstUse()) {
      next.putIfAbsent(k, () => next.length % workoutPaletteSize);
    }
    return next.length == colours.length ? this : _with(colours: next);
  }

  FitnessLog _with({
    List<Exercise>? exercises,
    List<Workout>? sessions,
    Map<String, int>? colours,
  }) => FitnessLog(
    exercises: exercises ?? this.exercises,
    sessions: sessions ?? this.sessions,
    colours: colours ?? this.colours,
  );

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

  FitnessLog without(String workoutId) => _with(
    sessions: [
      for (final s in sessions)
        if (s.id != workoutId) s,
    ],
  );

  /// [workoutId] under a new [name]. It keeps its colour when the name is
  /// new; a name that already has a colour brings that colour with it.
  FitnessLog renamed(String workoutId, String name) {
    final old = session(workoutId);
    final key = nameKey(name);
    final next = {...colours};
    if (old != null && !next.containsKey(key)) next[key] = colourOf(old.name);
    return _with(
      sessions: [
        for (final s in sessions) s.id == workoutId ? s.withName(name) : s,
      ],
      colours: next,
    );
  }

  /// This log with [exerciseId] gone, its sets too, and any workout left
  /// with no sets.
  FitnessLog withoutExercise(String exerciseId) => _with(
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

  /// The exercise linked to library entry [catalogId], if the user has it.
  Exercise? linkedTo(String catalogId) {
    for (final e in exercises) {
      if (e.catalogId == catalogId) return e;
    }
    return null;
  }

  /// The other exercise that linking [exerciseId] to [catalogId] under
  /// [name] would merge it with (one already linked to it, or already
  /// called that), or null when linking merges nothing.
  Exercise? mergeTarget(String exerciseId, String catalogId, String name) {
    final key = nameKey(name);
    Exercise? byName;
    for (final e in exercises) {
      if (e.id == exerciseId) continue;
      if (e.catalogId == catalogId) return e;
      if (nameKey(e.name) == key) byName ??= e;
    }
    return byName;
  }

  /// [e]'s primary muscles: the user's own if set, else the library's, else
  /// none (an untagged custom exercise, or a link the library dropped).
  List<Muscle> primaryMuscles(Exercise e, ExerciseCatalog catalog) {
    if (e.muscles.isNotEmpty) {
      return [for (final id in e.muscles) ?Muscle.byId(id)];
    }
    if (e.catalogId case final id?) {
      return catalog.byId(id)?.primary ?? const [];
    }
    // Not matched yet but already named like a library entry: it trains what
    // that entry trains, so it isn't lost from every group until matched.
    if (!e.custom) return catalog.byName(e.name)?.primary ?? const [];
    return const [];
  }

  /// The muscles [w] trains: [main] are its exercises' primary muscles and
  /// [helper] their secondary ones that aren't also main. Exercises with no
  /// muscles known (unmatched, untagged) add nothing.
  ({Set<Muscle> main, Set<Muscle> helper}) musclesOf(
    Workout w,
    ExerciseCatalog catalog,
  ) {
    final main = <Muscle>{};
    final helper = <Muscle>{};
    for (final x in w.exercises) {
      final e = exercise(x.exerciseId);
      if (e == null) continue;
      main.addAll(primaryMuscles(e, catalog));
      final lib = e.catalogId != null
          ? catalog.byId(e.catalogId!)
          : (e.custom ? null : catalog.byName(e.name));
      if (lib != null) helper.addAll(lib.secondary);
    }
    return (main: main, helper: helper.difference(main));
  }

  /// The chest and shoulder parts [e] is listed under: the user's own if set,
  /// else its library entry's. Only parts of a muscle it trains count, so an
  /// exercise retagged away from the chest isn't listed under a chest part.
  Set<MusclePart> partsOf(Exercise e, ExerciseCatalog catalog) {
    final muscles = primaryMuscles(e, catalog);
    final parts = e.parts.isNotEmpty
        ? [for (final id in e.parts) ?MusclePart.byId(id)]
        : [?catalog.byId(e.catalogId ?? '')?.part];
    return {
      for (final p in parts)
        if (muscles.contains(p.muscle)) p,
    };
  }

  /// The groups [e] trains: those of its primary muscles.
  Set<BodyGroup> groupsOf(Exercise e, ExerciseCatalog catalog) => {
    for (final m in primaryMuscles(e, catalog)) m.group,
  };

  /// The groups to offer first for a workout called [workoutName]: those
  /// its last workout under that name trained, most sets first; else the
  /// groups its words point at; else none.
  List<BodyGroup> suggestedGroups(String workoutName, ExerciseCatalog catalog) {
    if (lastNamed(workoutName) case final past?) {
      final sets = <BodyGroup, int>{};
      for (final x in past.exercises) {
        final e = exercise(x.exerciseId);
        if (e == null) continue;
        for (final g in groupsOf(e, catalog)) {
          sets[g] = (sets[g] ?? 0) + x.sets.length;
        }
      }
      if (sets.isNotEmpty) {
        return BodyGroup.values.where(sets.containsKey).toList()
          ..sort((a, b) => sets[b]!.compareTo(sets[a]!));
      }
    }
    return catalog.groupsFromName(workoutName);
  }

  /// Exercises neither linked nor marked custom: the matching list's to-do,
  /// the most sets first, then A–Z.
  List<Exercise> get unmatched {
    final sets = {for (final e in exercises) e.id: usage(e.id).sets};
    return [
      for (final e in exercises)
        if (e.catalogId == null && !e.custom) e,
    ]..sort((a, b) {
      final bySets = sets[b.id]!.compareTo(sets[a.id]!);
      return bySets != 0
          ? bySets
          : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  /// When [exerciseId] was last done, if it's in the recent workouts.
  DateTime? lastDone(String exerciseId) {
    DateTime? last;
    for (final s in sessions) {
      if (!s.exercises.any(
        (e) => e.exerciseId == exerciseId && e.sets.isNotEmpty,
      )) {
        continue;
      }
      if (last == null || s.startedAt.isAfter(last)) last = s.startedAt;
    }
    return last;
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

  /// The first workout of each day that started in [from] up to [to],
  /// oldest day first: the one whose colour stands for the day.
  List<Workout> firstOfDays(DateTime from, DateTime to) {
    final byDay = <DateTime, Workout>{};
    for (final s in sessions) {
      if (s.startedAt.isBefore(from) || !s.startedAt.isBefore(to)) continue;
      final d = DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day);
      final kept = byDay[d];
      if (kept == null || s.startedAt.isBefore(kept.startedAt)) byDay[d] = s;
    }
    return [for (final d in byDay.keys.toList()..sort()) byDay[d]!];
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
    return _with(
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
    'colours': colours,
  };

  static FitnessLog fromJson(Map<String, Object?> json) => FitnessLog(
    colours: {
      for (final e in ((json['colours'] as Map?) ?? const {}).entries)
        e.key as String: (e.value as num).toInt(),
    },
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

/// One day's workouts, newest first, for the Activities list.
class WorkoutDay {
  const WorkoutDay(this.date, this.workouts);

  /// Midnight of the day the workouts started.
  final DateTime date;
  final List<Workout> workouts;
}

/// [sessions] grouped by the day each started (a workout that runs past
/// midnight stays on its start day), newest day first.
List<WorkoutDay> groupByDay(List<Workout> sessions) {
  final days = <DateTime, List<Workout>>{};
  for (final s in sessions) {
    final d = DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day);
    (days[d] ??= []).add(s);
  }
  return [
    for (final e in days.entries)
      WorkoutDay(
        e.key,
        e.value..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
      ),
  ]..sort((a, b) => b.date.compareTo(a.date));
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

/// "72.5 lbs", or "Body weight" for 0.
String weightLabel(double lb) =>
    lb == 0 ? 'Body weight' : '${formatWeight(lb)} lbs';

/// Sets in a row at the same weight, so a workout that changed weight reads
/// as one line per weight.
class SetGroup {
  const SetGroup(this.weight, this.reps);

  final double weight;
  final List<int> reps;
}

List<SetGroup> setGroups(List<SetEntry> sets) {
  final out = <SetGroup>[];
  for (final s in sets) {
    if (out.isNotEmpty && out.last.weight == s.weight) {
      out.last.reps.add(s.reps);
    } else {
      out.add(SetGroup(s.weight, [s.reps]));
    }
  }
  return out;
}

/// "120 × 12 · 130 × 10, 10 · 132.5 × 8": weight, then the reps at it. The
/// screen says once that the numbers are lbs × reps.
String compactLine(List<SetEntry> sets) => setGroups(sets)
    .map(
      (g) =>
          '${g.weight == 0 ? 'Body weight' : formatWeight(g.weight)} × '
          '${g.reps.join(', ')}',
    )
    .join(' · ');

/// One exercise's sets with their units, so weight and reps can't be
/// mixed up: "72.5 lbs × 12, 12, 11 reps" when the weight held,
/// "120 lbs × 12 · 130 lbs × 10, 10" when it changed. For screen readers.
String notesLine(List<SetEntry> sets) {
  if (sets.isEmpty) return '';
  final groups = setGroups(sets);
  if (groups.length == 1) {
    final reps = sets.map((s) => s.reps).join(', ');
    final unit = sets.length == 1 && sets.first.reps == 1 ? 'rep' : 'reps';
    return '${weightLabel(groups.first.weight)} × $reps $unit';
  }
  return groups
      .map((g) => '${weightLabel(g.weight)} × ${g.reps.join(', ')}')
      .join(' · ');
}

/// An own exercise's name, written like the library's: each word starts with a
/// capital. The other letters stay as typed, so "EZ" and "DB" survive.
String capitalizeWords(String name) => name.replaceAllMapped(
  RegExp(r'(^|[\s\-/(])(\p{Ll})', unicode: true),
  (m) => '${m[1]}${m[2]!.toUpperCase()}',
);
