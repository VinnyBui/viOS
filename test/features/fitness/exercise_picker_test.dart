import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/exercise_picker.dart';

import '../../fake_catalog.dart';

const _mine = Exercise(
  id: 'mine',
  name: 'Wide-Grip Lat Pulldown',
  catalogId: 'Wide-Grip_Lat_Pulldown',
);
const _byName = Exercise(id: 'chin', name: 'Chin-Up');
const _custom = Exercise(
  id: 'row',
  name: 'Chest supported row',
  custom: true,
  muscles: ['middle back'],
);

/// Opens the picker from a button and keeps what it returned.
class _Host extends StatefulWidget {
  const _Host({required this.workoutName, this.libraryOnly = false});

  final String workoutName;
  final bool libraryOnly;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  Exercise? picked;
  var done = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () async {
            final e = await pickExercise(
              context,
              log: const FitnessLog(
                exercises: [_mine, _byName, _custom],
                sessions: [],
              ),
              catalog: fakeCatalog,
              workoutName: widget.workoutName,
              skip: const {},
              libraryOnly: widget.libraryOnly,
              initialQuery: widget.libraryOnly ? 'pulldown' : '',
              now: DateTime(2026, 12, 11),
            );
            setState(() {
              picked = e;
              done = true;
            });
          },
          child: Text(done ? 'Picked ${picked?.name}' : 'Open'),
        ),
      ),
    );
  }
}

Future<_HostState> _open(
  WidgetTester tester, {
  String workoutName = '',
  bool libraryOnly = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [fakeCatalogOverride],
      child: MaterialApp(
        theme: AppTheme.fitness(),
        home: _Host(workoutName: workoutName, libraryOnly: libraryOnly),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return tester.state<_HostState>(find.byType(_Host));
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.last);
  await tester.pumpAndSettle();
  await tester.tap(f.last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the tiles put the groups a name points at first', (
    tester,
  ) async {
    await _open(tester, workoutName: 'Back and biceps');

    expect(find.text('SUGGESTED'), findsOneWidget);
    expect(find.text('MORE'), findsOneWidget);
    final back = tester.getTopLeft(find.text('Back')).dy;
    final arms = tester.getTopLeft(find.text('Arms')).dy;
    final chest = tester.getTopLeft(find.text('Chest')).dy;
    expect(back, lessThanOrEqualTo(arms));
    expect(arms, lessThan(chest));
    expect(find.textContaining('this week'), findsNothing);
  });

  testWidgets('a name that points nowhere shows six tiles and no labels', (
    tester,
  ) async {
    await _open(tester, workoutName: 'Friday');

    expect(find.text('SUGGESTED'), findsNothing);
    for (final g in ['Back', 'Chest', 'Shoulders', 'Arms', 'Legs', 'Core']) {
      expect(find.text(g), findsOneWidget);
    }
  });

  testWidgets('Back shows a tile per muscle, Lats its list', (tester) async {
    await _open(tester);
    await _tap(tester, find.text('Back'));

    for (final m in ['Lats', 'Middle back', 'Lower back', 'Traps']) {
      expect(find.text(m), findsOneWidget);
    }
    expect(find.text('Barbell Shrug'), findsNothing);
    await _tap(tester, find.text('Lats'));
    expect(find.text('Barbell Shrug'), findsNothing);
    expect(find.text('Close-Grip Front Lat Pulldown'), findsOneWidget);

    // Back goes up one screen at a time.
    await _tap(tester, find.byTooltip('Back to back'));
    expect(find.text('Traps'), findsOneWidget);
    await _tap(tester, find.byTooltip('Back to body parts'));
    expect(find.text('Chest'), findsOneWidget);
  });

  testWidgets('the user\'s own show once, on their muscle', (tester) async {
    await _open(tester);
    await _tap(tester, find.text('Back'));

    // Linked to the library entry, and named like one: a row each, theirs.
    await _tap(tester, find.text('Lats'));
    expect(find.text('Wide-Grip Lat Pulldown'), findsOneWidget);
    expect(find.text('Chin-Up'), findsOneWidget);
    expect(find.text('Chest supported row'), findsNothing);
    // Custom, tagged middle back.
    await _tap(tester, find.byTooltip('Back to back'));
    await _tap(tester, find.text('Middle back'));
    expect(find.text('Chest supported row'), findsOneWidget);
    expect(find.text('Wide-Grip Lat Pulldown'), findsNothing);
  });

  testWidgets('searching inside a group searches only that group', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, find.text('Back'));
    await tester.enterText(find.byType(TextField), 'curl');
    await tester.pumpAndSettle();

    expect(find.text('Barbell Curl'), findsNothing);
    expect(find.text('Add “curl” as your own'), findsOneWidget);
  });

  testWidgets('chest splits by part; own with no part are under Yours', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, find.text('Chest'));
    // None of the three fixtures trains the chest.
    expect(find.text('YOURS'), findsNothing);
    await _tap(tester, find.text('Upper'));
    expect(find.text('Incline Dumbbell Press'), findsOneWidget);
    expect(find.text('Dumbbell Flyes'), findsNothing);
  });

  testWidgets('core goes straight to its list', (tester) async {
    await _open(tester);
    await _tap(tester, find.text('Core'));
    expect(find.text('Ab Crunch Machine'), findsOneWidget);
    await _tap(tester, find.byTooltip('Back to body parts'));
    expect(find.text('Chest'), findsOneWidget);
  });

  testWidgets('picking a library row links a new exercise to it', (
    tester,
  ) async {
    final host = await _open(tester);
    await _tap(tester, find.text('Back'));
    await _tap(tester, find.text('Lats'));
    await _tap(tester, find.text('Close-Grip Front Lat Pulldown'));

    final e = host.picked!;
    expect(e.name, 'Close-Grip Front Lat Pulldown');
    expect(e.catalogId, 'Close-Grip_Front_Lat_Pulldown');
    expect(e.id, isNot(anyOf('mine', 'chin', 'row')));
    expect(e.custom, isFalse);
  });

  testWidgets('picking one the user already has returns theirs', (
    tester,
  ) async {
    final host = await _open(tester);
    await _tap(tester, find.text('Back'));
    await _tap(tester, find.text('Lats'));
    await _tap(tester, find.text('Wide-Grip Lat Pulldown'));
    expect(host.picked!.id, 'mine');

    // Typing the library's name finds theirs by name too.
    await _tap(tester, find.text('Picked Wide-Grip Lat Pulldown'));
    await tester.enterText(find.byType(TextField), 'chin up');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Chin-Up'));
    expect(host.picked!.id, 'chin');
  });

  testWidgets('adding your own inside Back tags it with the Back muscles', (
    tester,
  ) async {
    final host = await _open(tester);
    await _tap(tester, find.text('Back'));
    await tester.enterText(find.byType(TextField), 'Pendulum row');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Add “Pendulum row” as your own'));

    final e = host.picked!;
    expect(e.name, 'Pendulum Row');
    expect(e.custom, isTrue);
    expect(e.catalogId, isNull);
    expect(e.muscles, ['lats', 'middle back', 'lower back', 'traps']);
  });

  testWidgets('adding your own inside Shoulders asks for the part', (
    tester,
  ) async {
    final host = await _open(tester);
    await _tap(tester, find.text('Shoulders'));
    await tester.enterText(find.byType(TextField), 'Pendulum raise');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Add “Pendulum raise” as your own'));
    await _tap(tester, find.text('Side delts'));
    await _tap(tester, find.text('Done'));
    await _tap(tester, find.text('Save'));

    expect(host.picked!.muscles, ['shoulders']);
    expect(host.picked!.parts, ['side delts']);
  });

  testWidgets('adding your own from the tiles asks for muscles; Skip skips', (
    tester,
  ) async {
    final host = await _open(tester);
    await tester.enterText(find.byType(TextField), 'Pendulum squat');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Add “Pendulum squat” as your own'));

    expect(find.text('Which muscles does it train?'), findsOneWidget);
    await _tap(tester, find.text('Skip'));
    final e = host.picked!;
    expect(e.name, 'Pendulum Squat');
    expect(e.custom, isTrue);
    expect(e.muscles, isEmpty);
  });

  testWidgets('the tag sheet saves the muscles picked', (tester) async {
    final host = await _open(tester);
    await tester.enterText(find.byType(TextField), 'Pendulum squat');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Add “Pendulum squat” as your own'));
    await _tap(tester, find.text('Legs'));
    await _tap(tester, find.text('Quads'));
    await _tap(tester, find.text('Glutes'));
    await _tap(tester, find.text('Done'));
    await _tap(tester, find.text('Chest'));
    await _tap(tester, find.text('Upper'));
    await _tap(tester, find.text('Done'));
    await _tap(tester, find.text('Save'));

    expect(host.picked!.muscles, ['chest', 'glutes', 'quadriceps']);
    expect(host.picked!.parts, ['upper chest']);
  });

  testWidgets('library only lists the library, with no add row', (
    tester,
  ) async {
    final host = await _open(tester, libraryOnly: true);

    expect(find.text('SUGGESTED'), findsNothing);
    expect(find.text('Wide-Grip Lat Pulldown'), findsOneWidget);
    expect(find.text('One Arm Lat Pulldown'), findsOneWidget);
    expect(find.textContaining('as your own'), findsNothing);

    // It comes back under the user's id and carrying the library's id.
    await _tap(tester, find.text('Wide-Grip Lat Pulldown'));
    expect(host.picked!.id, 'mine');
    expect(host.picked!.catalogId, 'Wide-Grip_Lat_Pulldown');
  });

  testWidgets('a search with nothing to find still offers to add it', (
    tester,
  ) async {
    await _open(tester);
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('Add “zzzz” as your own'), findsOneWidget);
  });

  testWidgets('library only offers your custom exercises, first', (
    tester,
  ) async {
    final host = await _open(tester, libraryOnly: true);

    // Custom ones show with an empty query's worth of results; the library
    // rows follow.
    await tester.enterText(find.byType(TextField), 'row');
    await tester.pumpAndSettle();
    expect(find.text('Chest supported row'), findsOneWidget);

    // It comes back as the user's own, with no library id.
    await _tap(tester, find.text('Chest supported row'));
    expect(host.picked!.id, 'row');
    expect(host.picked!.catalogId, isNull);
  });
}
