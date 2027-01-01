import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/ask_providers.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/ask.dart';
import 'package:vi_os/features/finance/presentation/analytics_widgets.dart';
import 'package:vi_os/features/split/data/split_group_providers.dart';

import '../../../dev/ask_fixtures.dart';
import '../../../dev/finance_fixtures.dart';
import '../../fake_ask.dart';
import '../../fake_auth_repository.dart';
import '../../fake_split_group_repository.dart';

const _compare = 'How much did I spend this month compared with last?';

Future<void> _open(
  WidgetTester tester,
  FakeAskRepository ask, {
  bool open = true,
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true),
        ),
        askRepositoryProvider.overrideWithValue(ask),
        financeRepositoryProvider.overrideWithValue(
          FixtureFinanceRepository(analyticsMonth, others: analyticsPast),
        ),
        splitGroupRepositoryProvider.overrideWithValue(
          FakeSplitGroupRepository(const []),
        ),
        todayProvider.overrideWithValue(fixtureToday),
      ],
      child: const ViosApp(),
    ),
  );
  await tester.pump(const Duration(seconds: 2));
  await tester.tap(find.byTooltip('Analytics'));
  await tester.pumpAndSettle();
  if (open && find.text('Ask').evaluate().isNotEmpty) {
    await tester.tap(find.text('Ask'));
    await tester.pumpAndSettle();
  }
}

Future<void> _send(WidgetTester tester, String q) async {
  await tester.enterText(find.byType(TextField), q);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

Future<void> _keyboard(WidgetTester tester) async {
  await tester.showKeyboard(find.byType(TextField));
  tester.view.viewInsets = const FakeViewPadding(bottom: 300);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => Motion.ambient = false);

  for (final scale in [1.0, 2.0]) {
    testWidgets('keyboard over the dock, 320x640 at ${scale}x', (tester) async {
      await _open(
        tester,
        FakeAskRepository(),
        size: const Size(320, 640),
        scale: scale,
      );
      await _keyboard(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keyboard over a failed chat, 320x640 at ${scale}x', (
      tester,
    ) async {
      final ask = FakeAskRepository(next: worstCaseAnswer);
      await _open(tester, ask, size: const Size(320, 640), scale: scale);
      await _send(tester, _compare);
      ask.failWith = AskError.offline;
      await _send(tester, 'What did I spend at the long place? ' * 6);
      await _keyboard(tester);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a second send while one is out is ignored', (tester) async {
    final hold = Completer<void>();
    final ask = FakeAskRepository()..hold = hold.future;
    await _open(tester, ask);
    await tester.tap(find.text(_compare));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField), 'and last month?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(ask.asked, hasLength(1));
    expect(find.text('and last month?'), findsOneWidget);
    hold.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('Undo after deleting from the chat brings the row back', (
    tester,
  ) async {
    await _open(tester, FakeAskRepository(next: totalAnswer));
    await tester.tap(find.text(_compare));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AmountRow).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete entry'));
    await tester.pumpAndSettle();
    expect(find.byType(AmountRow), findsNWidgets(2));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.byType(AmountRow), findsNWidgets(3));
  });
}
