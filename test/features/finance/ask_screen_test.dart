import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/ask_providers.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/ask.dart';
import 'package:vi_os/features/finance/presentation/analytics_widgets.dart';
import 'package:vi_os/features/finance/presentation/ask_chat.dart';
import 'package:vi_os/features/split/data/split_group_providers.dart';

import '../../../dev/ask_fixtures.dart';
import '../../../dev/finance_fixtures.dart';
import '../../fake_ask.dart';
import '../../fake_auth_repository.dart';
import '../../fake_split_group_repository.dart';

const _compare = 'How much did I spend this month compared with last?';
const _hint = 'Ask about your money';
final _page = find.byKey(const PageStorageKey('page'));

Future<FakeAuthRepository> _open(
  WidgetTester tester,
  FakeAskRepository ask, {
  bool open = true,
  FixtureFinanceRepository? finance,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final auth = FakeAuthRepository(signedIn: true);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        askRepositoryProvider.overrideWithValue(ask),
        financeRepositoryProvider.overrideWithValue(
          finance ??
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
  return auth;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _send(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  // ignore: invalid_use_of_protected_member
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

String _typed(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  setUpAll(() => Motion.ambient = false);

  testWidgets('the box shows with access and refreshes search once', (
    tester,
  ) async {
    final ask = FakeAskRepository();
    await _open(tester, ask);
    expect(find.text(_hint), findsOneWidget);
    expect(find.text(_compare), findsOneWidget);
    expect(find.textContaining('When did I last go to '), findsNothing);
    expect(
      tester.getTopLeft(find.text(_compare)).dy,
      tester.getTopLeft(find.textContaining('last 3 months')).dy,
    );
    expect(ask.refreshes, 1);
  });

  for (final (name, ask, finance) in [
    ('without access', FakeAskRepository(enabled: false), null),
    (
      'when access fails to load',
      FakeAskRepository()..failWith = AskError.offline,
      null,
    ),
    (
      'with nothing logged',
      FakeAskRepository(),
      FixtureFinanceRepository(freshMonth),
    ),
  ]) {
    testWidgets('no box $name', (tester) async {
      await _open(tester, ask, finance: finance);
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('How it works'), findsNothing);
    });
  }

  testWidgets('the page has an Ask button and no box', (tester) async {
    await _open(tester, FakeAskRepository(), open: false);
    expect(find.byType(TextField), findsNothing);
    await tester.drag(_page, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Ask'), findsOneWidget);

    await _tap(tester, find.text('Ask'));
    expect(find.byType(TextField), findsOneWidget);
    await tester.tapAt(const Offset(20, 40));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('a tap outside the text box lets it go', (tester) async {
    await _open(tester, FakeAskRepository());
    final focus = tester.widget<TextField>(find.byType(TextField)).focusNode!;
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasFocus, isTrue);

    await tester.tapAt(
      tester.getTopLeft(find.byType(BottomSheet)) + const Offset(8, 8),
    );
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isFalse);
  });

  testWidgets('in the chat a scroll keeps the keyboard, a tap lets go', (
    tester,
  ) async {
    await _open(tester, FakeAskRepository());
    await _send(tester, _compare);
    final focus = tester.widget<TextField>(find.byType(TextField)).focusNode!;
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.dragFrom(const Offset(195, 400), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isFalse);
  });

  testWidgets('a sample question keeps a typed draft', (tester) async {
    await _open(tester, FakeAskRepository());
    await tester.enterText(find.byType(TextField), 'half a thought');
    await _tap(tester, find.text(_compare));
    expect(_typed(tester), 'half a thought');
  });

  testWidgets('samples are off while a question is out', (tester) async {
    final hold = Completer<void>();
    final ask = FakeAskRepository()..hold = hold.future;
    await _open(tester, ask);
    await tester.tap(find.text(_compare));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Back'));
    // Two frames: one starts the switch back to the charts, one ends it.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.widgetWithText(FloatingActionButton, 'Ask'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.widget<Text>(find.text(_compare)).style!.color,
      AppColors.inkMuted,
    );
    hold.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('the whole field is in view above the keyboard at 200%', (
    tester,
  ) async {
    await _open(
      tester,
      FakeAskRepository(),
      size: const Size(320, 640),
      textScale: 2,
    );
    await tester.ensureVisible(find.byType(TextField));
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byType(TextField));
    expect(field.bottom, lessThanOrEqualTo(640 - 300));
    expect(field.top, greaterThanOrEqualTo(0));
    tester.view.resetViewInsets();
  });

  testWidgets('How it works opens and closes', (tester) async {
    await _open(tester, FakeAskRepository());
    await _tap(tester, find.textContaining('How it works'));
    expect(find.text('Sent to Anthropic'), findsOneWidget);
    await _tap(tester, find.text('Got it'));
    expect(find.text('Sent to Anthropic'), findsNothing);
  });

  testWidgets('a question looks, answers, and follow-ups send history', (
    tester,
  ) async {
    final hold = Completer<void>();
    final ask = FakeAskRepository(next: totalAnswer)..hold = hold.future;
    await _open(tester, ask);
    await tester.tap(find.text(_compare));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.bySemanticsLabel('Looking through your entries'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 6));
    expect(find.textContaining('Still loading'), findsNothing);
    ask.hold = null;
    hold.complete();
    await tester.pumpAndSettle();

    expect(find.text(totalAnswer.text), findsOneWidget);
    expect(find.byType(AmountRow), findsNWidgets(3));
    expect(find.text('Ask a follow-up'), findsOneWidget);
    expect(find.byTooltip('Analytics'), findsOneWidget);

    await _send(tester, 'and last month?');
    expect(ask.asked.last.history.single.question, _compare);
    expect(ask.asked.last.history.single.answer, totalAnswer.text);
    expect(ask.asked.last.today, fixtureToday);
  });

  testWidgets('back goes to the charts, then returns to the chat', (
    tester,
  ) async {
    await _open(tester, FakeAskRepository());
    await _tap(tester, find.text(_compare));
    await _back(tester);
    expect(_page, findsOneWidget);
    await _tap(tester, find.text('Ask'));
    await _tap(tester, find.text('Back to your chat'));
    expect(find.text('Ask a follow-up'), findsOneWidget);

    await _tap(tester, find.byTooltip('Analytics'));
    expect(find.text('Ask'), findsOneWidget);
    await _back(tester);
    expect(find.byKey(const ValueKey('home header')), findsOneWidget);
  });

  testWidgets('five results, then all, and an entry opens', (tester) async {
    await _open(tester, FakeAskRepository(next: worstCaseAnswer));
    await _tap(tester, find.text(_compare));
    expect(find.byType(AmountRow), findsNWidgets(5));
    await _tap(tester, find.text('Show all 41'));
    expect(find.byType(AmountRow), findsNWidgets(41));
    await _tap(tester, find.text('Show less'));
    await _tap(tester, find.byType(AmountRow).first);
    expect(find.byTooltip('Delete entry'), findsOneWidget);

    await _tap(tester, find.byTooltip('Delete entry'));
    expect(find.text('Show all 40'), findsOneWidget);
  });

  testWidgets('a split that was never logged opens its group', (tester) async {
    await _open(tester, FakeAskRepository(next: splitAnswer));
    await _tap(tester, find.text(_compare));
    expect(find.textContaining('Split only'), findsOneWidget);
    expect(find.text('Receipt item: Grilled fish'), findsOneWidget);
    await _tap(tester, find.widgetWithText(AmountRow, 'Lake Grill'));
    expect(find.textContaining('Split only'), findsNothing);
    await _back(tester);
    expect(find.textContaining('Split only'), findsOneWidget);
  });

  testWidgets('weak matches sit under Closest matches', (tester) async {
    await _open(tester, FakeAskRepository(next: closestAnswer));
    await _tap(tester, find.text(_compare));
    expect(find.text('Closest matches'), findsOneWidget);
  });

  for (final (error, keeps) in [
    (AskError.offline, true),
    (AskError.failed, true),
    (AskError.dailyLimit, false),
    (AskError.monthlyLimit, false),
  ]) {
    testWidgets('${error.name} says why', (tester) async {
      final ask = FakeAskRepository();
      await _open(tester, ask);
      ask.failWith = error;
      await _send(tester, 'What did I order?');
      expect(find.text(error.message), findsOneWidget);
      expect(_typed(tester), keeps ? 'What did I order?' : '');
    });
  }

  testWidgets('access turned off takes the box away', (tester) async {
    final ask = FakeAskRepository();
    await _open(tester, ask);
    ask.enabled = false;
    await _tap(tester, find.text(_compare));
    expect(find.byType(TextField), findsNothing);
    expect(_page, findsOneWidget);
  });

  testWidgets('another account starts with an empty chat', (tester) async {
    final hold = Completer<void>();
    final ask = FakeAskRepository();
    final auth = await _open(tester, ask);
    await _tap(tester, find.text(_compare));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ViosApp)),
    );

    auth.emit(true);
    await tester.pump();
    expect(container.read(askChatProvider).turns, hasLength(1));

    ask.hold = hold.future;
    await tester.enterText(find.byType(TextField), 'and last month?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    await auth.signOut();
    await tester.pump();
    expect(container.read(askChatProvider).turns, isEmpty);

    hold.complete();
    await tester.pumpAndSettle();
    expect(container.read(askChatProvider).turns, isEmpty);
  });

  testWidgets('fits at 320dp and 200% text', (tester) async {
    final ask = FakeAskRepository(next: worstCaseAnswer);
    await _open(tester, ask, size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    await _send(tester, 'What did I spend? ' * 20);
    expect(tester.takeException(), isNull);
    ask.failWith = AskError.offline;
    await _send(tester, 'and last month?');
    expect(tester.takeException(), isNull);
    await _back(tester);
    expect(tester.takeException(), isNull);
  });
}
