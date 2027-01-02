import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/data/entry_send_sync.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/queued_finance_repository.dart';
import 'package:vi_os/features/finance/data/waiting_entries.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/domain/waiting_entry.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/onboarding/data/onboarding_providers.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_fitness.dart';

/// The server, with a connection that can drop before or after it saves.
class _Server extends FixtureFinanceRepository {
  _Server() : super(freshMonth);

  var offline = false;

  /// The next save lands, but its reply doesn't arrive.
  var loseReply = false;

  /// Categories the server refuses for good.
  final refuse = <String>{};

  /// Saves wait for this.
  Completer<void>? gate;

  /// Month loads take this long.
  var slow = Duration.zero;

  /// The id of every save tried, and when the user saved it.
  final tries = <String>[];
  final savedAts = <DateTime?>[];

  List<Transaction> get rows => month.transactions;

  void _connect() {
    if (offline) throw const FinanceFailure('No connection.', offline: true);
  }

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    _connect();
    if (slow > Duration.zero) await Future<void>.delayed(slow);
    final stored = await super.loadMonth(month);
    return FinanceMonth(
      month: month,
      categories: stored.categories,
      transactions: [
        for (final t in stored.transactions)
          if (t.date.month == month.month) t,
      ],
      repeating: stored.repeating,
    );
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
    tries.add(id);
    savedAts.add(savedAt);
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
    if (loseReply) {
      loseReply = false;
      throw const FinanceFailure('No response.', offline: true);
    }
  }

  @override
  Future<void> deleteTransaction(String id) async {
    _connect();
    await super.deleteTransaction(id);
  }

  @override
  Future<void> updateTransaction(
    Transaction transaction, {
    Transaction? from,
  }) async {
    _connect();
    await super.updateTransaction(transaction, from: from);
  }
}

class _User extends Notifier<String?> {
  @override
  String? build() => 'owner';

  void set(String? id) => state = id;
}

final _user = NotifierProvider<_User, String?>(_User.new);

void main() {
  late _Server server;
  late MemoryFitnessStore store;
  late ProviderContainer container;
  late DateTime today;

  ProviderContainer make() {
    final c = ProviderContainer(
      overrides: [
        serverFinanceRepositoryProvider.overrideWithValue(server),
        financePhoneStoreProvider.overrideWithValue(store),
        fitnessUserIdProvider.overrideWith((ref) => ref.watch(_user)),
        todayProvider.overrideWith((ref) => today),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    server = _Server();
    store = MemoryFitnessStore();
    today = fixtureToday;
    container = make();
  });

  FinanceRepository repo() => container.read(financeRepositoryProvider);
  WaitingEntries queue() => container.read(waitingEntriesProvider.notifier);
  List<WaitingEntry> waiting() => container.read(waitingEntriesProvider);

  Future<void> save(
    String id, {
    int cents = 500,
    String category = 'eat',
    bool everyMonth = false,
    DateTime? date,
    List<ReceiptLine> items = const [],
  }) => repo().addTransaction(
    id: id,
    categoryId: category,
    amountCents: cents,
    date: date ?? fixtureToday,
    everyMonth: everyMonth,
    items: items,
  );

  /// Lets a send, and the reload after it, finish.
  Future<void> settle() async {
    await queue().send();
    await pumpEventQueue();
  }

  Transaction waitingAs(String id) =>
      waiting().firstWhere((e) => e.id == id).transaction;

  test('it is on the phone, and counted, before it is sent', () async {
    server.gate = Completer();
    await save('a');
    expect(store.values['finance.owner.waiting'], contains('"a"'));
    expect(server.rows, isEmpty);
    final month = freshMonth.withWaiting(waiting());
    expect(month.spentCents('eat'), 500);
    expect(waiting().single.late, isFalse);

    server.gate!.complete();
    await settle();
    expect(server.rows.single.id, 'a');
    expect(waiting(), isEmpty);
    expect(store.values['finance.owner.waiting'], isNull);
  });

  test(
    'it survives a restart and is sent with the time it was saved',
    () async {
      server.offline = true;
      final savedAt = DateTime.utc(2026, 10, 24, 18, 30);
      await repo().addTransaction(
        id: 'a',
        categoryId: 'eat',
        amountCents: 500,
        date: DateTime(2026, 10, 24, 23, 59),
        note: ' Noodles ',
        items: const [ReceiptLine(name: 'Soup', cents: 500, myCents: 250)],
        splitBillId: 'bill',
        everyMonth: true,
        savedAt: savedAt,
      );
      await settle();
      container.dispose();

      container = make();
      final kept = waiting().single;
      expect(kept.late, isTrue);
      expect(kept.everyMonth, isTrue);
      expect(kept.transaction.date, DateTime(2026, 10, 24));
      expect(kept.transaction.note, 'Noodles');
      expect(kept.transaction.splitBillId, 'bill');
      expect(kept.transaction.items.single.myCents, 250);

      server
        ..offline = false
        ..savedAts.clear();
      await settle();
      expect(server.savedAts, [savedAt]);
      expect(server.rows.single.items.single.name, 'Soup');
      expect(server.repeats, hasLength(1));
    },
  );

  test('a save that landed with no reply is one row', () async {
    server.loseReply = true;
    await save('a');
    await pumpEventQueue();
    expect(server.rows, hasLength(1));
    expect(waiting().single.tried, isTrue);
    expect(waiting().single.late, isTrue);

    await settle();
    expect(server.rows, hasLength(1));
    expect(waiting(), isEmpty);
  });

  test('entries go oldest first', () async {
    server.offline = true;
    for (final id in ['a', 'b', 'c']) {
      await save(id);
    }
    await settle();
    server
      ..offline = false
      ..tries.clear();
    await settle();
    expect(server.tries, ['a', 'b', 'c']);
  });

  test(
    'a refused one is marked, skipped and does not hold up others',
    () async {
      server.refuse.add('gone');
      server.offline = true;
      await save('a', category: 'gone');
      await save('b');
      await settle();
      server.offline = false;
      await settle();
      expect(server.rows.single.id, 'b');
      final kept = waiting().single;
      expect(kept.refused, WaitingEntries.refusedMessage);
      expect(queue().hasUnsent, isFalse);

      server.tries.clear();
      await settle();
      expect(server.tries, isEmpty);

      await repo().updateTransaction(
        kept.transaction.copyWith(categoryId: 'eat'),
      );
      await settle();
      expect(server.rows, hasLength(2));
      expect(waiting(), isEmpty);
    },
  );

  test('a failure that is not offline tries each once, then waits', () async {
    server.saveFailsWith = 'Try again.';
    await save('a');
    await save('b');
    await pumpEventQueue();
    server.tries.clear();
    await settle();
    expect(server.tries, ['a', 'b']);
    expect(waiting(), hasLength(2));
    expect(waiting().first.refused, isNull);
  });

  test('an edit from a copy that is behind keeps the newer amount', () async {
    server.offline = true;
    await save('a');
    await settle();
    final behind = waitingAs('a');
    await repo().updateTransaction(
      behind.copyWith(amountCents: 900),
      from: behind,
    );
    await repo().updateTransaction(behind.copyWith(note: 'Soup'), from: behind);

    server.offline = false;
    await settle();
    expect(server.rows.single.amountCents, 900);
    expect(server.rows.single.note, 'Soup');
  });

  test('a change while sending is sent after it', () async {
    server.gate = Completer();
    await save('a');
    await pumpEventQueue();
    await repo().updateTransaction(waitingAs('a').copyWith(amountCents: 900));
    expect(waitingAs('a').amountCents, 900);

    server.gate!.complete();
    await settle();
    expect(server.rows.single.amountCents, 900);
    expect(waiting(), isEmpty);
  });

  test('a delete while sending deletes it on the server', () async {
    server.gate = Completer();
    await save('a');
    await pumpEventQueue();
    await repo().deleteTransaction('a');
    expect(freshMonth.withWaiting(waiting()).transactions, isEmpty);

    server.gate!.complete();
    await settle();
    expect(server.rows, isEmpty);
    expect(waiting(), isEmpty);
  });

  test(
    'an untried entry is deleted for good, a tried one leaves a tombstone',
    () async {
      server.gate = Completer();
      await save('a');
      await pumpEventQueue();
      await save('b');
      await repo().deleteTransaction('b');
      expect(waiting().map((e) => e.id), ['a']);
      await repo().deleteTransaction('a');
      expect(waiting().single.deleted, isTrue);

      server.gate!.complete();
      await settle();
      expect(server.tries, ['a']);
      expect(server.rows, isEmpty);
    },
  );

  test('deleting one that landed stops the repeat it started', () async {
    server.loseReply = true;
    await save('a', everyMonth: true);
    await pumpEventQueue();
    await repo().deleteTransaction('a');
    await settle();
    expect(server.rows, isEmpty);
    expect(server.stopped, {server.repeats.single.id});
  });

  test('Undo puts it back with everything, before and after the server '
      'delete', () async {
    server.offline = true;
    await save('a', everyMonth: true);
    await save('b');
    await settle();

    final a = waitingAs('a');
    await repo().deleteTransaction('a');
    await repo().restoreTransaction(a);
    expect(waiting().map((e) => e.id), ['a', 'b']);
    expect(waiting().first.everyMonth, isTrue);
    expect(waiting().first.deleted, isFalse);

    server.offline = false;
    server.gate = Completer()..complete();
    await repo().deleteTransaction('a');
    await settle();
    expect(server.rows.map((t) => t.id), ['b']);
    await repo().restoreTransaction(a);
    await settle();
    expect(server.rows.map((t) => t.id), ['b', 'a']);
    expect(
      server.repeats.where((r) => !server.stopped.contains(r.id)),
      hasLength(1),
    );
  });

  test('a sent entry is changed on the server', () async {
    await save('a');
    await settle();
    await repo().updateTransaction(
      server.rows.single.copyWith(amountCents: 700),
    );
    expect(server.rows.single.amountCents, 700);
    server.offline = true;
    await expectLater(
      repo().deleteTransaction('a'),
      throwsA(isA<FinanceFailure>()),
    );
    expect(waiting(), isEmpty);
  });

  test('another user never sees or sends them', () async {
    server.offline = true;
    await save('a');
    await settle();
    server
      ..offline = false
      ..tries.clear();

    container.read(_user.notifier).set('sibling');
    expect(waiting(), isEmpty);
    await settle();
    expect(server.tries, isEmpty);

    container.read(_user.notifier).set(null);
    expect(waiting(), isEmpty);
    await settle();
    expect(server.tries, isEmpty);

    container.read(_user.notifier).set('owner');
    expect(waiting().single.id, 'a');
    await settle();
    expect(server.rows.single.id, 'a');
  });

  test('a change of user during a send touches nothing', () async {
    server.gate = Completer();
    await save('a');
    await pumpEventQueue();
    final before = store.values['finance.owner.waiting'];
    container.read(_user.notifier).set('sibling');
    expect(waiting(), isEmpty);
    server.gate!.complete();
    await settle();
    expect(store.values['finance.owner.waiting'], before);
    expect(waiting(), isEmpty);
  });

  test('with nobody signed in it goes straight to the server', () async {
    container.read(_user.notifier).set(null);
    server.offline = true;
    await expectLater(save('a'), throwsA(isA<FinanceFailure>()));
    expect(store.values, isEmpty);
  });

  group('the kept month', () {
    final october = DateTime(2026, 10);
    final november = DateTime(2026, 11);

    Future<FinanceMonth> load(DateTime month) => repo().loadMonth(month);

    test('shows when the server cannot be reached', () async {
      server.month = demoMonth;
      expect((await load(october)).fromPhone, isFalse);
      server.offline = true;
      final kept = await load(october);
      expect(kept.fromPhone, isTrue);
      expect(kept.transactions, hasLength(demoMonth.transactions.length));
      expect(kept.spentCents('eat'), demoMonth.spentCents('eat'));
      expect(container.read(monthFromPhoneProvider), isTrue);
    });

    test(
      'on the first of the month lends its budget, not its entries',
      () async {
        server.month = demoMonth;
        await load(october);
        server.offline = true;
        today = november;
        container.invalidate(todayProvider);
        final month = await load(november);
        expect(month.month, november);
        expect(month.fromPhone, isTrue);
        expect(month.categories, hasLength(demoMonth.categories.length));
        expect(month.transactions, isEmpty);
      },
    );

    test('with nothing kept the error stays', () async {
      server.offline = true;
      await expectLater(load(october), throwsA(isA<FinanceFailure>()));
    });

    test('is not used for a failure that is not offline', () async {
      await load(october);
      server.failWith = 'Try again.';
      await expectLater(load(october), throwsA(isA<FinanceFailure>()));
    });

    test('is filed by user', () async {
      await load(october);
      server.offline = true;
      container.read(_user.notifier).set('sibling');
      await expectLater(load(october), throwsA(isA<FinanceFailure>()));
    });

    test('keeps this month and the latest other one', () async {
      for (final m in [8, 9, 10, 7]) {
        await load(DateTime(2026, m));
      }
      final raw = store.values['finance.owner.months']!;
      expect(raw, contains('"2026-10"'));
      expect(raw, contains('"2026-09"'));
      expect(raw, isNot(contains('"2026-08"')));
      expect(raw, isNot(contains('"2026-07"')));
    });

    test('gains an entry once the server has it', () async {
      await load(october);
      await save('a');
      await settle();
      server.offline = true;
      expect((await load(october)).transactions.single.id, 'a');
    });

    test('follows a change, a delete and an Undo the server took', () async {
      await load(october);
      await save('a');
      await settle();
      final sent = server.rows.single;

      await repo().updateTransaction(sent.copyWith(amountCents: 999));
      server.offline = true;
      expect((await load(october)).transactions.single.amountCents, 999);

      server.offline = false;
      await repo().deleteTransaction('a');
      server.offline = true;
      expect((await load(october)).transactions, isEmpty);

      server.offline = false;
      await repo().restoreTransaction(sent);
      server.offline = true;
      expect((await load(october)).transactions.single.id, 'a');
    });

    test('a new month gains one sent before it was ever loaded', () async {
      await load(october);
      await save('a', date: november);
      await settle();
      server.offline = true;
      final month = await load(november);
      expect(month.transactions.single.id, 'a');
      expect(month.categories, isNotEmpty);
    });
  });

  test('a kept month keeps each due day, and an old copy still loads', () {
    final json = jsonDecode(jsonEncode(monthToJson(freshMonth)));
    final month = monthFromJson(json as Map<String, Object?>);
    expect(month.category('claude')!.dueDay, 1);
    expect(month.category('pay')!.dueDay, isNull);

    for (final c in json['categories'] as List) {
      (c as Map).remove('due');
    }
    expect(monthFromJson(json).category('claude')!.dueDay, isNull);
  });

  group('a weak signal', () {
    final october = DateTime(2026, 10);

    testWidgets('the kept month stands in, then the late one is kept', (
      tester,
    ) async {
      await repo().loadMonth(october);
      container = make();
      server.slow = const Duration(seconds: 10);

      final first = repo().loadMonth(october);
      await tester.pump(QueuedFinanceRepository.patience);
      expect((await first).fromPhone, isTrue);
      expect(container.read(monthFromPhoneProvider), isTrue);

      await tester.pump(const Duration(seconds: 6));
      server.slow = Duration.zero;
      expect((await repo().loadMonth(october)).fromPhone, isFalse);
      expect(container.read(monthFromPhoneProvider), isFalse);
    });

    testWidgets('the screen takes the late answer without a retry', (
      tester,
    ) async {
      await repo().loadMonth(october);
      container = make();
      server.slow = const Duration(seconds: 10);
      final month = financeMonthProvider(october);
      container.listen(month, (_, _) {});

      await tester.pump(QueuedFinanceRepository.patience);
      await tester.pump();
      expect(container.read(month).value!.fromPhone, isTrue);

      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(container.read(month).value!.fromPhone, isFalse);
      expect(container.read(monthFromPhoneProvider), isFalse);
    });

    testWidgets('a reload waits for the server', (tester) async {
      await repo().loadMonth(october);
      server.slow = const Duration(seconds: 10);

      final again = repo().loadMonth(october);
      await tester.pump(const Duration(seconds: 10));
      expect((await again).fromPhone, isFalse);
    });
  });

  group('withWaiting', () {
    Transaction tx(String id, DateTime date, {String? repeating}) =>
        Transaction(
          id: id,
          categoryId: 'eat',
          amountCents: 100,
          date: date,
          repeatingId: repeating,
        );

    FinanceMonth month(List<Transaction> t) => FinanceMonth(
      month: DateTime(2026, 10),
      categories: freshMonth.categories,
      transactions: t,
      fromPhone: true,
    );

    test('is the same month when nothing touches it', () {
      final m = month([]);
      expect(m.withWaiting(const []), same(m));
      expect(
        m.withWaiting([WaitingEntry(transaction: tx('a', DateTime(2026, 9)))]),
        same(m),
      );
    });

    test('replaces, moves and drops by id', () {
      final m =
          month([
            tx('a', DateTime(2026, 10, 1), repeating: 'r'),
            tx('b', DateTime(2026, 10, 2)),
            tx('c', DateTime(2026, 10, 3)),
          ]).withWaiting([
            WaitingEntry(transaction: tx('a', DateTime(2026, 10, 9))),
            WaitingEntry(transaction: tx('b', DateTime(2026, 9, 2))),
            WaitingEntry(
              transaction: tx('c', DateTime(2026, 10, 3)),
              deleted: true,
            ),
          ]);
      expect(m.transactions.single.date, DateTime(2026, 10, 9));
      expect(m.transactions.single.repeatingId, 'r');
      expect(m.fromPhone, isTrue);
    });
  });

  group('on screen', () {
    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const EntrySendSync(child: SizedBox()),
        ),
      );
      await tester.pump();
    }

    Future<void> wait(WidgetTester tester, [Duration? time]) async {
      await tester.pump(time ?? EntrySendSync.every);
      await tester.pump();
    }

    testWidgets('the mark shows 3 seconds after a send that hangs', (
      tester,
    ) async {
      await pump(tester);
      server.gate = Completer();
      await save('a');
      await wait(tester, const Duration(seconds: 2));
      expect(waiting().single.late, isFalse);
      await wait(tester, const Duration(seconds: 1));
      expect(waiting().single.late, isTrue);
      server.gate!.complete();
      await tester.pumpAndSettle();
      expect(waiting(), isEmpty);
    });

    testWidgets('the mark shows as soon as a try fails', (tester) async {
      await pump(tester);
      server.offline = true;
      await save('a');
      await tester.pump();
      expect(waiting().single.late, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the timer sends it, then stops', (tester) async {
      await pump(tester);
      server.offline = true;
      await save('a');
      await tester.pump();
      server
        ..offline = false
        ..tries.clear();
      await wait(tester);
      await tester.pumpAndSettle();
      expect(server.rows.single.id, 'a');
      await wait(tester);
      expect(server.tries, ['a']);
    });

    testWidgets('coming back to the app sends it', (tester) async {
      await pump(tester);
      server.offline = true;
      await save('a');
      await tester.pump();
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      server
        ..offline = false
        ..tries.clear();
      await wait(tester);
      expect(server.tries, isEmpty);
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(server.rows.single.id, 'a');
    });

    testWidgets('one left from last time is sent at launch', (tester) async {
      server.offline = true;
      await save('a');
      await tester.pump();
      container.dispose();
      server.offline = false;
      container = make();
      await pump(tester);
      await tester.pumpAndSettle();
      expect(server.rows.single.id, 'a');
    });

    testWidgets('nothing is sent during the tour', (tester) async {
      await pump(tester);
      server.offline = true;
      await save('a');
      await tester.pump();
      container.read(tourActiveProvider.notifier).set(true);
      server
        ..offline = false
        ..tries.clear();
      await wait(tester);
      expect(server.tries, isEmpty);
      container.read(tourActiveProvider.notifier).set(false);
      await tester.pumpAndSettle();
      expect(server.rows.single.id, 'a');
    });

    testWidgets('a month from the phone reloads until the server answers', (
      tester,
    ) async {
      await pump(tester);
      final month = financeMonthProvider(DateTime(2026, 10));
      container.listen(month, (_, _) {});
      await tester.pumpAndSettle();
      server.offline = true;
      container.invalidate(month);
      await tester.pumpAndSettle();
      expect(container.read(month).value!.fromPhone, isTrue);
      server.offline = false;
      await wait(tester);
      await tester.pumpAndSettle();
      expect(container.read(month).value!.fromPhone, isFalse);
    });
  });
}
