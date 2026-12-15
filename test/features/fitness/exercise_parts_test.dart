import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/catalog.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/exercise_picker.dart';

import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

const _both = Exercise(
  id: 'both',
  name: 'Smith incline',
  custom: true,
  muscles: ['chest', 'shoulders'],
  parts: ['upper chest', 'front delts'],
);
const _none = Exercise(
  id: 'none',
  name: 'Pec squeeze',
  custom: true,
  muscles: ['chest'],
);
const _military = Exercise(
  id: 'mil',
  name: 'Standing Military Press',
  catalogId: 'Standing_Military_Press',
);

void main() {
  group('partsOf', () {
    const log = FitnessLog.empty;

    test('the user’s own parts win over the library’s', () {
      expect(log.partsOf(_military, fakeCatalog), {MusclePart.frontDelts});
      expect(
        log.partsOf(
          _military.copyWith(parts: ['side delts', 'rear delts']),
          fakeCatalog,
        ),
        {MusclePart.sideDelts, MusclePart.rearDelts},
      );
    });

    test('several own parts, with or without the library', () {
      for (final catalog in [fakeCatalog, ExerciseCatalog.empty]) {
        expect(log.partsOf(_both, catalog), {
          MusclePart.upperChest,
          MusclePart.frontDelts,
        });
      }
      expect(log.partsOf(_none, fakeCatalog), isEmpty);
    });

    test('a part of a muscle it no longer trains is left out', () {
      expect(log.partsOf(_both.copyWith(muscles: ['chest']), fakeCatalog), {
        MusclePart.upperChest,
      });
      expect(
        log.partsOf(_military.copyWith(muscles: ['lats']), fakeCatalog),
        isEmpty,
      );
    });
  });

  test('parts are kept on the phone; older data has none', () {
    expect(Exercise.fromJson(_both.toJson()).parts, _both.parts);
    expect(_none.toJson().containsKey('parts'), false);
    expect(Exercise.fromJson(const {'id': 'a', 'name': 'b'}).parts, isEmpty);
  });

  test('a merge keeps the kept one’s parts, else takes the others’', () {
    const bare = Exercise(id: 'k', name: 'k');
    expect(mergedParts(_both, [_military]), _both.parts);
    expect(mergedParts(bare, [_both, _none]), _both.parts);
    expect(mergedParts(null, const []), isEmpty);
  });

  group('notifier', () {
    late FakeFitnessRepository repo;

    Future<ProviderContainer> make(List<Exercise> exercises) async {
      repo = FakeFitnessRepository(
        FitnessLog(exercises: exercises, sessions: const []),
      );
      final c = ProviderContainer(
        overrides: [
          fitnessRepositoryProvider.overrideWithValue(repo),
          fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
          fitnessUserIdProvider.overrideWithValue('owner'),
        ],
      );
      addTearDown(c.dispose);
      await c.read(fitnessLogProvider.future);
      return c;
    }

    test('setMuscles and markCustom store the parts', () async {
      final c = await make([_military]);
      final notifier = c.read(fitnessLogProvider.notifier);

      await notifier.setMuscles('mil', const [], parts: const ['side delts']);
      var e = (await c.read(fitnessLogProvider.future)).exercise('mil')!;
      expect(e.parts, ['side delts']);
      expect(e.catalogId, 'Standing_Military_Press');

      await notifier.markCustom(
        'mil',
        const ['chest'],
        parts: const ['upper chest'],
      );
      e = (await c.read(fitnessLogProvider.future)).exercise('mil')!;
      expect(e.parts, ['upper chest']);
      expect(e.custom, true);
    });

    test('a new own exercise uploads with its parts', () async {
      final c = await make(const []);
      final log = await c.read(fitnessLogProvider.future);
      c.read(workoutProvider.notifier)
        ..startFresh('Chest')
        ..change((w) => w.add(_both, log).logSet());
      await c.read(workoutProvider.notifier).finish();
      await c.read(fitnessLogProvider.future);
      expect(repo.exercises.single.parts, _both.parts);
    });

    test('linking keeps the parts, also from a merged exercise', () async {
      final c = await make([
        _military,
        _both.copyWith(id: 'mine', custom: false),
      ]);
      final kept = await c
          .read(fitnessLogProvider.notifier)
          .link('mine', 'Standing_Military_Press', 'Standing Military Press');
      expect(kept, 'mil');
      final log = await c.read(fitnessLogProvider.future);
      expect(log.exercise('mil')!.parts, _both.parts);
    });
  });

  testWidgets('own exercises list under their parts; Yours has the rest', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [fakeCatalogOverride],
        child: MaterialApp(
          theme: AppTheme.fitness(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => pickExercise(
                  context,
                  log: const FitnessLog(
                    exercises: [_both, _none],
                    sessions: [],
                  ),
                  catalog: fakeCatalog,
                  workoutName: '',
                  skip: const {},
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('Open');
    await tap('Chest');
    await tester.scrollUntilVisible(
      find.text('Pec squeeze'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Smith incline'), findsNothing);
    await tap('Upper');
    expect(find.text('Smith incline'), findsOneWidget);
    expect(find.text('Pec squeeze'), findsNothing);

    await tester.tap(find.byTooltip('Back to chest'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back to body parts'));
    await tester.pumpAndSettle();
    await tap('Shoulders');
    expect(find.text('YOURS'), findsNothing);
    await tap('Front delts');
    expect(find.text('Smith incline'), findsOneWidget);
  });
}
