import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/widgets/skeleton.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/activities_screen.dart';

import '../../fake_catalog.dart';
import '../../fake_fitness.dart';

final _now = DateTime(2026, 11, 18, 12);

/// Holds [load] until [gate] completes.
class _SlowRepository extends FakeFitnessRepository {
  _SlowRepository(super.log, this.gate);

  final Completer<void> gate;

  @override
  Future<FitnessLog> load() async {
    await gate.future;
    return super.load();
  }
}

Future<void> _pump(WidgetTester tester, FakeFitnessRepository repo) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        fitnessRepositoryProvider.overrideWithValue(repo),
        fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
        fitnessUserIdProvider.overrideWithValue('u'),
        fitnessClockProvider.overrideWithValue(() => _now),
        fakeCatalogOverride,
      ],
      child: MaterialApp(
        theme: AppTheme.fitness(),
        home: const ActivitiesScreen(),
      ),
    ),
  );
  // The skeleton repeats forever, so step time instead of settling.
  await tester.pump(const Duration(milliseconds: 900));
}

void main() {
  final log = FitnessLog(
    exercises: const [],
    sessions: [
      Workout(
        id: 'w1',
        name: 'Push day',
        startedAt: DateTime(2026, 11, 17, 9),
        finishedAt: DateTime(2026, 11, 17, 10),
        exercises: const [],
      ),
    ],
  );

  testWidgets('shows a skeleton while loading, then the workouts', (t) async {
    final gate = Completer<void>();
    await _pump(t, _SlowRepository(log, gate));

    expect(find.byType(Skeleton), findsOneWidget);
    expect(find.bySemanticsLabel('Loading workouts'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Push day'), findsNothing);

    gate.complete();
    await t.pumpAndSettle();
    expect(find.byType(Skeleton), findsNothing);
    expect(find.text('Push day'), findsOneWidget);
  });

  testWidgets('an error shows the message, not the skeleton', (t) async {
    await _pump(t, FakeFitnessRepository(log)..failWith = 'Offline.');
    await t.pumpAndSettle();

    expect(find.byType(Skeleton), findsNothing);
    expect(find.text('Offline.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
