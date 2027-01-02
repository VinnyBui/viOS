import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/wallet_sync.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/wallet_status.dart';
import 'package:vi_os/features/finance/presentation/entry_sheet.dart';
import 'package:vi_os/features/finance/presentation/repeating_screen.dart';
import 'package:vi_os/features/settings/data/app_info.dart';
import 'package:vi_os/features/settings/presentation/settings_screen.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';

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

RepeatingEntry _repeat(
  String id,
  String categoryId,
  int day, {
  int cents = 4500,
  String? location,
}) => RepeatingEntry(
  id: id,
  categoryId: categoryId,
  amountCents: cents,
  dayOfMonth: day,
  startsMonth: DateTime(2026, 9),
  location: location,
);

/// The demo month with a repeat that logged the Claude bill, a paycheck,
/// and one whose category left the budget.
FixtureFinanceRepository _repository({List<RepeatingEntry>? repeats}) =>
    FixtureFinanceRepository(
      FinanceMonth(
        month: demoMonth.month,
        categories: demoMonth.categories,
        transactions: [
          for (final t in demoMonth.transactions)
            t.id == 't1' ? t.copyWith(repeatingId: () => 'claude') : t,
        ],
        repeating:
            repeats ??
            [
              _repeat('pay', 'pay', 25, cents: 100000),
              _repeat('claude', 'claude', 1, cents: 2000),
              _repeat('gone', 'removed', 5, location: 'Old gym'),
            ],
      ),
    );

/// The real app, so the routes are the ones that ship.
Future<void> _pump(
  WidgetTester tester,
  FixtureFinanceRepository repository, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool open = true,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true),
        ),
        financeRepositoryProvider.overrideWithValue(repository),
        todayProvider.overrideWithValue(fixtureToday),
        walletAccessChannelProvider.overrideWithValue(_Access()),
        walletStatusStoreProvider.overrideWithValue(_Store()),
        appVersionProvider.overrideWith((ref) async => '1.0.0'),
      ],
      child: const ViosApp(),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  if (!open) return;
  unawaited(
    ProviderScope.containerOf(tester.element(find.byType(ViosApp)))
        .read(routerProvider)
        .push(Routes.settings),
  );
  await tester.pumpAndSettle();
  final row = find.text('Repeating entries');
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _swipe(WidgetTester tester, String title) async {
  await tester.drag(find.text(title), const Offset(-500, 0));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists each by due day, with its category and amount', (
    tester,
  ) async {
    await _pump(tester, _repository());

    expect(find.byType(RepeatingScreen), findsOneWidget);
    expect(find.text('Claude · Due the 1st'), findsOneWidget);
    expect(find.text('Paychecks · Expected the 25th'), findsOneWidget);
    expect(find.text("Category not in this month's budget"), findsOneWidget);
    expect(find.text(r'$1,000.00'), findsOneWidget);
    final claude = tester.getTopLeft(find.text('Claude')).dy;
    final gym = tester.getTopLeft(find.text('Old gym')).dy;
    final pay = tester.getTopLeft(find.text('Paychecks')).dy;
    expect(claude < gym && gym < pay, isTrue);
  });

  testWidgets('a row opens its newest entry; Back twice returns to Settings', (
    tester,
  ) async {
    await _pump(tester, _repository());
    await tester.tap(find.text('Claude'));
    await tester.pumpAndSettle();
    expect(find.byType(EntrySheet), findsOneWidget);

    // A sheet over Repeating entries.
    expect(find.byType(RepeatingScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(EntrySheet), findsNothing);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(RepeatingScreen), findsNothing);
  });

  testWidgets('a repeat with no entry left says so', (tester) async {
    await _pump(tester, _repository());
    await tester.tap(find.text('Paychecks'));
    await tester.pumpAndSettle();
    expect(find.byType(EntrySheet), findsNothing);
    expect(find.text('Nothing logged for this one yet.'), findsOneWidget);
  });

  testWidgets('the trash on the opened entry deletes it, with Undo', (
    tester,
  ) async {
    final repository = _repository();
    await _pump(tester, repository);
    await tester.tap(find.text('Claude'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete entry'));
    await tester.pumpAndSettle();

    expect(find.text(r'Deleted $20.00 · Claude'), findsOneWidget);
    expect(repository.month.transactions.any((t) => t.id == 't1'), isFalse);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    final back = repository.month.transactions.firstWhere((t) => t.id == 't1');
    expect(back.repeatingId, 'claude');
  });

  testWidgets('a swipe stops it, and Undo brings it back', (tester) async {
    final repository = _repository();
    await _pump(tester, repository);
    await _swipe(tester, 'Claude');

    expect(repository.stopped, {'claude'});
    expect(find.text('Claude'), findsNothing);
    expect(find.text('Stopped repeating. Past entries stay.'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repository.stopped, isEmpty);
    expect(find.text('Claude'), findsOneWidget);
  });

  testWidgets('a stop that fails brings the row back and says so', (
    tester,
  ) async {
    final repository = _repository();
    await _pump(tester, repository);
    repository.saveFailsWith = "Couldn't turn off Every month. Try again.";
    await _swipe(tester, 'Claude');

    expect(tester.takeException(), isNull);
    expect(find.text('Claude'), findsOneWidget);
    expect(
      find.text("Couldn't turn off Every month. Try again."),
      findsOneWidget,
    );
  });

  testWidgets('screen readers can stop a row', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _repository());
    final data = tester.getSemantics(find.text('Claude')).getSemanticsData();
    expect(data.label, contains('Claude · Due the 1st'));
    expect(
      data.customSemanticsActionIds!.map(
        (id) => CustomSemanticsAction.getAction(id)!.label,
      ),
      contains('Stop repeating'),
    );
    handle.dispose();
  });

  testWidgets('empty says how to start one', (tester) async {
    await _pump(tester, _repository(repeats: const []));
    expect(find.text('No repeating entries yet'), findsOneWidget);
    expect(find.textContaining('turn on Every month'), findsOneWidget);
  });

  testWidgets('a load that fails says so, and Try again loads', (tester) async {
    final repository = _repository()..failWith = 'offline';
    await _pump(tester, repository, open: false);
    unawaited(
      ProviderScope.containerOf(tester.element(find.byType(ViosApp)))
          .read(routerProvider)
          .push(Routes.repeating),
    );
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text("Couldn't load your repeating entries."), findsOneWidget);

    repository.failWith = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Claude'), findsOneWidget);
  });

  testWidgets('a first load shows the skeleton', (tester) async {
    final repository = _repository()..hold = Completer<void>().future;
    await _pump(tester, repository, open: false, settle: false);
    await tester.pump();
    unawaited(
      ProviderScope.containerOf(tester.element(find.byType(ViosApp)))
          .read(routerProvider)
          .push(Routes.repeating),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.bySemanticsLabel('Loading your repeating entries'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('large amounts and long names fit at 320dp and 200% text', (
    tester,
  ) async {
    await _pump(
      tester,
      _repository(
        repeats: [
          _repeat(
            'big',
            'claude',
            31,
            cents: 9999999,
            location: 'The Extraordinarily Long Named Appliance Warehouse',
          ),
        ],
      ),
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    final amount = find.text(r'$99,999.99');
    expect(tester.getRect(amount).right, lessThanOrEqualTo(320));
    expect(tester.getRect(amount).left, greaterThanOrEqualTo(0));
  });

  testWidgets('the heading shrinks at 200% text rather than breaking', (
    tester,
  ) async {
    await _pump(
      tester,
      _repository(),
      size: const Size(320, 640),
      textScale: 2,
    );
    final heading = find.descendant(
      of: find.byType(RepeatingScreen),
      matching: find.text('Repeating entries'),
    );
    final paragraph = tester.renderObject<RenderParagraph>(heading);
    // One line, scaled to the width inside the margins.
    expect(
      paragraph.size.height,
      lessThan(paragraph.getMaxIntrinsicHeight(double.infinity) * 1.5),
    );
    expect(tester.getRect(heading).right, lessThanOrEqualTo(296.01));
  });
}
