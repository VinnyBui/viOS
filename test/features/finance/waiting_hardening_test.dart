import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/queued_finance_repository.dart';
import 'package:vi_os/features/finance/data/waiting_entries.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/domain/waiting_entry.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_fitness.dart';

class _Server extends FixtureFinanceRepository {
  _Server() : super(freshMonth);

  var offline = false;
  var loseReply = false;

  /// Saving these fails, though the server can be reached.
  final failing = <String>{};
  Completer<void>? gate, deleteGate;

  /// Month loads that wait, by month.
  final loadGates = <int, Completer<void>>{};
  var adds = 0;

  List<Transaction> get rows => month.transactions;

  void _connect() {
    if (offline) throw const FinanceFailure('No connection.', offline: true);
  }

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    _connect();
    // What the server had when asked, however long the reply takes.
    final stored = await super.loadMonth(month);
    final answer = FinanceMonth(
      month: month,
      categories: stored.categories,
      transactions: [
        for (final t in stored.transactions)
          if (t.date.month == month.month) t,
      ],
      repeating: stored.repeating,
    );
    await loadGates[month.month]?.future;
    return answer;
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
    adds++;
    await gate?.future;
    _connect();
    if (failing.contains(id)) throw const FinanceFailure("Couldn't save it.");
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
    await deleteGate?.future;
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
    bool everyMonth = false,
    List<ReceiptLine> items = const [],
    DateTime? date,
  }) => repo().addTransaction(
    id: id,
    categoryId: 'eat',
    amountCents: cents,
    date: date ?? fixtureToday,
    everyMonth: everyMonth,
    items: items,
  );

  Future<void> settle() async {
    await queue().send();
    await pumpEventQueue();
  }

  Transaction copyOf(String id) =>
      waiting().firstWhere((e) => e.id == id).transaction;

  /// Saved, landed on the server, reply lost.
  Future<void> landUnheard(String id, {bool everyMonth = false}) async {
    server.loseReply = true;
    await save(id, everyMonth: everyMonth);
    await pumpEventQueue();
    expect(server.rows.map((t) => t.id), [id]);
    expect(waiting().single.tried, isTrue);
  }

  test('reply lost, then edited: one row with the new values', () async {
    await landUnheard('a');
    await repo().updateTransaction(copyOf('a').copyWith(amountCents: 900));
    await settle();
    expect(server.rows.map((t) => t.amountCents), [900]);
    expect(waiting(), isEmpty);
  });

  test('reply lost, then deleted offline: gone after reconnect', () async {
    await landUnheard('a');
    server.offline = true;
    await repo().deleteTransaction('a');
    await settle();
    expect(freshMonth.withWaiting(waiting()).transactions, isEmpty);
    server.offline = false;
    await settle();
    expect(server.rows, isEmpty);
    expect(waiting(), isEmpty);
  });

  test('reply lost, deleted, sent, then Undo: back once', () async {
    await landUnheard('a');
    final t = copyOf('a');
    await repo().deleteTransaction('a');
    await settle();
    expect(server.rows, isEmpty);
    await repo().restoreTransaction(t);
    await settle();
    expect(server.rows.map((t) => t.id), ['a']);
    expect(waiting(), isEmpty);
  });

  test('every month, reply lost, then deleted: the repeat stops', () async {
    await landUnheard('a', everyMonth: true);
    await repo().deleteTransaction('a');
    await settle();
    expect(server.rows, isEmpty);
    expect(server.stopped, hasLength(1));
  });

  test('Undo while the delete is on its way keeps the entry', () async {
    await landUnheard('a');
    final t = copyOf('a');
    server.deleteGate = Completer();
    await repo().deleteTransaction('a');
    await pumpEventQueue();
    await repo().restoreTransaction(t);
    server.deleteGate!.complete();
    await settle();
    expect(server.rows.map((t) => t.id), ['a']);
    expect(waiting(), isEmpty);
  });

  test('deleted while the save is on its way: not left behind', () async {
    server.gate = Completer();
    await save('a');
    await pumpEventQueue();
    await repo().deleteTransaction('a');
    server.gate!.complete();
    await settle();
    expect(server.rows, isEmpty);
    expect(waiting(), isEmpty);
  });

  test('several saves offline, then sent once each, oldest first', () async {
    server.offline = true;
    await Future.wait([for (var i = 0; i < 8; i++) save('e$i')]);
    await settle();
    expect(waiting(), hasLength(8));
    server.offline = false;
    await Future.wait([queue().send(), queue().send(), queue().send()]);
    await pumpEventQueue();
    expect(server.rows.map((t) => t.id), [for (var i = 0; i < 8; i++) 'e$i']);
    expect(waiting(), isEmpty);
  });

  test('a split share keeps its items through a lost reply', () async {
    server.loseReply = true;
    await save(
      'a',
      items: const [ReceiptLine(name: 'Soup', cents: 500, myCents: 250)],
    );
    await pumpEventQueue();
    await settle();
    expect(server.rows.single.items.single.myCents, 250);
  });

  test('another user mid-send never gets the first one\'s entry', () async {
    server.gate = Completer();
    await save('a');
    await pumpEventQueue();
    container.read(_user.notifier).set('guest');
    expect(waiting(), isEmpty);
    server.gate!.complete();
    await pumpEventQueue();
    // Still filed for its owner, to be confirmed at their next sign-in.
    expect(store.values['finance.owner.waiting'], contains('"a"'));
    expect(store.values['finance.guest.waiting'], isNull);
    container.read(_user.notifier).set('owner');
    expect(waiting().single.id, 'a');
    await settle();
    expect(server.rows.map((t) => t.id), ['a']);
    expect(waiting(), isEmpty);
  });

  test('saved offline in October, sent in November, dated October', () async {
    await container.read(financeMonthProvider(DateTime(2026, 10)).future);
    server.offline = true;
    await save('a', date: DateTime(2026, 10, 31));
    today = DateTime(2026, 11, 1);
    container.invalidate(todayProvider);
    final nov = await repo().loadMonth(DateTime(2026, 11));
    expect(nov.fromPhone, isTrue);
    expect(nov.withWaiting(waiting()).transactions, isEmpty);
    server.offline = false;
    await settle();
    expect(server.rows.single.date, DateTime(2026, 10, 31));
    server.offline = true;
    final oct = await repo().loadMonth(DateTime(2026, 10));
    expect(oct.transactions.map((t) => t.id), ['a']);
  });

  /// One stored entry the app can't read, beside a good one.
  Future<void> seedBadItem() async {
    server.offline = true;
    await save('good');
    await settle();
    final list = jsonDecode(store.values['finance.owner.waiting']!) as List;
    list.add({
      'transaction': <String, Object?>{'id': 'bad'},
    });
    store.values['finance.owner.waiting'] = jsonEncode(list);
    container = make();
  }

  test('an Every month entry moved to another month, then deleted, leaves no '
      'repeat behind', () async {
    await landUnheard('a', everyMonth: true);
    final kept = waiting().single.transaction;
    server.offline = true;
    await repo().updateTransaction(kept.copyWith(date: DateTime(2026, 9, 30)));
    await repo().deleteTransaction('a');
    await settle();
    server.offline = false;
    await settle();
    expect(server.rows, isEmpty);
    expect(server.stopped, hasLength(1));
  });

  test('one that keeps failing does not hold up the next', () async {
    server.failing.add('a');
    await save('a');
    await save('b');
    await pumpEventQueue();
    expect(server.rows.map((t) => t.id), ['b']);
    server.failing.clear();
    await settle();
    expect(server.rows.map((t) => t.id), unorderedEquals(['a', 'b']));
  });

  test('one unreadable entry does not hide the others', () async {
    await seedBadItem();
    expect(waiting().map((e) => e.id), ['good']);
  });

  test('one unreadable entry: the next save does not erase the rest', () async {
    await seedBadItem();
    await save('new');
    await pumpEventQueue();
    expect(store.values['finance.owner.waiting'], contains('"good"'));
  });

  test('an unreadable stored list is not overwritten', () async {
    server.offline = true;
    store.values['finance.owner.waiting'] = '[{"transaction":{"id":"old"';
    await save('new');
    await pumpEventQueue();
    expect(store.values.values.join(), contains('"old"'));
  });

  test('a month still from the phone keeps being retried after another '
      'month loads', () async {
    await repo().loadMonth(DateTime(2026, 9));
    await repo().loadMonth(DateTime(2026, 10));
    container = make();
    server.loadGates[10] = Completer();
    server.loadGates[9] = Completer();
    final oct = repo().loadMonth(DateTime(2026, 10));
    final sep = repo().loadMonth(DateTime(2026, 9));
    // September answers only after October has given up waiting.
    await Future<void>.delayed(
      QueuedFinanceRepository.patience - const Duration(seconds: 1),
    );
    expect((await oct).fromPhone, isTrue);
    server.loadGates[9]!.complete();
    final september = await sep;
    if (!september.fromPhone) {
      expect(container.read(monthFromPhoneProvider), isTrue);
    }
  });

  test('a load asked before a send does not drop the sent entry from the '
      'kept month', () async {
    await repo().loadMonth(DateTime(2026, 10));
    server.loadGates[10] = Completer();
    final stale = repo().loadMonth(DateTime(2026, 10));
    await pumpEventQueue();
    await save('a');
    await pumpEventQueue();
    expect(waiting(), isEmpty);
    server.loadGates.remove(10)!.complete();
    await stale;
    server.offline = true;
    final kept = await repo().loadMonth(DateTime(2026, 10));
    expect(kept.transactions.map((t) => t.id), ['a']);
  });
}
