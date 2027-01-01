// Break-it states for Analytics: early month, one month of data, past months,
// failures, Ask with the keyboard up and the stray "Still loading" snackbar.
// Renders go to build/screens/worst_analytics_*.png.
//
//   flutter test dev/break_ui_analytics_test.dart
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/features/finance/domain/analytics.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/ask_providers.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';

import '../test/fake_ask.dart';
import '../test/fake_auth_repository.dart';
import 'ask_fixtures.dart';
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
  await family('MaterialIcons', [
    Directory(material)
        .listSync()
        .map((f) => f.path)
        .firstWhere(
          (p) => p.toLowerCase().endsWith('materialicons-regular.otf'),
        ),
  ]);
}

Future<void> _capture(WidgetTester tester, String name) async {
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/screens/worst_analytics_$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

Future<void> _scrollShots(WidgetTester tester, String name) async {
  final page = find.byKey(const PageStorageKey('page'));
  final position = tester
      .state<ScrollableState>(
        page.evaluate().isEmpty
            ? find.byType(Scrollable).last
            : find
                  .descendant(of: page, matching: find.byType(Scrollable))
                  .first,
      )
      .position;
  var i = 0;
  for (var at = 0.0; ; at += 440) {
    position.jumpTo(at.clamp(0, position.maxScrollExtent));
    await tester.pumpAndSettle();
    await _capture(tester, '${name}_${i++}');
    if (at >= position.maxScrollExtent || i > 7) break;
  }
  position.jumpTo(0);
  await tester.pumpAndSettle();
}

Future<void> _open(
  WidgetTester tester,
  FixtureFinanceRepository repository, {
  DateTime? today,
}) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _boundary,
      child: ProviderScope(
        retry: (_, _) => null,
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(signedIn: true),
          ),
          financeRepositoryProvider.overrideWithValue(repository),
          askRepositoryProvider.overrideWithValue(
            FakeAskRepository(next: worstCaseAnswer),
          ),
          todayProvider.overrideWithValue(today ?? fixtureToday),
        ],
        child: const ViosApp(),
      ),
    ),
  );
  // Home has to finish loading before it is left, or its skeleton stays
  // behind and covers these renders with "Still loading".
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Analytics'));
  await tester.pumpAndSettle();
}

Transaction _t(String id, DateTime date, {String? place, int cents = 125000}) =>
    Transaction(
      id: id,
      categoryId: 'long',
      amountCents: cents,
      date: date,
      location: place,
    );

FinanceMonth _m(DateTime month, List<Transaction> list) => FinanceMonth(
  month: month,
  categories: worstMonth.categories,
  transactions: list,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

class _Failing extends FixtureFinanceRepository {
  _Failing(super.month);

  bool failOlder = false;

  @override
  Future<SpendingHistory> loadHistory(DateTime today, {DateTime? from}) {
    if (failOlder && from != null && from.isBefore(historyStart(today))) {
      return Future.error(
        const FinanceFailure("Couldn't load your spending. Try again."),
      );
    }
    return super.loadHistory(today, from: from);
  }
}

void main() {
  setUpAll(() async {
    Motion.ambient = false;
    await _loadFonts();
  });

  for (final (name, today) in [
    ('first_of_month', DateTime(2026, 10, 1)),
    ('one_month', DateTime(2026, 10, 24)),
  ]) {
    testWidgets(name, (tester) async {
      final month = _m(DateTime(2026, 10), [
        _t('a', DateTime(2026, 10, 1), place: 'Corner Bistro'),
      ]);
      await _open(tester, FixtureFinanceRepository(month), today: today);
      for (final period in ['This month', '3 months']) {
        await _tap(tester, find.text(period));
        for (final chart in ['Line', 'Bar']) {
          await _tap(tester, find.bySemanticsLabel('$chart chart'));
          await _scrollShots(tester, '${name}_${period[0]}_$chart');
        }
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('month sheet, and a month before anything was logged', (
    tester,
  ) async {
    await _open(
      tester,
      FixtureFinanceRepository(worstMonth, firstMonth: DateTime(2025, 1)),
    );
    await _tap(tester, find.bySemanticsLabel('October. Choose a month'));
    await _capture(tester, 'month_sheet');
    await _tap(tester, find.text('September 2026'));
    await _scrollShots(tester, 'empty_past');
    await _tap(tester, find.bySemanticsLabel('Bar chart'));
    await _scrollShots(tester, 'empty_past_bars');
    expect(tester.takeException(), isNull);
  });

  testWidgets('an older month that fails to load leaves a way back', (
    tester,
  ) async {
    final repository = _Failing(demoMonth)..firstMonth = DateTime(2025, 1);
    await _open(tester, repository);
    repository.failOlder = true;
    await _tap(tester, find.bySemanticsLabel('October. Choose a month'));
    final list = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .last;
    await tester.scrollUntilVisible(
      find.text('January 2026'),
      100,
      scrollable: list,
    );
    await _tap(tester, find.text('January 2026'));
    await _capture(tester, 'older_failed');
    await _tap(tester, find.text('January'));
    debugPrint(
      'after tapping the first segment, error still shown: '
      '${find.text("Couldn't load your spending. Try again.").evaluate().length}',
    );
  });

  testWidgets('Home left before it loaded puts "Still loading" on Analytics', (
    tester,
  ) async {
    final gate = Completer<void>();
    final repository = FixtureFinanceRepository(demoMonth)..hold = gate.future;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(signedIn: true),
          ),
          financeRepositoryProvider.overrideWithValue(repository),
          askRepositoryProvider.overrideWithValue(
            FakeAskRepository(next: worstCaseAnswer),
          ),
          todayProvider.overrideWithValue(fixtureToday),
        ],
        child: const ViosApp(),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Analytics'));
    await tester.pump(const Duration(milliseconds: 500));
    gate.complete();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Categories'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    debugPrint(
      'Analytics loaded, "Still loading" shown: '
      '${find.textContaining('Still loading').evaluate().length}',
    );
  });

  testWidgets('ask with the keyboard up', (tester) async {
    await _open(tester, FixtureFinanceRepository(worstMonth));
    await _tap(tester, find.text('Ask'));
    await tester.ensureVisible(find.byType(TextField));
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await _capture(tester, 'ask_keyboard');
    await tester.enterText(find.byType(TextField), 'What did I spend? ' * 8);
    await tester.pumpAndSettle();
    await _capture(tester, 'ask_keyboard_long');
    expect(tester.takeException(), isNull);
  });
}
