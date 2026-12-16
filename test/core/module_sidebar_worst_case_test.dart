import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/widgets/module_title.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';

import '../fake_auth_repository.dart';

const _email =
    'bartholomew.fitzgerald@northwind-industries-holdings.example.com';

Future<void> _open(WidgetTester tester, Size size, double scale) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true)..email = _email,
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.night(),
        home: const Scaffold(
          body: Align(alignment: Alignment.topLeft, child: ModuleTitle()),
        ),
      ),
    ),
  );
  await tester.tap(find.bySemanticsLabel('Menu'));
}

void main() {
  for (final (name, size, scale) in [
    ('short', const Size(360, 480), 1.0),
    ('landscape', const Size(800, 360), 1.0),
    ('landscape at 200% text', const Size(640, 320), 2.0),
    ('320dp at 200% text', const Size(320, 640), 2.0),
  ]) {
    testWidgets('sidebar scrolls to Settings: $name', (tester) async {
      await _open(tester, size, scale);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Settings').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('reduced motion fades the sidebar without moving it', (
    tester,
  ) async {
    await _open(tester, const Size(390, 844), 1);
    await tester.pump();
    final start = tester.getTopLeft(find.text('viOS'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getTopLeft(find.text('viOS')), start);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('viOS')), start);
  });

  testWidgets('module rows are selectable buttons', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester, const Size(390, 844), 1);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Finance').last),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Vault, coming soon')),
      isSemantics(hasTapAction: false),
    );
    handle.dispose();
  });
}
