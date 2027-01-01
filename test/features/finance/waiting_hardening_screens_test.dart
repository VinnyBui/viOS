import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/waiting_entries.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/presentation/add_transaction_screen.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_fitness.dart';

/// The server, reachable or not.
class _Server extends FixtureFinanceRepository {
  _Server() : super(demoMonth);

  var offline = false;

  /// Loads of this month fail, the others answer.
  int? failMonth;
  final refuse = <String>{};

  /// Saves, or month loads, wait for these.
  Completer<void>? gate, loadGate;

  void _connect() {
    if (offline) throw const FinanceFailure('No connection.', offline: true);
  }

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    await loadGate?.future;
    _connect();
    if (month.month == failMonth) {
      throw const FinanceFailure("Couldn't load this month. Try again.");
    }
    return super.loadMonth(month);
  }

  @override
  Future<void> addTransaction({
    required String id,
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
    String? location,
    bool everyMonth = false,
    List<ReceiptLine> items = const [],
    String? splitBillId,
    DateTime? savedAt,
  }) async {
    await gate?.future;
    _connect();
    if (refuse.contains(categoryId)) {
      throw const FinanceFailure("Couldn't save it.", permanent: true);
    }
    await super.addTransaction(
      id: id,
      categoryId: categoryId,
      amountCents: amountCents,
      date: date,
      note: note,
      location: location,
      everyMonth: everyMonth,
      items: items,
      splitBillId: splitBillId,
      savedAt: savedAt,
    );
  }
}

void main() {
  late _Server server;
  late MemoryFitnessStore store;
  late ProviderContainer container;
  late DateTime today;

  setUp(() {
    HomeSettle.played = true;
    server = _Server();
    store = MemoryFitnessStore();
    today = fixtureToday;
    container = ProviderContainer(
      overrides: [
        serverFinanceRepositoryProvider.overrideWithValue(server),
        financePhoneStoreProvider.overrideWithValue(store),
        fitnessUserIdProvider.overrideWithValue('owner'),
        todayProvider.overrideWith((ref) => today),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> save(String id, {String? place, DateTime? date}) => container
      .read(financeRepositoryProvider)
      .addTransaction(
        id: id,
        categoryId: 'eat',
        amountCents: 1250,
        date: date ?? today,
        location: place,
      );

  Future<void> pump(
    WidgetTester tester, {
    double textScale = 1,
    bool reduced = false,
    EntryPrefill? prefill,
  }) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const FinanceHomeScreen()),
        GoRoute(
          path: '/finance/add',
          builder: (_, _) => AddTransactionScreen(prefill: prefill),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.night(),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduced,
            ),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets("This week is hidden when last month's reload failed, with an "
      'entry waiting in it', (tester) async {
    // A Friday whose week began in September.
    today = DateTime(2026, 10, 2);
    await pump(tester);
    expect(find.textContaining('This week · '), findsOneWidget);
    server.gate = Completer();
    await save('a', date: DateTime(2026, 9, 29));
    await tester.pumpAndSettle();
    expect(find.textContaining('This week · '), findsOneWidget);
    server.failMonth = 9;
    container.invalidate(financeMonthProvider(DateTime(2026, 9)));
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);
    expect(find.textContaining('This week · '), findsNothing);
    // Let Riverpod's own retry of the failed month run out.
    server.failMonth = null;
    server.gate!.complete();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  for (final reduced in [false, true]) {
    testWidgets('50 waiting entries with long names, 320dp, 200% text, '
        'reduced motion $reduced', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await container
          .read(financeRepositoryProvider)
          .loadMonth(DateTime(2026, 10));
      server.offline = true;
      for (var i = 0; i < 50; i++) {
        await save(
          'e$i',
          place: 'Corner Bistro and Bakery by the Old Station Square $i',
        );
      }
      await pump(tester, textScale: 2, reduced: reduced);
      await tester.pump(WaitingEntries.lateAfter);
      await tester.pumpAndSettle();
      expect(
        find.text("50 entries are on this phone and send when you're online."),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a screen reader hears Waiting with the row, and the line', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    server.gate = Completer();
    await pump(tester);
    await save('a', place: 'Corner Bistro');
    await tester.pump(WaitingEntries.lateAfter);
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp(r'Corner Bistro[^]*Waiting[^]*12\.50')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        "1 entry is on this phone and sends when you're online.",
      ),
      findsOneWidget,
    );
    server.gate!.complete();
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  Future<void> type(WidgetTester tester, String key) async {
    await tester.tap(find.text(key).last);
    await tester.pump();
  }

  testWidgets('Save and add another, fast and offline, logs each once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await container
        .read(financeRepositoryProvider)
        .loadMonth(DateTime(2026, 10));
    server.offline = true;
    await pump(tester);
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    for (final key in ['1', '2', '3']) {
      await type(tester, key);
      await tester.tap(find.text('Save and add another'));
      // A second tap before the first is done.
      await tester.tap(find.text('Save and add another'));
      await tester.pump();
    }
    final waiting = container.read(waitingEntriesProvider);
    expect(waiting.map((e) => e.transaction.amountCents), [100, 200, 300]);
    expect(waiting.map((e) => e.id).toSet(), hasLength(3));
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('New entry from a split group, offline, says it saved once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await container
        .read(financeRepositoryProvider)
        .loadMonth(DateTime(2026, 10));
    server
      ..offline = true
      ..gate = Completer();
    var saved = 0;
    await pump(
      tester,
      prefill: EntryPrefill(amountCents: 900, onSaved: () => saved++),
    );
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, 1);
    expect(find.byType(AddTransactionScreen), findsNothing);
    expect(container.read(waitingEntriesProvider), hasLength(1));
    server.gate!.complete();
    await tester.pumpAndSettle();
    await tester.pump(WaitingEntries.lateAfter);
  });
}
