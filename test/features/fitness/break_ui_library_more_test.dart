import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/exercise_picker.dart';
import 'package:vi_os/features/fitness/presentation/exercises_screen.dart';
import 'package:vi_os/features/fitness/presentation/match_screen.dart';
import 'package:vi_os/features/fitness/presentation/tag_sheet.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';
import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

// Second worst-case pass: sheets, the muscle screen, the open workout's list
// and "Last time", at 320dp, 130% and 200%. Layout errors are collected and
// printed (PROBLEM lines) rather than failing, so one run reports them all.
// Pictures go to build/break_ui/.

final _now = DateTime(2026, 11, 16, 18, 34);
const _long =
    'Single-arm incline dumbbell Bulgarian split squat with pause at the '
    'bottom';
const _day = 'Back, biceps, rear delts and a bit of core on a long day';

const _a = Exercise(id: 'a', name: _long);
const _b = Exercise(id: 'b', name: 'Chin-Up', catalogId: 'Chin-Up');
const _c = Exercise(id: 'c', name: 'Lat pulldown');

FitnessLog _log() {
  SetEntry s(String id, double w, int r) =>
      SetEntry(id: id, weight: w, reps: r);
  return FitnessLog(
    exercises: const [_a, _b, _c],
    sessions: [
      for (var k = 0; k < 3; k++)
        Workout(
          id: 'w$k',
          name: _day,
          startedAt: DateTime(2026, 11, 12 - 7 * k, 18),
          finishedAt: DateTime(2026, 11, 12 - 7 * k, 19),
          exercises: [
            ExerciseSets(
              exerciseId: 'a',
              sets: [
                for (var i = 0; i < 12; i++)
                  s('a$k-$i', 99999.5 - (i ~/ 2), 999),
              ],
            ),
            ExerciseSets(exerciseId: 'b', sets: [s('b$k', 0, 12)]),
            ExerciseSets(exerciseId: 'c', sets: [s('c$k', 72.5, 12)]),
          ],
        ),
    ],
  );
}

final _boundary = GlobalKey();

Future<void> _shot(WidgetTester tester, String name) async {
  final b =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await b.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/break_ui')..createSync(recursive: true);
    await File('${dir.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
}

/// Prints whatever Flutter threw since the last check.
void _check(WidgetTester t, String where) {
  Object? e;
  while ((e = t.takeException()) != null) {
    // ignore: avoid_print
    print('PROBLEM $where: ${e.toString().split('\n').first}');
  }
}

void _view(WidgetTester t, Size size, double scale) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

List<Override> _overrides([FitnessLog? log]) => [
  fitnessRepositoryProvider.overrideWithValue(
    FakeFitnessRepository(log ?? _log()),
  ),
  fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
  fitnessUserIdProvider.overrideWithValue('u'),
  fitnessClockProvider.overrideWithValue(() => _now),
  fakeCatalogOverride,
];

Future<void> _pump(WidgetTester t, Widget screen, [FitnessLog? log]) async {
  await t.pumpWidget(
    ProviderScope(
      overrides: _overrides(log),
      child: RepaintBoundary(
        key: _boundary,
        child: MaterialApp(theme: AppTheme.fitness(), home: screen),
      ),
    ),
  );
  await t.pumpAndSettle();
}

class _Host extends StatelessWidget {
  const _Host(this.open);

  final void Function(BuildContext) open;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => open(context),
        child: const Text('open'),
      ),
    ),
  );
}

Widget _picker({
  String title = 'Add exercise',
  Set<String> skip = const {},
  bool libraryOnly = false,
  String initialQuery = '',
}) => _Host(
  (context) => pickExercise(
    context,
    log: _log(),
    catalog: fakeCatalog,
    workoutName: _day,
    skip: skip,
    title: title,
    libraryOnly: libraryOnly,
    initialQuery: initialQuery,
    onDelete: (_) {},
    now: _now,
  ),
);

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.last);
  await t.pumpAndSettle();
  await t.tap(f.last);
  await t.pumpAndSettle();
}

const _sizes = <(String, Size, double)>[
  ('390', Size(390, 844), 1),
  ('320', Size(320, 640), 1),
  ('390_130', Size(390, 844), 1.3),
  ('320_200', Size(320, 640), 2),
];

Future<void> _guides(WidgetTester t, String where) async {
  for (final (name, g) in [
    ('tap48', androidTapTargetGuideline),
    ('labelled', labeledTapTargetGuideline),
    ('contrast', textContrastGuideline),
  ]) {
    final r = await g.evaluate(t);
    if (!r.passed) {
      // ignore: avoid_print
      print('PROBLEM $where $name: ${r.reason}');
    }
  }
}

void main() {
  _skipTests();
  for (final (tag, size, scale) in _sizes) {
    group('at $tag', () {
      testWidgets('open workout: log view, Last time, so-far list', (t) async {
        _view(t, size, scale);
        await t.pumpWidget(
          ProviderScope(
            overrides: [
              ..._overrides(),
              authRepositoryProvider.overrideWithValue(
                FakeAuthRepository(signedIn: true),
              ),
              financeRepositoryProvider.overrideWithValue(
                FixtureFinanceRepository(demoMonth),
              ),
              todayProvider.overrideWithValue(fixtureToday),
            ],
            child: RepaintBoundary(key: _boundary, child: const ViosApp()),
          ),
        );
        await t.pumpAndSettle();
        _check(t, 'home $tag');
        await _tap(t, find.bySemanticsLabel('Finance, switch module'));
        await _tap(t, find.text('Fitness'));
        await _tap(t, find.byTooltip('Record'));
        _check(t, 'before record $tag');
        await t.enterText(find.byType(TextField), _day);
        await t.pumpAndSettle();
        if (find.textContaining('Repeat ').evaluate().isEmpty) {
          // ignore: avoid_print
          print('PROBLEM $tag: Record has no Repeat row (out of scope)');
          return;
        }
        await _tap(t, find.textContaining('Repeat '));
        _check(t, 'log view $tag');
        await _shot(t, 'log_$tag');
        await _shot(t, 'log_before_lasttime_$tag');
        final lt = find.bySemanticsLabel(RegExp('^Last time,'));
        if (lt.evaluate().isEmpty) {
          // ignore: avoid_print
          print('PROBLEM $tag: no Last time line to open');
          return;
        }
        await _tap(t, lt);
        _check(t, 'last time $tag');
        await _shot(t, 'log_lasttime_$tag');
        // Back to the top, where the bars are.
        await t.drag(find.byType(ListView).first, const Offset(0, 3000));
        await t.pumpAndSettle();
        await _tap(t, find.bySemanticsLabel(RegExp('Show the workout')));
        _check(t, 'so far $tag');
        await _shot(t, 'sofar_$tag');
        final list = find.byType(ReorderableListView);
        // ignore: avoid_print
        print('so-far list height $tag: ${t.getSize(list).height}');
        if (tag == '390') {
          final h = t.ensureSemantics();
          // Screen readers move rows with custom actions on the row.
          final acts = <String>{};
          void walk(SemanticsNode n) {
            final data = n.getSemanticsData();
            final custom = data.customSemanticsActionIds ?? const [];
            for (final id in custom) {
              acts.add(CustomSemanticsAction.getAction(id)?.label ?? '?');
            }
            n.visitChildren((c) {
              walk(c);
              return true;
            });
          }

          walk(
            t
                .binding
                .renderViews
                .first
                .owner!
                .semanticsOwner!
                .rootSemanticsNode!,
          );
          // ignore: avoid_print
          print('so-far custom actions: $acts');
          await _guides(t, 'so far');
          h.dispose();
        }
      });

      testWidgets('picker with a long swap title and the keyboard', (t) async {
        _view(t, size, scale);
        await _pump(t, _picker(title: 'Swap $_long'));
        await _tap(t, find.text('open'));
        _check(t, 'swap title $tag');
        await _shot(t, 'swap_$tag');
        t.view.viewInsets = const FakeViewPadding(bottom: 300);
        await t.pumpAndSettle();
        _check(t, 'swap title + keyboard $tag');
        await _shot(t, 'swap_kb_$tag');
      });

      testWidgets('add exercise with the keyboard up', (t) async {
        _view(t, size, scale);
        await _pump(t, _picker());
        await _tap(t, find.text('open'));
        t.view.viewInsets = const FakeViewPadding(bottom: 300);
        await t.enterText(find.byType(TextField), 'zzz');
        await t.pumpAndSettle();
        _check(t, 'add + keyboard $tag');
        await _shot(t, 'add_kb_$tag');
      });

      testWidgets('match choices, merge, exercise sheet', (t) async {
        _view(t, size, scale);
        final log = FitnessLog(
          exercises: const [
            Exercise(
              id: 'x',
              name: 'Barbell Squat',
              catalogId: 'Barbell_Squat',
            ),
            Exercise(id: 'y', name: 'Squat barbell'),
          ],
          sessions: const [],
        );
        await _pump(t, const MatchScreen(), log);
        _check(t, 'match $tag');
        await _tap(t, find.text('Squat barbell'));
        _check(t, 'merge sheet $tag');
        await _shot(t, 'merge_$tag');
        await t.pumpWidget(const SizedBox());
        await _pump(t, const ExercisesScreen());
        await t.enterText(find.byType(TextField), 'single');
        await t.pumpAndSettle();
        await _shot(t, 'exsearch_$tag');
        if (find.text(_long).evaluate().isEmpty) {
          // ignore: avoid_print
          print('PROBLEM $tag: exercises search did not list the long name');
          return;
        }
        await _tap(t, find.text(_long));
        _check(t, 'exercise sheet $tag');
        await _shot(t, 'exsheet_$tag');
      });

      testWidgets('muscle screen: fix, a group, pick a part', (t) async {
        _view(t, size, scale);
        await _pump(
          t,
          _Host(
            (c) => showTagSheet(
              c,
              name: _long,
              initial: const ['chest', 'lats', 'triceps'],
            ),
          ),
        );
        await _tap(t, find.text('open'));
        _check(t, 'muscles $tag');
        await _shot(t, 'muscles_$tag');
        if (tag == '390' || tag == '320') {
          final h = t.ensureSemantics();
          await _guides(t, 'muscles $tag');
          h.dispose();
        }
      });
    });
  }

  testWidgets('guidelines: picker, exercises, match', (t) async {
    _view(t, const Size(390, 844), 1);
    final h = t.ensureSemantics();
    await _pump(t, _picker());
    await _tap(t, find.text('open'));
    await _guides(t, 'picker tiles');
    await _tap(t, find.text('Back'));
    await _guides(t, 'picker group');
    await _tap(t, find.text('Lats'));
    await _guides(t, 'picker list');
    await t.pumpWidget(const SizedBox());
    await _pump(t, const ExercisesScreen());
    await _guides(t, 'exercises');
    await t.pumpWidget(const SizedBox());
    await _pump(t, const MatchScreen());
    await _guides(t, 'match');
    h.dispose();
  });

  testWidgets('copy: a name already in the workout', (t) async {
    _view(t, const Size(390, 844), 1);
    await _pump(t, _picker(skip: {'c'}));
    await _tap(t, find.text('open'));
    await t.enterText(find.byType(TextField), 'Lat pulldown');
    await t.pumpAndSettle();
    await _shot(t, 'copy_in_workout');
    _texts(t, 'in workout');
  });

  testWidgets('copy: pick a match with nothing found', (t) async {
    _view(t, const Size(390, 844), 1);
    await _pump(
      t,
      _picker(
        libraryOnly: true,
        initialQuery: 'Iso cable rear delts',
        title: 'Pick a match',
      ),
    );
    await _tap(t, find.text('open'));
    await _shot(t, 'copy_library_none');
    _texts(t, 'library none');
  });
}

// Kept as a regression probe: tapping Skip while editing a custom exercise's
// muscles must not wipe them.
void _skipTests() {
  testWidgets('Skip on a custom exercise\'s muscles keeps them', (t) async {
    _view(t, const Size(390, 844), 1);
    const mine = Exercise(
      id: 'm',
      name: 'Rope Face Pull',
      custom: true,
      muscles: ['lats', 'traps'],
    );
    await _pump(
      t,
      const ExercisesScreen(),
      const FitnessLog(exercises: [mine], sessions: []),
    );
    await _tap(t, find.text('Back'));
    await _tap(t, find.text('Traps'));
    await _tap(t, find.text('Rope Face Pull'));
    await _tap(t, find.bySemanticsLabel(RegExp('^Muscles,')));
    expect(find.text('Skip'), findsNothing);
    await _tap(t, find.text('Cancel'));
    _texts(t, 'after cancel');
    expect(find.text('Rope Face Pull'), findsOneWidget, reason: 'tags wiped');
  });
}

void _texts(WidgetTester t, String where) {
  final all = [for (final w in t.widgetList<Text>(find.byType(Text))) w.data];
  // ignore: avoid_print
  print('TEXT $where: ${all.nonNulls.join(' | ')}');
}
