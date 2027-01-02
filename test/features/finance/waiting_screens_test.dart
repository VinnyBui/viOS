import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vi_os/core/router/sheet_page.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/waiting_entries.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/presentation/add_transaction_screen.dart';
import 'package:vi_os/features/finance/presentation/entry_sheet.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/onboarding/presentation/tour.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_fitness.dart';

/// The server, reachable or not.
class _Server extends FixtureFinanceRepository {
  _Server() : super(demoMonth);

  var offline = false;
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

const _offlineLine = 'Offline. Showing this month as last loaded.';
const _oneWaiting = "1 entry is on this phone and sends when you're online.";
const _oneRefused = "1 entry couldn't be sent. Open it to fix it.";
const _waitingStatus = "Waiting. Sends when you're online.";

void main() {
  late _Server server;
  late MemoryFitnessStore store;
  late ProviderContainer container;

  setUp(() {
    HomeSettle.played = true;
    server = _Server();
    store = MemoryFitnessStore();
    container = ProviderContainer(
      overrides: [
        serverFinanceRepositoryProvider.overrideWithValue(server),
        financePhoneStoreProvider.overrideWithValue(store),
        fitnessUserIdProvider.overrideWithValue('owner'),
        todayProvider.overrideWithValue(fixtureToday),
      ],
    );
    addTearDown(container.dispose);
  });

  WaitingEntries queue() => container.read(waitingEntriesProvider.notifier);

  Future<void> save(String id, {String place = 'Night Market'}) => container
      .read(financeRepositoryProvider)
      .addTransaction(
        id: id,
        categoryId: 'eat',
        amountCents: 1250,
        date: fixtureToday,
        location: place,
      );

  Future<void> pump(WidgetTester tester, {double textScale = 1}) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const FinanceHomeScreen()),
        GoRoute(
          path: '/finance/add',
          builder: (_, _) => const AddTransactionScreen(),
        ),
        GoRoute(
          path: '/finance/entry',
          pageBuilder: (_, state) => SheetPage<Transaction>(
            key: state.pageKey,
            theme: AppTheme.night(),
            child: EntrySheet(transaction: state.extra! as Transaction),
          ),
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
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Past the point where a queued entry counts as late.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(WaitingEntries.lateAfter);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String title) async {
    final row = find.text(title);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  testWidgets('a waiting entry is marked and counted, then the mark goes', (
    tester,
  ) async {
    server.gate = Completer();
    await pump(tester);
    await save('a');
    await tester.pumpAndSettle();
    // Not late yet: on Home with no mark.
    expect(find.text('Night Market'), findsOneWidget);
    expect(find.textContaining('Waiting'), findsNothing);
    expect(find.text(_oneWaiting), findsNothing);

    await wait(tester);
    expect(find.text(_oneWaiting), findsOneWidget);
    expect(find.textContaining('Waiting'), findsOneWidget);
    expect(find.byIcon(Icons.schedule), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Night Market[^]*Waiting')),
      findsOneWidget,
    );
    expect(find.text(_offlineLine), findsNothing);

    await save('b', place: 'Bakery');
    await wait(tester);
    expect(
      find.text("2 entries are on this phone and send when you're online."),
      findsOneWidget,
    );

    server.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('on this phone'), findsNothing);
    expect(find.textContaining('Waiting'), findsNothing);
    expect(find.text('Night Market'), findsOneWidget);
    expect(find.text('Bakery'), findsOneWidget);
  });

  testWidgets("the row stays between being sent and the month reloading", (
    tester,
  ) async {
    server.gate = Completer();
    await pump(tester);
    await save('a');
    await wait(tester);

    server.loadGate = Completer();
    server.gate!.complete();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('Night Market'), findsOneWidget);
    }
    expect(find.text(_oneWaiting), findsNothing);
    server.loadGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Night Market'), findsOneWidget);
  });

  testWidgets('a refused entry says so on Home and on Entry', (tester) async {
    server.refuse.add('eat');
    await pump(tester);
    await save('a');
    await tester.pumpAndSettle();
    expect(find.text(_oneRefused), findsOneWidget);
    expect(find.textContaining('Not sent'), findsOneWidget);
    expect(find.textContaining('on this phone'), findsNothing);

    await open(tester, 'Night Market');
    expect(find.textContaining(WaitingEntries.refusedMessage), findsOneWidget);
    expect(find.textContaining(_waitingStatus), findsNothing);
    expect(find.text('Every month'), findsNothing);
  });

  testWidgets('offline, Home shows the last month loaded', (tester) async {
    await container
        .read(financeRepositoryProvider)
        .loadMonth(DateTime(2026, 10));
    server.offline = true;
    await pump(tester);
    expect(find.text(_offlineLine), findsOneWidget);
    expect(find.textContaining('on this phone'), findsNothing);
  });

  testWidgets('editing a waiting entry shows on Home at once, with no error', (
    tester,
  ) async {
    server.offline = true;
    await container
        .read(financeRepositoryProvider)
        .loadMonth(DateTime(2026, 10))
        .then((_) {}, onError: (_) {});
    server.offline = false;
    await pump(tester);
    server.offline = true;
    await save('a');
    await tester.pumpAndSettle();
    await open(tester, 'Night Market');
    expect(find.textContaining(_waitingStatus), findsOneWidget);
    expect(find.text('Every month'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('amount')), '31.40');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.error_outline), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining('31.40'), findsOneWidget);
  });

  testWidgets('sent while open: the line goes, and Undo keeps the repeat', (
    tester,
  ) async {
    server.gate = Completer();
    await pump(tester);
    await container
        .read(financeRepositoryProvider)
        .addTransaction(
          id: 'a',
          categoryId: 'eat',
          amountCents: 1250,
          date: fixtureToday,
          location: 'Night Market',
          everyMonth: true,
        );
    await wait(tester);
    await open(tester, 'Night Market');
    expect(find.textContaining(_waitingStatus), findsOneWidget);

    server.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining(_waitingStatus), findsNothing);
    expect(find.text('Every month'), findsNothing);

    final repeat = server.repeats.single.id;
    await tester.tap(find.byTooltip('Delete entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(
      server.month.transactions.singleWhere((t) => t.id == 'a').repeatingId,
      repeat,
    );
  });

  testWidgets('an entry opened after it was sent has Every month', (
    tester,
  ) async {
    await pump(tester);
    await save('a');
    await tester.pumpAndSettle();
    await open(tester, 'Night Market');
    expect(find.text('Every month'), findsOneWidget);
    expect(find.textContaining(_waitingStatus), findsNothing);
  });

  testWidgets('Save closes at once with the server unreachable', (
    tester,
  ) async {
    await container
        .read(financeRepositoryProvider)
        .loadMonth(DateTime(2026, 10));
    server.offline = true;
    await pump(tester);
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    for (final key in ['7', '7']) {
      await tester.tap(find.text(key).last);
    }
    await tester.pump();
    // A server that never answers can't be what Save waits for.
    server.gate = Completer();
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(AddTransactionScreen), findsNothing);
    expect(find.textContaining('77.00'), findsOneWidget);
    server.gate!.complete();
    await tester.pumpAndSettle();
    await wait(tester);
    expect(find.text(_oneWaiting), findsOneWidget);
  });

  testWidgets('320dp at 200% text has room for every line', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await container
        .read(financeRepositoryProvider)
        .loadMonth(DateTime(2026, 10));
    server.refuse.add('care');
    await container
        .read(financeRepositoryProvider)
        .addTransaction(
          id: 'r',
          categoryId: 'care',
          amountCents: 9999999,
          date: fixtureToday,
          location: 'Night Market and Bakery by the Station Square',
        );
    await queue().send();
    server.offline = true;
    await save('a');
    await pump(tester, textScale: 2);
    await wait(tester);
    expect(find.text(_offlineLine), findsOneWidget);
    expect(find.text(_oneWaiting), findsOneWidget);
    expect(find.text(_oneRefused), findsOneWidget);
    expect(tester.takeException(), isNull);
    await open(tester, 'Night Market and Bakery by the Station Square');
    expect(find.textContaining(WaitingEntries.refusedMessage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tour shows none of them', (tester) async {
    server.offline = true;
    await save('a');
    await queue().send();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.night(), home: const TourScreen()),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('on this phone'), findsNothing);
    expect(find.textContaining('Waiting'), findsNothing);
    container.read(tourActiveProvider.notifier).set(false);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
