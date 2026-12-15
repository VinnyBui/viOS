// Builds assets/fitness/exercises.json, the bundled exercise library, from
// free-exercise-db (public domain) at a pinned commit.
//
//   dart run dev/build_exercise_catalog.dart
//   dart run dev/build_exercise_catalog.dart --from <path to exercises.json>
//
// The download is untrusted data: every kept field is checked, and the run
// fails rather than write anything it doesn't expect. Read the output before
// committing it.
//
// Changing [sha] renames ids that changed upstream; linked exercises on
// phones and in the database keep the old ids. Don't bump it without a plan
// for that.
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

const sha = '1932bd844ae839ec2d9bcdc95be43f49636ee0d4';
const source =
    'https://raw.githubusercontent.com/yuhonas/free-exercise-db/$sha/dist/exercises.json';
const out = 'assets/fitness/exercises.json';

const keptCategories = {'strength', 'powerlifting'};
const keptEquipment = {
  'barbell',
  'dumbbell',
  'cable',
  'machine',
  'e-z curl bar',
  'body only',
  'kettlebells',
};

/// Gym staples the source files under equipment we otherwise drop, taken by
/// id, with the equipment to show for each.
const extras = {'Hyperextensions_Back_Extensions': 'body only'};

const muscles = {
  'abdominals',
  'abductors',
  'adductors',
  'biceps',
  'calves',
  'chest',
  'forearms',
  'glutes',
  'hamstrings',
  'lats',
  'lower back',
  'middle back',
  'quadriceps',
  'shoulders',
  'traps',
  'triceps',
};

final _id = RegExp(r'^[A-Za-z0-9_-]{1,120}$');
// Names the app shows: letters, digits, spaces and plain punctuation only.
final _name = RegExp(r"^[A-Za-z0-9 ,.()/&'+-]+$");

/// The database takes exercise names up to 80 characters.
const maxName = 80;

Future<void> main(List<String> args) async {
  final String raw;
  final from = args.indexOf('--from');
  if (from >= 0 && from + 1 < args.length) {
    raw = await File(args[from + 1]).readAsString();
  } else {
    final res = await http.get(Uri.parse(source));
    if (res.statusCode != 200) fail('GET $source: ${res.statusCode}');
    raw = utf8.decode(res.bodyBytes);
  }

  final all = jsonDecode(raw);
  if (all is! List) fail('expected a list');
  // Which part of the chest or shoulders each exercise works; the source
  // doesn't say, so it's sorted by hand.
  final parts =
      jsonDecode(await File('dev/exercise_parts.json').readAsString()) as Map;

  final kept = <Map<String, Object?>>[];
  final names = <String, String>{};
  final ids = <String>{};
  for (final e in all) {
    if (e is! Map) fail('expected objects');
    if (!keptCategories.contains(e['category'])) continue;
    final extra = extras[e['id']];
    final equipment = extra ?? e['equipment'];
    if (!keptEquipment.contains(equipment)) continue;

    // Neck work is left out of the library.
    if ((e['primaryMuscles'] as List?)?.contains('neck') ?? false) continue;

    final id = e['id'];
    if (id is! String || !_id.hasMatch(id)) fail('bad id: $id');
    if (!ids.add(id)) fail('duplicate id: $id');

    final name = e['name'] is String ? (e['name'] as String).trim() : null;
    if (name == null || name.isEmpty || name.length > maxName) {
      fail('bad name for $id: ${e['name']}');
    }
    if (!_name.hasMatch(name)) fail('unexpected characters in name: $name');
    final key = name.toLowerCase();
    if (names[key] case final other?) {
      fail('names collide once lowercased: $other / $id');
    }
    names[key] = id;

    List<String> muscleList(Object? v) {
      if (v is! List) fail('bad muscles for $id');
      return [
        for (final m in v)
          if (m is String && muscles.contains(m)) m else fail('$id: $m'),
      ];
    }

    final primary = muscleList(e['primaryMuscles']);
    if (primary.isEmpty) fail('no primary muscle: $id');
    final secondary = [
      for (final m in muscleList(e['secondaryMuscles']))
        if (!primary.contains(m)) m,
    ];

    final part = parts[id];
    final needsPart =
        primary.contains('chest') || primary.contains('shoulders');
    if (needsPart && part == null) fail('no part in exercise_parts.json: $id');

    kept.add({
      'id': id,
      'name': name,
      'primary': primary.toSet().toList(),
      'secondary': secondary.toSet().toList(),
      'equipment': equipment,
      'part': ?part,
    });
  }
  kept.sort(
    (a, b) => (a['name']! as String).toLowerCase().compareTo(
      (b['name']! as String).toLowerCase(),
    ),
  );

  // One entry per line keeps diffs readable at little cost in size.
  final body = StringBuffer('[\n');
  for (final (i, e) in kept.indexed) {
    body.write(jsonEncode(e));
    body.write(i == kept.length - 1 ? '\n' : ',\n');
  }
  body.write(']\n');
  final file = File(out);
  await file.parent.create(recursive: true);
  await file.writeAsString(body.toString());

  final perMuscle = <String, int>{for (final m in muscles) m: 0};
  for (final e in kept) {
    for (final m in e['primary']! as List) {
      perMuscle[m as String] = perMuscle[m]! + 1;
    }
  }
  stdout.writeln('Kept ${kept.length} of ${all.length} exercises.');
  stdout.writeln('Size: ${(await file.length()) ~/ 1024} KB');
  stdout.writeln('Per primary muscle:');
  for (final m in perMuscle.keys.toList()..sort()) {
    stdout.writeln('  ${m.padRight(12)} ${perMuscle[m]}');
  }
}

Never fail(String why) {
  stderr.writeln('build_exercise_catalog: $why');
  exit(1);
}
