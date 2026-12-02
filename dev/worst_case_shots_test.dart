// Renders the Fitness screens with the worst-case workouts to
// build/worst_case/, so the long names, ten-workout day and 12-set exercise
// can be looked at. Dev only.
//
//   flutter test dev/worst_case_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';

import '../test/fake_auth_repository.dart';
import '../test/fake_fitness.dart';
import '../test/features/fitness/worst_case_test.dart' show worstLog;
import 'finance_fixtures.dart';

final _out = Directory('build/worst_case');
final _boundary = GlobalKey();

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(
        File(f).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    await loader.load();
  }

  await family('Geist', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold'])
      'assets/fonts/Geist-$w.ttf',
  ]);
  await family('PlayfairDisplay', [
    for (final f in Directory('assets/fonts').listSync())
      if (f.path.contains('PlayfairDisplay') && f.path.endsWith('.ttf')) f.path,
  ]);
  final sdk = File(Platform.resolvedExecutable).parent.parent.parent.parent;
  final material = '${sdk.path}/artifacts/material_fonts';
  await family('MaterialIcons', ['$material/materialicons-regular.otf']);
  await family('Roboto', [
    for (final w in ['regular', 'medium', 'bold']) '$material/roboto-$w.ttf',
  ]);
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    _out.createSync(recursive: true);
    await File('${_out.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    Motion.ambient = false;
    await _loadFonts();
  });

  for (final (label, size, scale) in [
    ('390', const Size(390, 844), 1.0),
    ('320_200', const Size(320, 640), 2.0),
  ]) {
    testWidgets('worst case at $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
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
            fitnessRepositoryProvider.overrideWithValue(
              FakeFitnessRepository(worstLog()),
            ),
            fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
            fitnessUserIdProvider.overrideWithValue('test-user'),
            fitnessClockProvider.overrideWithValue(
              () => DateTime(2026, 11, 16, 23, 40),
            ),
          ],
          child: RepaintBoundary(key: _boundary, child: const ViosApp()),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.bySemanticsLabel('Finance, switch module'));
      await _tap(tester, find.text('Fitness'));
      await _shot(tester, 'activities_$label');
      await _tap(tester, find.byTooltip('Progress'));
      await _shot(tester, 'progress_$label');
      await _tap(tester, find.byTooltip('Activities'));
      await tester.drag(find.byType(ListView).first, const Offset(0, 6000));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Back and biceps with the long finisher superset circuit'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(
        tester,
        find.text('Back and biceps with the long finisher superset circuit'),
      );
      final exercise = find.textContaining(
        'Single-arm incline dumbbell Bulgarian',
      );
      await tester.scrollUntilVisible(
        exercise,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await _tap(tester, exercise);
      await _shot(tester, 'workout_$label');
    });
  }
}
