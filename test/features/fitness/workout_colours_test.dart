import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';

import '../../fake_fitness.dart';

Workout _w(String id, String name, DateTime at, {int minutes = 60}) => Workout(
  id: id,
  name: name,
  startedAt: at,
  finishedAt: at.add(Duration(minutes: minutes)),
  exercises: [
    ExerciseSets(exerciseId: 'bench', sets: [set('$id-a', 100, 5)]),
  ],
);

FitnessLog _log(List<Workout> sessions) =>
    FitnessLog(exercises: const [bench], sessions: sessions);

double _luminance(Color c) => c.computeLuminance();

double _contrast(Color a, Color b) {
  final hi = max(_luminance(a), _luminance(b));
  final lo = min(_luminance(a), _luminance(b));
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('every workout colour holds the ground glyph at 3:1', () {
    for (final c in FitnessColors.workout) {
      expect(_contrast(c, NightColors.ground), greaterThanOrEqualTo(3));
    }
  });

  test('no workout colour is recording red', () {
    for (final c in FitnessColors.workout) {
      expect(c, isNot(FitnessColors.record));
    }
  });

  test('a name keeps one colour, ignoring case and edge spaces', () {
    final log = _log([
      _w('a', 'Back day', DateTime(2026, 11, 1, 9)),
      _w('b', ' back DAY ', DateTime(2026, 11, 3, 9)),
      _w('c', 'Legs', DateTime(2026, 11, 5, 9)),
    ]).withColours();
    expect(log.colourOf('Back day'), log.colourOf('  BACK day'));
    expect(log.colourOf('Back day'), 0);
    expect(log.colourOf('Legs'), 1);
    expect(log.colours.length, 2);
  });

  test('colours repeat in order of first use after ten names', () {
    final log = _log([
      for (var i = 0; i < 12; i++)
        _w('w$i', 'Name $i', DateTime(2026, 11, 1 + i, 9)),
    ]).withColours();
    expect(
      [for (var i = 0; i < 12; i++) log.colourOf('Name $i')],
      [
        0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0, 1, //
      ],
    );
  });

  test('a stored colour does not shift when older workouts are deleted', () {
    final log = _log([
      _w('a', 'Back day', DateTime(2026, 11, 1, 9)),
      _w('b', 'Legs', DateTime(2026, 11, 3, 9)),
    ]).withColours();
    expect(log.without('a').colourOf('Legs'), 1);
  });

  test('renaming to a new name keeps the colour', () {
    final log = _log([
      _w('a', 'Back day', DateTime(2026, 11, 1, 9)),
      _w('b', 'Legs', DateTime(2026, 11, 3, 9)),
    ]).withColours();
    final renamed = log.renamed('b', 'Leg day');
    expect(renamed.colourOf('Leg day'), 1);
    expect(renamed.colours['leg day'], 1);
  });

  test('renaming to a name that has a colour takes that colour', () {
    final log = _log([
      _w('a', 'Back day', DateTime(2026, 11, 1, 9)),
      _w('b', 'Legs', DateTime(2026, 11, 3, 9)),
    ]).withColours();
    final renamed = log.renamed('b', 'back DAY');
    expect(renamed.session('b')!.name, 'back DAY');
    expect(renamed.colourOf('back DAY'), 0);
  });

  test('colours survive the offline cache', () {
    final log = _log([_w('a', 'Back day', DateTime(2026, 11, 1, 9))])
        .withColours();
    expect(FitnessLog.fromJson(log.toJson()).colours, {'back day': 0});
  });

  test('days group by start, newest first, with their totals', () {
    final days = groupByDay([
      _w('a', 'Late', DateTime(2026, 11, 2, 23, 30), minutes: 90),
      _w('b', 'Morning', DateTime(2026, 11, 2, 7), minutes: 45),
      _w('c', 'Earlier', DateTime(2026, 11, 1, 9)),
    ]);
    expect([for (final d in days) d.date.day], [2, 1]);
    // The 23:30 workout runs past midnight and still counts on the 2nd.
    expect([for (final w in days.first.workouts) w.id], ['a', 'b']);
  });

  test('the first workout of a day stands for it', () {
    final log = _log([
      _w('a', 'Late', DateTime(2026, 11, 2, 19)),
      _w('b', 'Morning', DateTime(2026, 11, 2, 7)),
      _w('c', 'Other day', DateTime(2026, 11, 4, 9)),
      _w('d', 'Out of range', DateTime(2026, 12, 1, 9)),
    ]);
    final firsts = log.firstOfDays(DateTime(2026, 11), DateTime(2026, 12));
    expect([for (final w in firsts) w.id], ['b', 'c']);
  });

  test('a workout renamed to a new name saves its colour once', () async {
    final repo = FakeFitnessRepository(
      _log([
        _w('a', 'Back day', DateTime(2026, 11, 1, 9)),
        _w('b', 'Legs', DateTime(2026, 11, 3, 9)),
      ]),
    );
    final container = ProviderContainer(
      overrides: [
        fitnessRepositoryProvider.overrideWithValue(repo),
        fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
        fitnessUserIdProvider.overrideWithValue('test-user'),
      ],
    );
    addTearDown(container.dispose);

    await container.read(fitnessLogProvider.future);
    expect(repo.colours, {'back day': 0, 'legs': 1});

    await container.read(fitnessLogProvider.notifier).rename('b', 'Leg day');
    expect(repo.colours['leg day'], 1);
    expect(container.read(fitnessLogProvider).value!.colourOf('Leg day'), 1);
  });
}
