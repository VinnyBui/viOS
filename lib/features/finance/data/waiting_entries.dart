import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../fitness/data/fitness_providers.dart' show fitnessUserIdProvider;
import '../../fitness/domain/fitness_repository.dart' show FitnessStore;
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/waiting_entry.dart';
import 'finance_providers.dart';
import 'queued_finance_repository.dart';

/// The phone's storage for waiting entries and kept months. `main` provides
/// it; null (tests, the wallet's background run) means neither is kept.
final financePhoneStoreProvider = Provider<FitnessStore?>((ref) => null);

/// The signed-in user's entries the server hasn't confirmed, deleted ones
/// included. One just sent stays until its month has reloaded.
final waitingEntriesProvider =
    NotifierProvider<WaitingEntries, List<WaitingEntry>>(WaitingEntries.new);

/// For the tour, which never shows real entries.
class NoWaitingEntries extends WaitingEntries {
  @override
  List<WaitingEntry> build() => const [];
}

class WaitingEntries extends Notifier<List<WaitingEntry>> {
  static const lateAfter = Duration(seconds: 3);

  static const refusedMessage =
      "Not sent. Change its category or amount to try again.";

  /// Refused since the app started, and not edited since.
  final _skip = <String>{};

  /// Deleted here this session, for Undo. Keyed by user and id.
  final _deleted = <(String, String), WaitingEntry>{};

  /// Sent, and shown until the month reloads so it never blinks away.
  final _landing = <String, WaitingEntry>{};

  /// Every entry the server confirmed since the app started, in order.
  final _sent = <WaitingEntry>[];

  int get sentCount => _sent.length;

  /// What was confirmed after [sentCount] read [count]: a month asked for
  /// before then may lack it.
  List<WaitingEntry> sentSince(int count) => _sent.skip(count).toList();

  final _timers = <String, Timer>{};

  Future<void>? _run;
  var _again = false;

  FitnessStore get _store => ref.read(financePhoneStoreProvider)!;

  String? get _user => ref.read(financePhoneStoreProvider) == null
      ? null
      : ref.read(fitnessUserIdProvider);

  @override
  List<WaitingEntry> build() {
    ref.onDispose(() {
      for (final timer in _timers.values) {
        timer.cancel();
      }
      _timers.clear();
    });
    _landing.clear();
    if (ref.watch(financePhoneStoreProvider) == null) return const [];
    final user = ref.watch(fitnessUserIdProvider);
    if (user == null) return const [];
    final unreadable = <String>[];
    final found = [
      for (final e in _read(user, unreadable: unreadable))
        e.copyWith(late: true),
    ];
    if (unreadable.isNotEmpty) _setAside(user, unreadable);
    if (found.isNotEmpty || unreadable.isNotEmpty) {
      _store.write(_key(user), _encode(found));
    }
    return found;
  }

  static String _key(String user) => 'finance.$user.waiting';

  static String? _encode(List<WaitingEntry> entries) => entries.isEmpty
      ? null
      : jsonEncode([for (final e in entries) e.toJson()]);

  /// Oldest first. What can't be read goes into [unreadable].
  List<WaitingEntry> _read(String user, {List<String>? unreadable}) {
    final raw = _store.read(_key(user));
    if (raw == null) return [];
    final List<Object?> items;
    try {
      items = jsonDecode(raw) as List;
    } on Object {
      unreadable?.add(raw);
      return [];
    }
    final entries = <WaitingEntry>[];
    for (final item in items) {
      try {
        entries.add(WaitingEntry.fromJson((item as Map).cast()));
      } on Object {
        unreadable?.add(jsonEncode(item));
      }
    }
    return entries;
  }

  /// Kept under its own key, so later saves don't write over it.
  void _setAside(String user, List<String> unreadable) {
    final key = '${_key(user)}.unreadable';
    final before = _store.read(key);
    _store.write(key, [?before, ...unreadable].join('\n'));
  }

  WaitingEntry? _find(String user, String id) =>
      _read(user).where((e) => e.id == id).firstOrNull;

  /// Every change to the stored list is read, changed and written with no
  /// await in between, so two never overwrite each other.
  Future<void> _write(
    String user,
    void Function(List<WaitingEntry> entries) change,
  ) {
    final entries = _read(user);
    change(entries);
    final written = _store.write(_key(user), _encode(entries));
    _publish(user);
    return written;
  }

  Future<void> _amend(
    String user,
    String id,
    WaitingEntry Function(WaitingEntry) change,
  ) => _write(user, (entries) {
    final i = entries.indexWhere((e) => e.id == id);
    if (i >= 0) entries[i] = change(entries[i]);
  });

  void _publish(String user) {
    if (user != _user) return;
    final stored = _read(user);
    final ids = {for (final e in stored) e.id};
    state = [
      ...stored,
      for (final e in _landing.values)
        if (!ids.contains(e.id)) e,
    ];
  }

  /// Whether a send has anything to try.
  bool get hasUnsent {
    final user = _user;
    return user != null && _read(user).any((e) => !_skip.contains(e.id));
  }

  static Transaction _normalized(Transaction t, DateTime? createdAt) {
    final place = t.location?.trim() ?? '';
    return Transaction(
      id: t.id,
      categoryId: t.categoryId,
      amountCents: t.amountCents,
      date: DateTime(t.date.year, t.date.month, t.date.day),
      note: t.note.trim(),
      location: place.isEmpty ? null : place,
      createdAt: createdAt,
      items: t.items,
      splitBillId: t.splitBillId,
    );
  }

  void _startLateTimer(String user, String id) {
    _timers.remove(id)?.cancel();
    _timers[id] = Timer(lateAfter, () {
      _timers.remove(id);
      if (_find(user, id) != null) {
        _amend(user, id, (e) => e.copyWith(late: true));
      }
    });
  }

  /// Keeps a new entry and starts sending it. False with nobody signed in.
  Future<bool> add(Transaction entry, {required bool everyMonth}) async {
    final user = _user;
    if (user == null) return false;
    final old = _find(user, entry.id);
    final written = _write(user, (entries) {
      entries
        ..removeWhere((e) => e.id == entry.id)
        ..add(
          WaitingEntry(
            transaction: _normalized(entry, entry.createdAt),
            everyMonth: everyMonth,
            tried: old?.tried ?? false,
          ),
        );
    });
    _startLateTimer(user, entry.id);
    await written;
    unawaited(send());
    return true;
  }

  /// Changes the phone copy. False when the entry isn't waiting.
  Future<bool> edit(Transaction entry, {Transaction? from}) async {
    final user = _user;
    if (user == null) return false;
    final old = _find(user, entry.id);
    if (old == null) {
      _drop(user, entry.id);
      return false;
    }
    if (old.deleted) return true;
    _skip.remove(entry.id);
    await _amend(
      user,
      entry.id,
      (e) => e.copyWith(
        transaction: _normalized(
          from == null ? entry : withChanges(e.transaction, from, entry),
          e.transaction.createdAt,
        ),
        refused: () => null,
      ),
    );
    unawaited(send());
    return true;
  }

  /// False when the entry isn't waiting.
  Future<bool> delete(String id) async {
    final user = _user;
    if (user == null) return false;
    final old = _find(user, id);
    if (old == null) {
      _deleted.remove((user, id));
      _drop(user, id);
      return false;
    }
    if (old.deleted) return true;
    _deleted[(user, id)] = old;
    _skip.remove(id);
    _timers.remove(id)?.cancel();
    await _write(user, (entries) {
      final i = entries.indexWhere((e) => e.id == id);
      // Never tried, so the server can't have it.
      if (entries[i].tried) {
        entries[i] = entries[i].copyWith(deleted: true, refused: () => null);
      } else {
        entries.removeAt(i);
      }
    });
    unawaited(send());
    return true;
  }

  /// Undo of [delete]. False when it wasn't deleted from here.
  Future<bool> restore(String id) async {
    final user = _user;
    if (user == null) return false;
    final old = _deleted.remove((user, id));
    if (old == null) return false;
    _skip.remove(id);
    _landing.remove(id);
    final written = _write(user, (entries) {
      entries.removeWhere((e) => e.id == id);
      final at = old.transaction.createdAt!;
      final after = entries.indexWhere(
        (e) => e.transaction.createdAt!.isAfter(at),
      );
      entries.insert(after < 0 ? entries.length : after, old);
    });
    if (!old.late) _startLateTimer(user, id);
    await written;
    unawaited(send());
    return true;
  }

  /// A change to a sent entry goes to the server, so the phone copy still on
  /// show would be out of date.
  void _drop(String user, String id) {
    if (_landing.remove(id) != null) _publish(user);
  }

  /// Sends what's waiting, oldest first, one run at a time. A call during a
  /// run makes it go round once more.
  Future<void> send() {
    if (_run case final run?) {
      _again = true;
      return run;
    }
    return _run = _sendAll().whenComplete(() => _run = null);
  }

  Future<void> _sendAll() async {
    do {
      _again = false;
      await _sendOnce();
    } while (_again && ref.mounted);
  }

  /// Stops without touching anything once someone else is signed in.
  bool _current(String user) => ref.mounted && _user == user;

  /// Whether nothing the server is told about has changed.
  static bool _same(WaitingEntry a, WaitingEntry b) =>
      a.deleted == b.deleted &&
      jsonEncode(transactionToJson(a.transaction)) ==
          jsonEncode(transactionToJson(b.transaction));

  Future<void> _sendOnce() async {
    final user = _user;
    if (user == null) return;
    // Failed this time round for a reason of their own. They wait for the
    // next run without holding up the ones after them.
    final failed = <String>{};
    while (_current(user)) {
      final next = _read(user)
          .where((e) => !_skip.contains(e.id) && !failed.contains(e.id))
          .firstOrNull;
      if (next == null) return;
      final sending = next.copyWith(tried: true);
      // On the phone before the request, so a delete from here on knows the
      // server may have it.
      await _amend(user, next.id, (e) => e.copyWith(tried: true));
      if (!_current(user)) return;
      try {
        await _push(sending);
      } on Object catch (e) {
        if (!_current(user)) return;
        final refused = e is FinanceFailure && e.permanent;
        final now = _find(user, sending.id);
        // Edited meanwhile: the answer was about the old values.
        final stands = now != null && _same(now, sending);
        _timers.remove(sending.id)?.cancel();
        if (refused && stands) _skip.add(sending.id);
        await _amend(
          user,
          sending.id,
          (e) => e.copyWith(
            late: true,
            refused: refused && stands ? () => refusedMessage : null,
          ),
        );
        if (e is! FinanceFailure || e.offline) return;
        if (!refused) failed.add(sending.id);
        continue;
      }
      if (!_current(user)) return;
      _sent.add(sending);
      final recorded = KeptMonths(
        _store,
        user,
        ref.read(todayProvider),
      ).record(sending);
      final now = _find(user, sending.id);
      // Changed while it was on its way: send it again.
      if (now != null && _same(now, sending)) {
        _timers.remove(sending.id)?.cancel();
        final landed = sending.copyWith(late: false, refused: () => null);
        _landing[sending.id] = landed;
        final removed = _write(
          user,
          (entries) => entries.removeWhere((e) => e.id == sending.id),
        );
        unawaited(_reload(user, landed));
        await removed;
      }
      await recorded;
    }
  }

  Future<void> _push(WaitingEntry entry) async {
    final server = ref.read(serverFinanceRepositoryProvider);
    final t = entry.transaction;
    if (entry.deleted) {
      // A try that landed also started the repeat; it goes with the entry.
      if (entry.everyMonth) {
        // By id: the entry may have been moved to another day since that try.
        final repeat = await server.repeatOf(t.id);
        if (repeat != null) await server.stopRepeating(repeat);
      }
      await server.deleteTransaction(t.id);
      return;
    }
    await server.addTransaction(
      id: t.id,
      categoryId: t.categoryId,
      amountCents: t.amountCents,
      date: t.date,
      note: t.note,
      location: t.location,
      everyMonth: entry.everyMonth,
      items: t.items,
      splitBillId: t.splitBillId,
      savedAt: t.createdAt,
    );
  }

  /// Refreshes what's on screen, then lets the phone copy go from it.
  Future<void> _reload(String user, WaitingEntry landed) async {
    ref
      ..invalidate(financeMonthProvider)
      ..invalidate(spendingHistoryProvider)
      ..invalidate(firstDataMonthProvider);
    final date = landed.transaction.date;
    final month = financeMonthProvider(DateTime(date.year, date.month));
    try {
      if (ref.exists(month)) await ref.read(month.future);
    } on Object {
      // The screen says what failed.
    }
    if (!ref.mounted || !identical(_landing[landed.id], landed)) return;
    _landing.remove(landed.id);
    _publish(user);
  }
}
