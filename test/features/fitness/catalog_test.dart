import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/fitness/domain/catalog.dart';

import '../../fake_catalog.dart';

List<String> names(Iterable<CatalogExercise> es) => [
  for (final e in es) e.name,
];

void main() {
  group('parsing', () {
    test('reads entries A–Z with muscles and equipment', () {
      final e = fakeCatalog.byId('Wide-Grip_Lat_Pulldown')!;
      expect(e.name, 'Wide-Grip Lat Pulldown');
      expect(e.primary, [Muscle.lats]);
      expect(e.secondary, contains(Muscle.middleBack));
      expect(e.equipmentLabel, 'Cable');
      expect(fakeCatalog.byId('EZ-Bar_Curl')!.equipmentLabel, 'EZ bar');
      expect(fakeCatalog.byId('Chin-Up')!.equipmentLabel, 'Body weight');
      final all = names(fakeCatalog.all);
      expect(
        all,
        [...all]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
      );
    });

    test('the bundled asset parses, and every entry has a group', () {
      final catalog = ExerciseCatalog.fromJson(
        File('assets/fitness/exercises.json').readAsStringSync(),
      );
      expect(catalog.all.length, greaterThan(400));
      for (final e in catalog.all) {
        expect(e.primary, isNotEmpty, reason: e.id);
        expect(e.equipmentLabel, isNotNull, reason: e.id);
      }
    });

    test('muscles map to the six groups with friendly labels', () {
      expect(Muscle.byId('lower back'), Muscle.lowerBack);
      expect(Muscle.quadriceps.label, 'Quads');
      expect(Muscle.adductors.label, 'Inner thigh');
      expect(Muscle.traps.group, BodyGroup.back);
      expect(Muscle.glutes.group, BodyGroup.legs);
      expect({
        for (final g in BodyGroup.values) ...g.muscles,
      }, Muscle.values.toSet());
    });
  });

  group('inGroup', () {
    test('counts primary muscles only', () {
      final back = names(fakeCatalog.inGroup(BodyGroup.back));
      expect(back, contains('Wide-Grip Lat Pulldown'));
      expect(back, contains('Mixed Grip Chin'));
      // Triceps are only secondary on the bench press.
      expect(
        names(fakeCatalog.inGroup(BodyGroup.arms)),
        isNot(contains('Barbell Bench Press - Medium Grip')),
      );
    });

    test('narrows to one muscle', () {
      final lats = names(
        fakeCatalog.inGroup(BodyGroup.back, only: Muscle.lats),
      );
      expect(lats, contains('Chin-Up'));
      expect(lats, isNot(contains('Mixed Grip Chin')));
      expect(lats, isNot(contains('One-Arm Dumbbell Row')));
    });
  });

  group('search', () {
    test('"lat pulldown" finds the pulldowns, any order and case', () {
      final found = names(fakeCatalog.search('lat pulldown'));
      expect(found, [
        'Close-Grip Front Lat Pulldown',
        'One Arm Lat Pulldown',
        'Wide-Grip Lat Pulldown',
      ]);
      expect(names(fakeCatalog.search('PULLDOWN lat')), found);
      expect(names(fakeCatalog.search('lat pull downs')), found);
    });

    test('"db row" finds the dumbbell row', () {
      expect(names(fakeCatalog.search('db row')), ['One-Arm Dumbbell Row']);
    });

    test('words can be the start of a word; empty finds nothing', () {
      expect(names(fakeCatalog.search('tri push')), [
        'Triceps Pushdown',
        'Triceps Pushdown - Rope Attachment',
      ]);
      expect(fakeCatalog.search('  '), isEmpty);
    });

    test('matches works on any name, for the user\'s own exercises', () {
      expect(
        ExerciseCatalog.matches('rear delt', 'Iso cable rear delts'),
        true,
      );
      expect(ExerciseCatalog.matches('bb curl', 'Barbell curl'), true);
      expect(ExerciseCatalog.matches('ez curl', 'EZ-Bar Curl'), true);
      expect(ExerciseCatalog.matches('squat', 'Leg press'), false);
    });
  });

  group('suggest', () {
    String? suggested(String name) => fakeCatalog.suggest(name)?.exercise.name;

    test('finds the closest library entry', () {
      expect(suggested('Wide lat pulldown'), 'Wide-Grip Lat Pulldown');
      expect(suggested('RDL'), 'Romanian Deadlift');
      expect(suggested('Rope pushdown'), 'Triceps Pushdown - Rope Attachment');
      expect(suggested('Hammer curl'), 'Hammer Curls');
    });

    test('nothing close enough gives null', () {
      expect(suggested('Pendulum squat'), isNull);
      expect(suggested('Chest supported machine row'), isNull);
      expect(suggested(''), isNull);
    });

    test('the equipment in the name adds to the score', () {
      final plain = fakeCatalog.suggest('Lateral raise')!;
      final withGear = fakeCatalog.suggest('Dumbbell lateral raise')!;
      expect(plain.exercise.name, 'Side Lateral Raise');
      expect(withGear.exercise.name, 'Side Lateral Raise');
      expect(withGear.score, greaterThan(0.5));
    });

    test('says when the best entry shares its score with another', () {
      // Two 4-word pulldowns share "lat" and "pulldown".
      expect(fakeCatalog.suggestionIsTied('Lat pulldown'), isTrue);
      expect(fakeCatalog.suggestionIsTied('Wide lat pulldown'), isFalse);
      expect(fakeCatalog.suggestionIsTied('Hammer curl'), isFalse);
      expect(fakeCatalog.suggestionIsTied('Pendulum squat'), isFalse);
    });
  });

  group('groupsFromName', () {
    List<BodyGroup> groups(String n) => fakeCatalog.groupsFromName(n);

    test('reads groups, muscles and splits in the order given', () {
      expect(groups('Back and biceps'), [BodyGroup.back, BodyGroup.arms]);
      expect(groups('Push day'), [
        BodyGroup.chest,
        BodyGroup.shoulders,
        BodyGroup.arms,
      ]);
      expect(groups('Pull'), [BodyGroup.back, BodyGroup.arms]);
      expect(groups('Legs'), [BodyGroup.legs]);
      expect(groups('Quads & calves'), [BodyGroup.legs]);
      expect(groups('Lower'), [BodyGroup.legs, BodyGroup.core]);
      expect(groups('Chest, shoulders, abs'), [
        BodyGroup.chest,
        BodyGroup.shoulders,
        BodyGroup.core,
      ]);
    });

    test('"lower back" is the muscle, not the split', () {
      expect(groups('Lower back'), [BodyGroup.back]);
    });

    test('a name with no body words gives none', () {
      expect(groups('Friday'), isEmpty);
      expect(groups('Morning session'), isEmpty);
    });
  });
}
