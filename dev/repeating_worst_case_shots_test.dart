// Worst-case renders of the repeating entries screens at 320dp and 200% text,
// written to build/screens/worst_repeat_*.png. Dev only.
//
//   flutter test dev/repeating_worst_case_shots_test.dart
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
import 'package:vi_os/features/finance/data/wallet_sync.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/wallet_status.dart';
import 'package:vi_os/features/settings/data/app_info.dart';

import '../test/fake_auth_repository.dart';
import 'finance_fixtures.dart';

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

const _long = 'Apartment rent, parking and storage unit';

RepeatingEntry _repeat(String id, String category, String title, int day) =>
    RepeatingEntry(
      id: id,
      categoryId: category,
      amountCents: 9999999,
      location: title,
      dayOfMonth: day,
      startsMonth: DateTime(2026, 8),
    );

final _month = FinanceMonth(
  month: demoMonth.month,
  categories: demoMonth.categories,
  transactions: [
    ...demoMonth.transactions,
    Transaction(
      id: 'gym-oct',
      categoryId: 'care',
      amountCents: 9999999,
      date: DateTime(2026, 10, 3),
      location: _long,
      repeatingId: 'gym',
    ),
  ],
  repeating: [
    _repeat('gym', 'care', _long, 3),
    _repeat('car', 'car', _long, 28),
    _repeat('pay', 'pay', 'Paycheck', 25),
    _repeat('gone', 'not-in-plan', 'Old membership', 30),
  ],
);

class _Access implements WalletAccess {
  @override
  Future<bool> hasAccess() async => false;
  @override
  Future<void> openAccessSettings() async {}
}

class _Store implements WalletStatusStore {
  @override
  Future<WalletStatus> read() async => const WalletStatus();
  @override
  Future<void> save(WalletStatus s) async {}
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('build/screens').createSync(recursive: true);
    await File('build/screens/worst_repeat_$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.last);
  await tester.pumpAndSettle();
  await tester.tap(finder.last);
  await tester.pumpAndSettle();
}

Future<void> _app(WidgetTester tester) async {
  tester.view.physicalSize = const Size(640, 1280);
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true),
        ),
        financeRepositoryProvider.overrideWithValue(
          FixtureFinanceRepository(_month),
        ),
        todayProvider.overrideWithValue(fixtureToday),
        walletAccessChannelProvider.overrideWithValue(_Access()),
        walletStatusStoreProvider.overrideWithValue(_Store()),
        appVersionProvider.overrideWith((ref) async => '1.0.0'),
      ],
      child: RepaintBoundary(key: _boundary, child: const ViosApp()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    Motion.ambient = false;
    await _loadFonts();
  });

  testWidgets('card, sheet and new entry', (tester) async {
    await _app(tester);
    final card = find.textContaining('expected');
    await tester.ensureVisible(card);
    await _shot(tester, 'card');
    await _tap(tester, card);
    await _shot(tester, 'sheet');
    await _tap(tester, find.text('Log').first);
    await _shot(tester, 'sheet_logged');
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Add transaction'));
    await _tap(tester, find.text('Details'));
    await _tap(tester, find.text('Every month'));
    await _shot(tester, 'new_details');
  });

  testWidgets('settings, list and entry', (tester) async {
    await _app(tester);
    await _tap(tester, find.bySemanticsLabel('Menu'));
    await _tap(tester, find.byTooltip('Settings'));
    await tester.ensureVisible(find.text('Repeating entries'));
    await _shot(tester, 'settings');
    await _tap(tester, find.text('Repeating entries'));
    await _shot(tester, 'list');
    await _tap(tester, find.text(_long).first);
    await tester.ensureVisible(find.text('Every month'));
    await _shot(tester, 'entry');
  });
}
