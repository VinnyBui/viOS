import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/fitness/domain/catalog.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/body_figure.dart';

import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

Workout _workout(List<String> ids) => Workout(
  id: 'w',
  name: 'Day',
  startedAt: DateTime(2026, 11, 16, 7),
  finishedAt: DateTime(2026, 11, 16, 8),
  exercises: [
    for (final id in ids)
      ExerciseSets(exerciseId: id, sets: [set('s$id', 100, 10)]),
  ],
);

void main() {
  const lat = Exercise(
    id: 'lat',
    name: 'Wide-Grip Lat Pulldown',
    catalogId: 'Wide-Grip_Lat_Pulldown',
  );
  const curl = Exercise(
    id: 'curl',
    name: 'Barbell Curl',
    catalogId: 'Barbell_Curl',
  );
  const mine = Exercise(id: 'mine', name: 'Pendulum squat');
  const tagged = Exercise(
    id: 'tag',
    name: 'My row',
    custom: true,
    muscles: ['middle back'],
  );
  final log = FitnessLog(
    exercises: const [lat, curl, mine, tagged],
    sessions: const [],
  );

  group('musclesOf', () {
    test('main are primary, helper are secondary and never also main', () {
      final m = log.musclesOf(_workout(['lat', 'curl']), fakeCatalog);
      expect(m.main, {Muscle.lats, Muscle.biceps});
      // Lat pulldown's helpers include biceps, which curl makes main.
      expect(m.helper, {Muscle.middleBack, Muscle.shoulders, Muscle.forearms});
    });

    test('an unmatched exercise adds nothing; the user\'s own tags count', () {
      expect(log.musclesOf(_workout(['mine']), fakeCatalog).main, isEmpty);
      final m = log.musclesOf(_workout(['tag']), fakeCatalog);
      expect(m.main, {Muscle.middleBack});
      expect(m.helper, isEmpty);
    });
  });

  group('workoutViews', () {
    List<BodyArt> views(Set<Muscle> main, [Set<Muscle> helper = const {}]) =>
        BodyArt.workoutViews(main: main, helper: helper);

    test('nothing lit is one grey full-body front', () {
      final v = views({});
      expect(v, hasLength(1));
      expect(v.single.fullBody, isTrue);
      expect(v.single.back, isFalse);
      expect(v.single.lit, isEmpty);
    });

    test('one side gives one view; both sides give front then back', () {
      expect(views({Muscle.chest}), hasLength(1));
      final v = views({Muscle.lats}, {Muscle.biceps});
      expect(v.map((a) => a.back), [false, true]);
    });

    test('a helper region never overrides a main one', () {
      final v = views({Muscle.chest}, {Muscle.shoulders});
      expect(v.single.lit, contains('midChest'));
      expect(v.single.helper, contains('frontDelts'));
      expect(v.single.helper.intersection(v.single.lit), isEmpty);
    });

    test('crops: one group, upper body, whole body', () {
      expect(
        views({Muscle.hamstrings}).single.crop,
        const Rect.fromLTWH(85, 380, 230, 345),
      );
      expect(views({Muscle.chest, Muscle.biceps}).single.fullBody, isFalse);
      expect(views({Muscle.chest, Muscle.quadriceps}).single.fullBody, isTrue);
    });
  });

  group('one turning body', () {
    test('regions take their group colour; helpers its tint', () {
      final v = BodyArt.workout(
        back: false,
        main: {Muscle.chest},
        helper: {Muscle.shoulders},
      );
      expect(v.fills['midChest'], bodyColor(BodyGroup.chest));
      expect(v.fills['frontDelts'], bodyTint(BodyGroup.shoulders));
      expect(
        bodyTint(BodyGroup.shoulders),
        FitnessColors.workoutTint[FitnessColors.workout.indexOf(
          bodyColor(BodyGroup.shoulders),
        )],
      );
    });

    test('both sides share one crop', () {
      final v = BodyArt.workoutViews(
        main: {Muscle.chest, Muscle.lats},
        helper: {Muscle.biceps},
      );
      expect(v, hasLength(2));
      expect(v.first.crop, v.last.crop);
      final legs = BodyArt.workoutViews(
        main: {Muscle.quadriceps, Muscle.lats},
        helper: const {},
      );
      expect(legs.first.crop, legs.last.crop);
      expect(legs.first.fullBody, isTrue);
    });

    test('the held side has more main muscles; a tie holds the front', () {
      BodyArt still(Set<Muscle> main, [Set<Muscle> helper = const {}]) =>
          BodyArt.workoutStill(main: main, helper: helper);
      expect(still({Muscle.lats, Muscle.traps, Muscle.chest}).back, isTrue);
      expect(still({Muscle.lats, Muscle.chest}).back, isFalse);
      expect(still({Muscle.chest, Muscle.biceps, Muscle.lats}).back, isFalse);
      expect(still({Muscle.chest}, {Muscle.lats}).back, isFalse);
    });
  });

  test('every colour has a tint', () {
    expect(FitnessColors.workoutTint.length, FitnessColors.workout.length);
  });
}
