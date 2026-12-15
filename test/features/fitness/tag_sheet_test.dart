import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/catalog.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/exercises_screen.dart';
import 'package:vi_os/features/fitness/presentation/match_screen.dart';
import 'package:vi_os/features/fitness/presentation/tag_sheet.dart';

import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

/// Opens the muscle screen from a button and keeps what it gave back.
class _Host extends StatefulWidget {
  const _Host({this.initial = const [], this.parts = const {}});

  final List<String> initial;
  final Set<MusclePart> parts;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  MuscleTags? tags;
  var closed = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () async {
          final picked = await showTagSheet(
            context,
            name: 'Cable fly',
            initial: widget.initial,
            parts: widget.parts,
          );
          setState(() {
            tags = picked;
            closed = true;
          });
        },
        child: const Text('open'),
      ),
    ),
  );
}

Future<void> _tap(WidgetTester t, String text) async {
  final f = find.text(text);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<FakeFitnessRepository> _pump(
  WidgetTester t,
  Widget home, {
  FitnessLog log = FitnessLog.empty,
  Size size = const Size(390, 844),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repo = FakeFitnessRepository(log);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        fitnessRepositoryProvider.overrideWithValue(repo),
        fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
        fitnessUserIdProvider.overrideWithValue('u'),
        fitnessClockProvider.overrideWithValue(() => DateTime(2026, 11, 18)),
        fakeCatalogOverride,
      ],
      child: MaterialApp(theme: AppTheme.fitness(), home: home),
    ),
  );
  await t.pumpAndSettle();
  return repo;
}

Future<_HostState> _open(
  WidgetTester t, {
  List<String> initial = const [],
  Set<MusclePart> parts = const {},
  Size size = const Size(390, 844),
}) async {
  await _pump(
    t,
    _Host(initial: initial, parts: parts),
    size: size,
  );
  await _tap(t, 'open');
  return t.state<_HostState>(find.byType(_Host, skipOffstage: false));
}

bool _canSave(WidgetTester t) =>
    t
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
        .onPressed !=
    null;

void main() {
  testWidgets('Save waits for a pick; multi-select across muscles', (t) async {
    final host = await _open(t);
    expect(_canSave(t), isFalse);

    await _tap(t, 'Back');
    await _tap(t, 'Lats');
    await _tap(t, 'Middle back');
    await _tap(t, 'Done');
    expect(find.text('Lats, Middle back'), findsOneWidget);
    // Core has nothing to open: its tile is the muscle.
    await _tap(t, 'Core');
    await _tap(t, 'Save');

    expect(host.tags!.muscles, ['abdominals', 'lats', 'middle back']);
    expect(host.tags!.parts, isEmpty);
  });

  testWidgets('one part a muscle, and a part brings its muscle', (t) async {
    final host = await _open(t);
    await _tap(t, 'Chest');
    await _tap(t, 'Upper');
    await _tap(t, 'Mid');
    await _tap(t, 'Done');
    await _tap(t, 'Shoulders');
    await _tap(t, 'Rear delts');
    await _tap(t, 'Side delts');
    await _tap(t, 'Done');
    await _tap(t, 'Save');

    expect(host.tags!.muscles, ['chest', 'shoulders']);
    expect(host.tags!.parts, ['mid chest', 'side delts']);
  });

  testWidgets('tapping the picked part again drops the muscle', (t) async {
    await _open(t);
    await _tap(t, 'Chest');
    await _tap(t, 'Lower');
    await _tap(t, 'Lower');
    await _tap(t, 'Done');
    expect(find.text('3 parts'), findsNWidgets(2));
    expect(_canSave(t), isFalse);
  });

  testWidgets('Chest with no part cannot be saved until it has one', (t) async {
    final host = await _open(t, initial: const ['chest', 'triceps']);
    expect(find.text('Pick a part'), findsOneWidget);
    expect(find.text('Pick a part for Chest to save.'), findsOneWidget);
    expect(_canSave(t), isFalse);

    await _tap(t, 'Chest');
    await _tap(t, 'Upper');
    await _tap(t, 'Done');
    expect(find.text('Pick a part for Chest to save.'), findsNothing);
    await _tap(t, 'Save');
    expect(host.tags!.parts, ['upper chest']);
  });

  testWidgets('picked tiles say so to a screen reader', (t) async {
    final handle = t.ensureSemantics();
    await _open(
      t,
      initial: const ['chest'],
      parts: const {MusclePart.midChest},
    );
    expect(
      t.getSemantics(find.bySemanticsLabel('Chest, Mid')),
      isSemantics(isButton: true, isSelected: true),
    );
    await _tap(t, 'Chest');
    expect(
      t.getSemantics(find.bySemanticsLabel('Upper')),
      isSemantics(isButton: true, isSelected: false),
    );
    handle.dispose();
  });

  testWidgets('system back leaves a group first; then closes with nothing', (
    t,
  ) async {
    final host = await _open(t);
    await _tap(t, 'Arms');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Which muscles does it train?'), findsOneWidget);
    expect(host.closed, isFalse);

    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(host.closed, isTrue);
    expect(host.tags, isNull);
  });

  testWidgets('fits at 320dp', (t) async {
    await _open(
      t,
      initial: const ['chest', 'shoulders'],
      size: const Size(320, 640),
    );
    expect(t.takeException(), isNull);
    for (final g in ['Back', 'Chest', 'Shoulders', 'Arms', 'Legs']) {
      await _tap(t, g);
      expect(t.takeException(), isNull, reason: g);
      await _tap(t, 'Done');
    }
  });

  group('parts reach the repository', () {
    const linked = FitnessLog(
      exercises: [
        Exercise(
          id: 'i',
          name: 'Incline Dumbbell Press',
          catalogId: 'Incline_Dumbbell_Press',
        ),
      ],
      sessions: [],
    );

    // One with no part isn't under a part tile, so it's found by search.
    Future<FakeFitnessRepository> fix(
      WidgetTester t,
      FitnessLog log, {
      String? part = 'Upper',
    }) async {
      final repo = await _pump(t, const ExercisesScreen(), log: log);
      if (part == null) {
        await t.enterText(find.byType(TextField), log.exercises.single.name);
        await t.pumpAndSettle();
        await t.tap(
          find.byKey(ValueKey('exercise-${log.exercises.single.id}')),
        );
        await t.pumpAndSettle();
      } else {
        await _tap(t, 'Chest');
        await _tap(t, part);
        await _tap(t, log.exercises.single.name);
      }
      await _tap(t, 'Muscles');
      return repo;
    }

    testWidgets("the library's own muscles and part store nothing", (t) async {
      final repo = await fix(t, linked);
      expect(find.text('Library: Chest · Upper'), findsOneWidget);
      await _tap(t, 'Chest');
      await _tap(t, 'Mid');
      await _tap(t, 'Upper');
      await _tap(t, 'Done');
      await _tap(t, 'Save');
      expect(repo.exercises.single.muscles, isEmpty);
      expect(repo.exercises.single.parts, isEmpty);
    });

    testWidgets('another part is stored, and going back clears it', (t) async {
      final repo = await fix(t, linked);
      await _tap(t, 'Chest');
      await _tap(t, 'Mid');
      await _tap(t, 'Done');
      await _tap(t, 'Save');
      expect(repo.exercises.single.muscles, ['chest']);
      expect(repo.exercises.single.parts, ['mid chest']);

      // It's under Mid now.
      await t.tap(find.byTooltip('Back to chest'));
      await t.pumpAndSettle();
      await _tap(t, 'Mid');
      await _tap(t, 'Incline Dumbbell Press');
      await _tap(t, 'Muscles');
      await _tap(t, 'Use the library’s muscles');
      expect(repo.exercises.single.muscles, isEmpty);
      expect(repo.exercises.single.parts, isEmpty);
    });

    testWidgets('a part alone counts as a change', (t) async {
      const own = FitnessLog(
        exercises: [
          Exercise(
            id: 'f',
            name: 'Cable fly',
            custom: true,
            muscles: ['chest'],
          ),
        ],
        sessions: [],
      );
      final repo = await fix(t, own, part: null);
      await _tap(t, 'Chest');
      await _tap(t, 'Lower');
      await _tap(t, 'Done');
      await _tap(t, 'Save');
      expect(repo.exercises.single.muscles, ['chest']);
      expect(repo.exercises.single.parts, ['lower chest']);
    });

    testWidgets('marking one custom from Match keeps its parts', (t) async {
      const own = FitnessLog(
        exercises: [
          Exercise(
            id: 'f',
            name: 'Zzz press',
            muscles: ['shoulders'],
            parts: ['rear delts'],
          ),
        ],
        sessions: [],
      );
      final repo = await _pump(t, const MatchScreen(), log: own);
      await _tap(t, 'Zzz press');
      await _tap(t, 'Mark as custom');
      await _tap(t, 'Save');
      expect(repo.exercises.single.custom, isTrue);
      expect(repo.exercises.single.parts, ['rear delts']);
    });
  });
}
