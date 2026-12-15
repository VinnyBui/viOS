import 'dart:convert';

/// The muscles the exercise library knows. [id] is the library's word, which
/// is also what `fitness_exercises.muscles` stores.
enum Muscle {
  abdominals('abdominals', 'Abs'),
  abductors('abductors', 'Outer thigh'),
  adductors('adductors', 'Inner thigh'),
  biceps('biceps', 'Biceps'),
  calves('calves', 'Calves'),
  chest('chest', 'Chest'),
  forearms('forearms', 'Forearms'),
  glutes('glutes', 'Glutes'),
  hamstrings('hamstrings', 'Hamstrings'),
  lats('lats', 'Lats'),
  lowerBack('lower back', 'Lower back'),
  middleBack('middle back', 'Middle back'),
  quadriceps('quadriceps', 'Quads'),
  shoulders('shoulders', 'Shoulders'),
  traps('traps', 'Traps'),
  triceps('triceps', 'Triceps');

  const Muscle(this.id, this.label);

  final String id;
  final String label;

  static Muscle? byId(String id) {
    for (final m in values) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// The group this muscle belongs to.
  BodyGroup get group =>
      BodyGroup.values.firstWhere((g) => g.muscles.contains(this));
}

/// A finer split of the chest and shoulders than the muscle list has.
enum MusclePart {
  upperChest('upper chest', 'Upper', Muscle.chest),
  midChest('mid chest', 'Mid', Muscle.chest),
  lowerChest('lower chest', 'Lower', Muscle.chest),
  frontDelts('front delts', 'Front delts', Muscle.shoulders),
  sideDelts('side delts', 'Side delts', Muscle.shoulders),
  rearDelts('rear delts', 'Rear delts', Muscle.shoulders);

  const MusclePart(this.id, this.label, this.muscle);

  final String id;
  final String label;
  final Muscle muscle;

  static MusclePart? byId(String? id) {
    for (final p in values) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// The six tiles the exercise picker opens on. An exercise belongs to a group
/// when one of its primary muscles is in it.
enum BodyGroup {
  back('Back', [
    Muscle.lats,
    Muscle.middleBack,
    Muscle.lowerBack,
    Muscle.traps,
  ]),
  chest('Chest', [Muscle.chest]),
  shoulders('Shoulders', [Muscle.shoulders]),
  arms('Arms', [Muscle.biceps, Muscle.triceps, Muscle.forearms]),
  legs('Legs', [
    Muscle.quadriceps,
    Muscle.hamstrings,
    Muscle.glutes,
    Muscle.calves,
    Muscle.adductors,
    Muscle.abductors,
  ]),
  core('Core', [Muscle.abdominals]);

  const BodyGroup(this.label, this.muscles);

  final String label;
  final List<Muscle> muscles;
}

/// One entry of the bundled exercise library.
class CatalogExercise {
  const CatalogExercise({
    required this.id,
    required this.name,
    required this.primary,
    this.secondary = const [],
    this.equipment,
    this.part,
  });

  final String id;

  /// The library's name, Title Case ("Wide-Grip Lat Pulldown").
  final String name;
  final List<Muscle> primary;
  final List<Muscle> secondary;

  /// The library's word: "barbell", "e-z curl bar", "body only"…
  final String? equipment;

  /// Set for chest and shoulder exercises only.
  final MusclePart? part;

  /// "Barbell", "EZ bar", "Body weight"…; null when there's no equipment.
  String? get equipmentLabel => switch (equipment) {
    'barbell' => 'Barbell',
    'dumbbell' => 'Dumbbell',
    'cable' => 'Cable',
    'machine' => 'Machine',
    'e-z curl bar' => 'EZ bar',
    'body only' => 'Body weight',
    'kettlebells' => 'Kettlebell',
    _ => null,
  };

  Set<BodyGroup> get groups => {for (final m in primary) m.group};

  static CatalogExercise fromJson(Map<String, Object?> json) {
    List<Muscle> muscles(Object? v) => [
      for (final m in (v as List?) ?? const []) ?Muscle.byId(m as String),
    ];
    return CatalogExercise(
      id: json['id']! as String,
      name: json['name']! as String,
      primary: muscles(json['primary']),
      secondary: muscles(json['secondary']),
      equipment: json['equipment'] as String?,
      part: MusclePart.byId(json['part'] as String?),
    );
  }
}

/// The bundled exercise library: the same read-only list for every user.
class ExerciseCatalog {
  ExerciseCatalog(Iterable<CatalogExercise> entries)
    : all = List.unmodifiable(
        [
          ...entries,
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      ) {
    for (final e in all) {
      _byId[e.id] = e;
      _byName[e.name.trim().toLowerCase()] = e;
      _tokens[e.id] = _tokenSet(e.name);
    }
  }

  /// Parses the asset: a JSON list of `{id, name, primary, secondary,
  /// equipment}`.
  factory ExerciseCatalog.fromJson(String json) => ExerciseCatalog([
    for (final e in jsonDecode(json) as List)
      CatalogExercise.fromJson((e as Map).cast<String, Object?>()),
  ]);

  static final empty = ExerciseCatalog(const []);

  /// Every entry, A–Z.
  final List<CatalogExercise> all;
  final _byId = <String, CatalogExercise>{};
  final _byName = <String, CatalogExercise>{};
  final _tokens = <String, Set<String>>{};

  CatalogExercise? byId(String id) => _byId[id];

  /// The entry called [name], ignoring case and edge spaces.
  CatalogExercise? byName(String name) => _byName[name.trim().toLowerCase()];

  /// Entries with a primary muscle in [group] (or exactly [only]), A–Z.
  List<CatalogExercise> inGroup(BodyGroup group, {Muscle? only}) => [
    for (final e in all)
      if (e.primary.any(
        (m) => only == null ? group.muscles.contains(m) : m == only,
      ))
        e,
  ];

  /// Entries whose name has every word of [query] (a word may be the start
  /// of a name's word), in any order, A–Z. Case, hyphens and plurals don't
  /// matter and gym shorthand is understood ("db row").
  List<CatalogExercise> search(String query) {
    final q = tokens(query);
    if (q.isEmpty) return const [];
    return [
      for (final e in all)
        if (_matchesTokens(q, _tokens[e.id]!)) e,
    ];
  }

  /// Whether [name] matches [query] the way [search] does; for searching the
  /// user's own exercises alongside the library.
  static bool matches(String query, String name) {
    final q = tokens(query);
    return q.isNotEmpty && _matchesTokens(q, _tokenSet(name));
  }

  static bool _matchesTokens(List<String> query, Set<String> name) =>
      query.every((t) => name.any((n) => n.startsWith(t)));

  /// The closest entry to the user's own exercise name, or null when nothing
  /// is close enough (a score of 0.5 or less).
  ///
  /// The score is the Dice coefficient of the two names' word sets, plus 0.1
  /// when the user's name mentions the entry's equipment. Ties go to the
  /// shorter name, then A–Z.
  ({CatalogExercise exercise, double score})? suggest(String userName) {
    final mine = _tokenSet(userName);
    if (mine.isEmpty) return null;
    ({CatalogExercise exercise, double score})? best;
    for (final e in all) {
      final score = _score(mine, e);
      if (score == 0) continue;
      if (best == null ||
          score > best.score ||
          (score == best.score &&
              _tokens[e.id]!.length < _tokens[best.exercise.id]!.length)) {
        best = (exercise: e, score: score);
      }
    }
    return best != null && best.score > 0.5 ? best : null;
  }

  /// Whether [suggest]'s pick shares its score with another entry, so it's
  /// one of several equally close ones rather than a clear match.
  bool suggestionIsTied(String userName) {
    final best = suggest(userName);
    if (best == null) return false;
    final mine = _tokenSet(userName);
    var same = 0;
    for (final e in all) {
      if (_score(mine, e) == best.score) same++;
    }
    return same > 1;
  }

  double _score(Set<String> mine, CatalogExercise e) {
    final theirs = _tokens[e.id]!;
    final shared = mine.intersection(theirs).length;
    if (shared == 0) return 0;
    var score = 2 * shared / (mine.length + theirs.length);
    final gear = _equipmentWords[e.equipment];
    if (gear != null && gear.any(mine.contains)) score += 0.1;
    return score;
  }

  static const _equipmentWords = {
    'barbell': {'barbell'},
    'dumbbell': {'dumbbell'},
    'cable': {'cable'},
    'machine': {'machine'},
    'e-z curl bar': {'ez'},
    'body only': {'body', 'bodyweight'},
    'kettlebells': {'kettlebell'},
  };

  /// The groups a workout name points at, in the order the name gives them:
  /// group and muscle words ("back", "lats", "quads") and common splits
  /// ("push", "pull", "legs", "upper", "lower").
  List<BodyGroup> groupsFromName(String workoutName) {
    final words = tokens(workoutName);
    final out = <BodyGroup>{};
    for (var i = 0; i < words.length; i++) {
      // Two-word muscles first, so "lower back" isn't read as the split.
      if (i + 1 < words.length) {
        final pair = _pairWords['${words[i]} ${words[i + 1]}'];
        if (pair != null) {
          out.add(pair);
          i++;
          continue;
        }
      }
      out.addAll(_nameWords[words[i]] ?? const []);
    }
    return out.toList();
  }

  static const _pairWords = {
    'lower back': BodyGroup.back,
    'middle back': BodyGroup.back,
    'upper back': BodyGroup.back,
    'inner thigh': BodyGroup.legs,
    'outer thigh': BodyGroup.legs,
  };

  // Words as [tokens] leaves them (plural "s" dropped past three letters).
  static const _nameWords = <String, List<BodyGroup>>{
    'back': [BodyGroup.back],
    'lat': [BodyGroup.back],
    'trap': [BodyGroup.back],
    'chest': [BodyGroup.chest],
    'pec': [BodyGroup.chest],
    'shoulder': [BodyGroup.shoulders],
    'delt': [BodyGroup.shoulders],
    'arm': [BodyGroup.arms],
    'bicep': [BodyGroup.arms],
    'tricep': [BodyGroup.arms],
    'forearm': [BodyGroup.arms],
    'leg': [BodyGroup.legs],
    'quad': [BodyGroup.legs],
    'quadricep': [BodyGroup.legs],
    'hamstring': [BodyGroup.legs],
    'glute': [BodyGroup.legs],
    'calf': [BodyGroup.legs],
    'calve': [BodyGroup.legs],
    'adductor': [BodyGroup.legs],
    'abductor': [BodyGroup.legs],
    'core': [BodyGroup.core],
    'abs': [BodyGroup.core],
    'abdominal': [BodyGroup.core],
    'push': [BodyGroup.chest, BodyGroup.shoulders, BodyGroup.arms],
    'pull': [BodyGroup.back, BodyGroup.arms],
    'upper': [
      BodyGroup.back,
      BodyGroup.chest,
      BodyGroup.shoulders,
      BodyGroup.arms,
    ],
    'lower': [BodyGroup.legs, BodyGroup.core],
  };

  /// [text] as words for matching: lowercase, split on anything that isn't a
  /// letter or digit, gym shorthand spelled out, and a plural "s" dropped
  /// from words longer than three letters.
  static List<String> tokens(String text) {
    final raw = text
        .toLowerCase()
        .split(_notWord)
        .where((t) => t.isNotEmpty)
        .toList();
    final out = <String>[];
    for (var i = 0; i < raw.length; i++) {
      final t = raw[i];
      final next = i + 1 < raw.length ? raw[i + 1] : null;
      // "pull down" and "pulldown" are one word; so are "e-z" and "ez".
      if ((t == 'pull' || t == 'push') && _isDown(next)) {
        out.add('${t}down');
        i++;
        continue;
      }
      if (t == 'e' && next == 'z') {
        out.add('ez');
        i++;
        continue;
      }
      out.addAll(_synonyms[t] ?? [_singular(t)]);
    }
    return out;
  }

  static bool _isDown(String? t) => t == 'down' || t == 'downs';

  static Set<String> _tokenSet(String text) => tokens(text).toSet();

  static String _singular(String t) =>
      t.length > 3 && t.endsWith('s') ? t.substring(0, t.length - 1) : t;

  static final _notWord = RegExp(r'[^a-z0-9]+');

  static const _synonyms = {
    'db': ['dumbbell'],
    'bb': ['barbell'],
    'rdl': ['romanian', 'deadlift'],
    'ohp': ['overhead', 'pres'],
    'bw': ['body', 'only'],
  };
}
