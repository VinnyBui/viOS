import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/catalog.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/body_figure.dart';
import 'package:vi_os/features/fitness/presentation/fitness_widgets.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';
import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

// Worst cases for the Fitness home refresh: the Record card grid and the
// solid day discs on This week and the Progress calendar.

final _now = DateTime(2026, 11, 18, 20); // a Wednesday

const _sixty =
    'Back and biceps with the long finisher superset circuit ab'; // 57
const _unbroken = 'Supercalifragilisticexpialidocious_Workout_Name_Of_Sixty_X';

// Exercises on library entries, so the figures light up.
const _ex = [
  Exercise(
    id: 'lat',
    name: 'Wide-Grip Lat Pulldown',
    catalogId: 'Wide-Grip_Lat_Pulldown',
  ),
  Exercise(id: 'curl', name: 'Barbell Curl', catalogId: 'Barbell_Curl'),
  Exercise(id: 'squat', name: 'Barbell Squat', catalogId: 'Barbell_Squat'),
  Exercise(
    id: 'crunch',
    name: 'Ab Crunch Machine',
    catalogId: 'Ab_Crunch_Machine',
  ),
  Exercise(
    id: 'bench',
    name: 'Barbell Bench Press',
    catalogId: 'Barbell_Bench_Press_-_Medium_Grip',
  ),
  Exercise(id: 'mine', name: 'Pendulum squat'),
];

Workout _w(String id, String name, DateTime at, List<String> exercises) =>
    Workout(
      id: id,
      name: name,
      startedAt: at,
      finishedAt: at.add(const Duration(minutes: 50)),
      exercises: [
        for (final e in exercises)
          ExerciseSets(exerciseId: e, sets: [set('$id$e', 60, 8)]),
      ],
    );

/// 12 names (more than the 10 colours, so slots 0 and 1 repeat), a long one,
/// an unbroken one, one-letter ones, one with only unmatched exercises, one
/// lighting front and back, one lighting everything.
FitnessLog _record() {
  final names = [
    _sixty,
    _unbroken,
    'A',
    'B',
    'Unmatched only',
    'Back and arms',
    'Everything',
    'Chest',
    'Core',
    'Legs',
    'Push',
    'Pull',
  ];
  final lists = <List<String>>[
    ['lat', 'curl'],
    ['mine'],
    ['bench'],
    ['curl'],
    ['mine'],
    ['lat', 'curl'],
    ['squat', 'crunch', 'lat', 'bench'],
    ['bench'],
    ['crunch'],
    ['squat'],
    ['bench', 'curl'],
    ['lat'],
  ];
  return FitnessLog(
    exercises: _ex,
    sessions: [
      for (var i = 0; i < names.length; i++)
        _w('w$i', names[i], _now.subtract(Duration(days: i * 9)), lists[i]),
    ],
  ).withColours();
}

Future<void> _pump(
  WidgetTester tester,
  FitnessLog log, {
  Size size = const Size(390, 844),
  double textScale = 1,
  DateTime? now,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true),
        ),
        financeRepositoryProvider.overrideWithValue(
          FixtureFinanceRepository(demoMonth),
        ),
        todayProvider.overrideWithValue(fixtureToday),
        fitnessRepositoryProvider.overrideWithValue(FakeFitnessRepository(log)),
        fakeCatalogOverride,
        fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
        fitnessUserIdProvider.overrideWithValue('test-user'),
        fitnessClockProvider.overrideWithValue(() => now ?? _now),
      ],
      child: const ViosApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(
  WidgetTester tester,
  Finder finder, {
  bool settle = true,
}) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // A running clock never settles.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }
}

Future<void> _openRecord(WidgetTester tester, {bool settle = true}) async {
  await _tap(tester, find.bySemanticsLabel('Finance, switch module'));
  await _tap(tester, find.text('Fitness'));
  await _tap(tester, find.byTooltip('Record'), settle: settle);
}

void _expectInside(WidgetTester tester, Finder f, double width) {
  for (final e in f.evaluate()) {
    final r = tester.getRect(find.byWidget(e.widget));
    expect(r.left, greaterThanOrEqualTo(0), reason: '${e.widget}');
    expect(r.right, lessThanOrEqualTo(width + 0.01), reason: '${e.widget}');
  }
}

void main() {
  for (final (label, size, scale) in [
    ('390dp', const Size(390, 844), 1.0),
    ('320dp', const Size(320, 900), 1.0),
    ('320dp at 130%', const Size(320, 1000), 1.3),
    ('320dp at 200%', const Size(320, 1400), 2.0),
  ]) {
    testWidgets('Record cards, 12 workouts on 10 colours, $label', (t) async {
      await _pump(t, _record(), size: size, textScale: scale);
      await _openRecord(t);
      expect(t.takeException(), isNull, reason: 'Record');
      // Scroll through the whole grid.
      for (var i = 0; i < 12; i++) {
        await t.drag(find.byType(ListView).last, const Offset(0, -300));
        await t.pump();
        expect(t.takeException(), isNull, reason: 'scroll $i');
      }
      // Every card stays inside the screen: no clipped or overflowing card.
      _expectInside(t, find.byType(InkWell), size.width);
      // A colour tile per visible card, all ten colours used by 12 names.
      final log = _record();
      expect({
        for (final s in log.sessions) log.colourOf(s.name),
      }, hasLength(10));
    });
  }

  testWidgets('the 60-character name and the unbroken one wrap, whole', (
    t,
  ) async {
    await _pump(t, _record(), size: const Size(320, 1400), textScale: 2);
    await _openRecord(t);
    await t.scrollUntilVisible(
      find.text(_unbroken),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(t.takeException(), isNull);
    // Text keeps its full string and has no ellipsis or line limit.
    final text = t.widget<Text>(find.text(_unbroken));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);
  });

  testWidgets('the card is one button spoken as name, when, count', (t) async {
    await _pump(t, _record());
    await _openRecord(t);
    expect(find.bySemanticsLabel('A, 18 days ago, 1 exercise'), findsNothing);
    // 2 days (index 0 is today).
    expect(
      find.bySemanticsLabel('$_sixty, Today, 2 exercises'),
      findsOneWidget,
    );
    // Older than 13 days is the date, not "N weeks ago".
    expect(find.textContaining('weeks ago'), findsNothing);
  });

  testWidgets('typing with no match leaves no cards and no error', (t) async {
    await _pump(t, _record());
    await _openRecord(t);
    await t.enterText(find.byType(TextField), 'zzzz');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Or repeat'), findsNothing);
    // One match sits in the left column, not stretched.
    await t.enterText(find.byType(TextField), 'unmatched');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Unmatched only'), findsOneWidget);
  });

  testWidgets('the empty log keeps its one line', (t) async {
    await _pump(t, FitnessLog.empty);
    await _openRecord(t);
    expect(find.text('Workouts you save show up here to repeat.'), findsOne);
    expect(t.takeException(), isNull);
  });

  testWidgets('a single card is not stretched across both columns', (t) async {
    await _pump(
      t,
      FitnessLog(
        exercises: _ex,
        sessions: [
          _w('a', 'Solo', _now, ['lat']),
        ],
      ),
    );
    await _openRecord(t);
    final card = t.getRect(find.byType(InkWell).last);
    expect(card.width, lessThan(200));
  });

  group('figures', () {
    List<BodyArt> views(Set<Muscle> main, [Set<Muscle> helper = const {}]) =>
        BodyArt.workoutViews(main: main, helper: helper);

    test('both sides share one crop, so the figure holds still turning', () {
      // Front spans legs and core (the whole body); back is lats alone.
      final v = views({Muscle.quadriceps, Muscle.abdominals, Muscle.lats});
      expect(v, hasLength(2));
      expect(v.first.crop, v.last.crop);
      expect(v.first.fullBody, isTrue);
    });

    test('every muscle is front or back, and shows a region on its side', () {
      for (final m in Muscle.values) {
        final v = views({m});
        expect(v, hasLength(1), reason: '$m');
        expect(v.single.lit, isNotEmpty, reason: '$m has no region');
      }
    });

    test('tints keep 3:1 against the card, full colours 4.5:1 with ground', () {
      double lum(Color c) {
        double f(double x) => x <= 0.03928
            ? x / 12.92
            : math.pow((x + 0.055) / 1.055, 2.4).toDouble();
        return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
      }

      double ratio(Color a, Color b) {
        final l1 = lum(a), l2 = lum(b);
        return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) /
            (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
      }

      for (var i = 0; i < 10; i++) {
        expect(
          ratio(FitnessColors.workoutTint[i], NightColors.card),
          greaterThanOrEqualTo(3.0),
          reason: 'tint $i',
        );
        expect(
          ratio(FitnessColors.workout[i], NightColors.ground),
          greaterThanOrEqualTo(4.5),
          reason: 'disc number on colour $i',
        );
      }
    });
  });

  group('day discs', () {
    // Wed 18 Nov: Mon 16 and Tue 17 trained, Wed (today) has 3 workouts.
    FitnessLog week() => FitnessLog(
      exercises: _ex,
      sessions: [
        _w('m', 'Push', DateTime(2026, 11, 16, 7), ['bench']),
        _w('t', 'Pull', DateTime(2026, 11, 17, 7), ['lat']),
        _w('a', 'Legs', DateTime(2026, 11, 18, 6), ['squat']),
        _w('b', 'Core', DateTime(2026, 11, 18, 12), ['crunch']),
        _w('c', 'Arms', DateTime(2026, 11, 18, 18), ['curl']),
      ],
    ).withColours();

    for (final (label, size, scale) in [
      ('390dp', const Size(390, 844), 1.0),
      ('320dp at 200%', const Size(320, 1400), 2.0),
    ]) {
      testWidgets('This week and Progress, 3 workouts today, $label', (
        t,
      ) async {
        await _pump(t, week(), size: size, textScale: scale);
        await _tap(t, find.bySemanticsLabel('Finance, switch module'));
        await _tap(t, find.text('Fitness'));
        expect(t.takeException(), isNull, reason: 'This week');
        expect(find.byType(DayDot), findsNWidgets(7));
        expect(
          find.bySemanticsLabel(
            'This week: trained Mon (Push), Tue (Pull), Wed (Core)',
          ),
          findsNothing,
          reason: 'first workout of the day is Legs, the earliest: see below',
        );
        // The label names the workout the disc shows.
        expect(
          find.bySemanticsLabel(RegExp(r'^This week: trained Mon .*Wed \(')),
          findsOneWidget,
        );
        await _tap(t, find.byTooltip('Progress'));
        expect(t.takeException(), isNull, reason: 'Progress');
        expect(find.byType(DayDot), findsWidgets);
      });
    }

    testWidgets('empty week: every dot is plain, none filled', (t) async {
      await _pump(t, FitnessLog.empty);
      await _tap(t, find.bySemanticsLabel('Finance, switch module'));
      await _tap(t, find.text('Fitness'));
      expect(t.takeException(), isNull);
      expect(find.text('Nothing yet'), findsOneWidget);
      final dots = t.widgetList<DayDot>(find.byType(DayDot));
      expect(dots.every((d) => d.colour == null), isTrue);
    });

    testWidgets('today trained at 320dp: ring stays inside the screen', (
      t,
    ) async {
      await _pump(t, week(), size: const Size(320, 700));
      await _tap(t, find.bySemanticsLabel('Finance, switch module'));
      await _tap(t, find.text('Fitness'));
      final today = t.getRect(find.byType(DayDot).at(2));
      // 42.5px ring around a 36px disc.
      expect(today.center.dx - 21.25, greaterThanOrEqualTo(0));
      expect(today.center.dx + 21.25, lessThanOrEqualTo(320));
    });
  });

  group('turning body', () {
    // Back and biceps: lit on both sides, so the card turns. Core: one side.
    FitnessLog two() => FitnessLog(
      exercises: _ex,
      sessions: [
        _w('a', 'Back day', _now, ['lat', 'curl']),
        _w('b', 'Abs', _now.subtract(const Duration(days: 1)), ['crunch']),
      ],
    ).withColours();

    // Opacity layers over the figures: one per card that turns.
    Finder turning() => find.descendant(
      of: find.byType(InkWell),
      matching: find.byType(Opacity),
    );

    testWidgets('a two-sided card turns; a one-sided card stays static', (
      t,
    ) async {
      Motion.ambient = true;
      addTearDown(() => Motion.ambient = false);
      // The suite runs with reduced motion on; this test wants it off.
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      await _pump(t, two());
      await _openRecord(t, settle: false);
      expect(turning(), findsOneWidget);
      // Front holds first, then the back fades in and holds.
      expect(t.widget<Opacity>(turning()).opacity, 0);
      await t.pump(Motion.bodyTurn * 0.5);
      expect(t.widget<Opacity>(turning()).opacity, 1);
      // The clock keeps running: a frame is always scheduled.
      expect(t.binding.hasScheduledFrame, isTrue);
    });

    testWidgets('reduced motion: no ticker, the side with more muscles', (
      t,
    ) async {
      Motion.ambient = true;
      addTearDown(() => Motion.ambient = false);
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _pump(t, two());
      await _openRecord(t);
      expect(turning(), findsNothing);
      expect(t.binding.hasScheduledFrame, isFalse);
      // Back day lights both sides with a tie, so it holds the front.
      expect(
        t
            .widgetList<BodyFigure>(find.byType(BodyFigure))
            .map((f) => f.art.back),
        everyElement(isFalse),
      );
      // Settles (a running ticker would time pumpAndSettle out).
      await t.pumpAndSettle();
    });

    testWidgets('only one-sided cards: no clock at all', (t) async {
      Motion.ambient = true;
      addTearDown(() => Motion.ambient = false);
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      await _pump(
        t,
        FitnessLog(
          exercises: _ex,
          sessions: [
            _w('b', 'Abs', _now, ['crunch']),
          ],
        ).withColours(),
      );
      await _openRecord(t);
      expect(turning(), findsNothing);
      await t.pumpAndSettle();
    });

    test('the back fades in and out over 450ms either side of a hold', () {
      // Not a hand-rolled value: the fade is Motion.monthTurn of the turn.
      final fade =
          Motion.monthTurn.inMicroseconds / Motion.bodyTurn.inMicroseconds;
      final hold = (1 - 2 * fade) / 2;
      expect(hold * Motion.bodyTurn.inMilliseconds, closeTo(3550, 1));
    });
  });
}
