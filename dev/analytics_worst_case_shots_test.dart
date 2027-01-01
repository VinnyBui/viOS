// Worst-case renders of Analytics and its drill-ins at 320dp and 200% text,
// written to build/screens/worst_analytics_*.png. Dev only.
//
//   flutter test dev/analytics_worst_case_shots_test.dart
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
import 'package:vi_os/features/finance/data/ask_providers.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/presentation/analytics_widgets.dart';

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
  await family('MaterialIcons', ['$material/materialicons-regular.otf']);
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
  FixtureFinanceRepository repository,
) async {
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
          todayProvider.overrideWithValue(fixtureToday),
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

const _unbroken = 'Supercalifragilisticexpialidocious-Bistro-and-Bakehouse';

/// Six months of amounts far past any real budget, under one long name.
final _huge = {
  for (var m = 5; m <= 10; m++)
    DateTime(2026, m): FinanceMonth(
      month: DateTime(2026, m),
      categories: worstMonth.categories,
      transactions: [
        for (var i = 0; i < 12; i++)
          Transaction(
            id: 'h$m-$i',
            categoryId: 'long',
            amountCents: 999999999,
            date: DateTime(2026, m, 1 + i),
            location: _unbroken,
          ),
      ],
    ),
};

void main() {
  setUpAll(() async {
    Motion.ambient = false;
    await _loadFonts();
  });

  testWidgets('worst month', (tester) async {
    await _open(tester, FixtureFinanceRepository(worstMonth));
    await _scrollShots(tester, 'page');
    final row = find.widgetWithText(
      SpendRow,
      'Groceries and household supplies for the whole apartment',
    );
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    await _scrollShots(tester, 'category');
  });

  testWidgets('every period and chart', (tester) async {
    await _open(
      tester,
      FixtureFinanceRepository(_huge[DateTime(2026, 10)]!, others: _huge),
    );
    for (final period in ['This month', '3 months', '6 months']) {
      await tester.tap(find.text(period));
      await tester.pumpAndSettle();
      for (final chart in ['Line', 'Bar']) {
        final button = find.bySemanticsLabel('$chart chart');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        await _scrollShots(tester, '${period[0]}_$chart');
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('huge amounts, unbroken place', (tester) async {
    await _open(
      tester,
      FixtureFinanceRepository(_huge[DateTime(2026, 10)]!, others: _huge),
    );
    await _scrollShots(tester, 'huge');
    final places = find.text('Places');
    await tester.ensureVisible(places);
    await tester.tap(places);
    await tester.pumpAndSettle();
    await _scrollShots(tester, 'huge_places');
    final row = find.widgetWithText(SpendRow, _unbroken);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    await _scrollShots(tester, 'huge_place');
  });

  testWidgets('ask', (tester) async {
    await _open(tester, FixtureFinanceRepository(worstMonth));
    await tester.tap(find.text('Ask'));
    await tester.pumpAndSettle();
    await _capture(tester, 'ask_sheet');
    await tester.enterText(find.byType(TextField), 'What did I spend? ' * 8);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    await _capture(tester, 'ask_chat');
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing logged', (tester) async {
    await _open(tester, FixtureFinanceRepository(freshMonth));
    await _capture(tester, 'empty');
  });

  testWidgets('income and savings only', (tester) async {
    await _open(
      tester,
      FixtureFinanceRepository(
        FinanceMonth(
          month: demoMonth.month,
          categories: demoMonth.categories,
          transactions: [
            Transaction(
              id: 'i',
              categoryId: 'pay',
              amountCents: 100000,
              date: fixtureToday,
            ),
          ],
        ),
      ),
    );
    await _scrollShots(tester, 'income_only');
  });

  testWidgets('failed', (tester) async {
    await _open(
      tester,
      FixtureFinanceRepository(demoMonth)
        ..failWith = 'No connection. Check your internet and try again.',
    );
    await _capture(tester, 'error');
    expect(tester.takeException(), isNull);
  });
}
