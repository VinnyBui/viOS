// Worst cases for the module sidebar, the module headers and the compact nav.
// Prints what it measures and writes PNGs to build/worst_case/. Dev only.
//
//   flutter test dev/break_ui_sidebar_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/core/widgets/date_pill.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';

import '../test/fake_auth_repository.dart';
import '../test/fake_catalog.dart';
import '../test/fake_fitness.dart';
import 'finance_fixtures.dart';

const longEmail =
    'bartholomew.fitzgerald@northwind-industries-holdings.example.com';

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
}

Future<void> _shot(WidgetTester tester, String name) async {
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

Future<FakeAuthRepository> _app(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double scale = 1,
  String email = longEmail,
  DateTime? now,
  double gestureInset = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  if (gestureInset > 0) {
    tester.view.systemGestureInsets = FakeViewPadding(
      left: gestureInset,
      right: gestureInset,
    );
  }
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final auth = FakeAuthRepository(signedIn: true)..email = email;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        financeRepositoryProvider.overrideWithValue(
          FixtureFinanceRepository(demoMonth),
        ),
        todayProvider.overrideWithValue(fixtureToday),
        fitnessRepositoryProvider.overrideWithValue(
          FakeFitnessRepository(FitnessLog.empty),
        ),
        fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
        fitnessUserIdProvider.overrideWithValue('test-user'),
        fitnessClockProvider.overrideWithValue(
          () => now ?? DateTime(2026, 9, 23, 12),
        ),
        fakeCatalogOverride,
      ],
      child: RepaintBoundary(key: _boundary, child: const ViosApp()),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> _menu(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Menu').first);
  await tester.pumpAndSettle();
}

String _box(WidgetTester tester, Finder f) {
  final r = tester.getRect(f.first);
  return '${r.left.round()},${r.top.round()} '
      '${r.width.round()}x${r.height.round()}';
}

void _errors(WidgetTester tester, String label) {
  Object? e;
  while ((e = tester.takeException()) != null) {
    debugPrint('$label EXCEPTION: ${e.toString().split('\n').first}');
  }
}

void main() {
  setUpAll(() async {
    Motion.ambient = false;
    await _loadFonts();
  });

  for (final (label, size, scale) in [
    ('390', const Size(390, 844), 1.0),
    ('320', const Size(320, 640), 1.0),
    ('320_200', const Size(320, 640), 2.0),
    ('short', const Size(360, 480), 1.0),
    ('land', const Size(800, 360), 1.0),
    ('land_200', const Size(640, 320), 2.0),
  ]) {
    testWidgets('sidebar $label', (tester) async {
      await _app(tester, size: size, scale: scale);
      await _menu(tester);
      await _shot(tester, 'sidebar_$label');
      final email = tester.renderObject<RenderParagraph>(find.text(longEmail));
      debugPrint(
        '$label email cut off: ${email.didExceedMaxLines}; '
        'sign out at ${_box(tester, find.text('Sign out'))} of $size',
      );
      await tester.ensureVisible(find.text('Sign out'));
      await tester.pumpAndSettle();
      await _shot(tester, 'sidebar_${label}_end');
      _errors(tester, label);
    });
  }

  testWidgets('sidebar with an emoji-first and a tiny email', (tester) async {
    await _app(tester, email: '👩🏽‍💻@example.com');
    await _menu(tester);
    await _shot(tester, 'sidebar_emoji');
    _errors(tester, 'emoji');
  });

  for (final (width, scale) in [
    (320.0, 1.0),
    (320.0, 1.15),
    (320.0, 1.3),
    (320.0, 2.0),
    (360.0, 1.0),
    (360.0, 1.3),
    (390.0, 1.0),
  ]) {
    testWidgets('headers $width @ $scale', (tester) async {
      final label = 'header_${width.round()}_${(scale * 100).round()}';
      await _app(tester, size: Size(width, 720), scale: scale);
      for (final (screen, open) in [
        ('home', null),
        ('split', 'Split'),
        ('activities', 'Fitness'),
        ('progress', 'Progress'),
      ]) {
        if (open == 'Fitness') {
          await _menu(tester);
          await tester.ensureVisible(find.text('Fitness'));
          await tester.tap(find.text('Fitness'));
          await tester.pumpAndSettle();
        } else if (open != null) {
          await tester.tap(find.byTooltip(open).first);
          await tester.pumpAndSettle();
        }
        final pill = find.byType(DatePill);
        debugPrint(
          '$label $screen menu ${_box(tester, find.bySemanticsLabel('Menu'))}'
          '${pill.evaluate().isEmpty ? '' : ' pill ${_box(tester, pill)}'}',
        );
        await _shot(tester, '${label}_$screen');
        _errors(tester, '$label $screen');
      }
    });
  }

  testWidgets('nav spacing', (tester) async {
    for (final size in const [Size(320, 640), Size(390, 844), Size(800, 360)]) {
      await _app(tester, size: size);
      debugPrint(
        'nav ${size.width.round()}: '
        '${[
          for (final t in ['Home', 'Budget', 'Split']) _box(tester, find.byTooltip(t)),
        ].join(' | ')}',
      );
      await _shot(tester, 'nav_${size.width.round()}');
      _errors(tester, 'nav');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('slide: where the panel is mid-way', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    for (final size in const [Size(390, 844), Size(800, 360)]) {
      await _app(tester, size: size);
      await tester.tap(find.bySemanticsLabel('Menu'));
      await tester.pump();
      final lefts = <int>[];
      for (var i = 0; i < 6; i++) {
        lefts.add(tester.getTopLeft(find.text('viOS')).dx.round());
        await tester.pump(const Duration(milliseconds: 50));
      }
      debugPrint(
        'slide ${size.width.round()}: title x at 0..250ms $lefts '
        '(panel ${(size.width * .88).clamp(0, 420).round()} wide)',
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a short slow drag on the open sidebar', (tester) async {
    await _app(tester);
    await _menu(tester);
    await tester.timedDrag(
      find.text('viOS'),
      const Offset(-200, 0),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    debugPrint(
      'slow drag left 200px closes: ${find.text('Sign out').evaluate().isEmpty}',
    );
  });

  testWidgets('left-edge strip against row swipes and the chart', (
    tester,
  ) async {
    await _app(tester, gestureInset: 30);
    await _shot(tester, 'home_strip');
    final row = find.byType(Dismissible);
    debugPrint(
      'strip 54px; first swipe row '
      '${row.evaluate().isEmpty ? 'none' : _box(tester, row)}',
    );
  });

  testWidgets('unsaved budget edits, then a swipe and a module switch', (
    tester,
  ) async {
    await _app(tester);
    await tester.tap(find.byTooltip('Budget'));
    await tester.pumpAndSettle();
    Future<void> tapText(String t) async {
      await tester.ensureVisible(find.text(t).last);
      await tester.tap(find.text(t).last);
      await tester.pumpAndSettle();
    }

    await tapText('Bills');
    await tapText('Car Payment');
    await tester.enterText(find.byKey(const ValueKey('amount')), '450');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    debugPrint('unsaved: ${find.text('Save 1 change').evaluate().length}');

    await tester.dragFrom(const Offset(5, 300), const Offset(200, 0));
    await tester.pumpAndSettle();
    debugPrint(
      'sidebar opens on Budget: ${find.text('Sign out').evaluate().isNotEmpty}',
    );
    await tester.tap(find.text('Fitness'));
    await tester.pumpAndSettle();
    debugPrint(
      'asked before leaving: '
      '${find.textContaining('Discard').evaluate().isNotEmpty}',
    );
    if (find.bySemanticsLabel('Menu').evaluate().isNotEmpty) {
      await _menu(tester);
      await tester.tap(find.text('Finance'));
      await tester.pumpAndSettle();
      if (find.byTooltip('Budget').evaluate().isNotEmpty) {
        await tester.tap(find.byTooltip('Budget'));
        await tester.pumpAndSettle();
      }
      debugPrint(
        'back on Budget, edit still there: '
        '${find.text('Save 1 change').evaluate().isNotEmpty}',
      );
    }
    _errors(tester, 'budget');
  });
}
