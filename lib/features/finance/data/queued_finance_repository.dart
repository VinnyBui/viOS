import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../fitness/data/fitness_providers.dart' show fitnessUserIdProvider;
import '../../fitness/domain/fitness_repository.dart' show FitnessStore;
import '../domain/analytics.dart';
import '../domain/budget_plan.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/waiting_entry.dart';
import 'finance_providers.dart' show financeMonthProvider, todayProvider;
import 'waiting_entries.dart';

/// Whether any month's last load couldn't reach the server, so the retry
/// timer keeps trying.
final monthFromPhoneProvider = NotifierProvider<MonthFromPhone, bool>(
  MonthFromPhone.new,
);

class MonthFromPhone extends Notifier<bool> {
  final _months = <DateTime>{};

  @override
  bool build() {
    ref.watch(fitnessUserIdProvider);
    _months.clear();
    return false;
  }

  void report(DateTime month, {required bool fromPhone}) {
    final key = DateTime(month.year, month.month);
    fromPhone ? _months.add(key) : _months.remove(key);
    state = _months.isNotEmpty;
  }

  /// Before a reload, so a month no longer on screen isn't retried forever.
  void clear() {
    _months.clear();
    state = false;
  }
}

/// The months kept on the phone: this month and the latest other one.
class KeptMonths {
  KeptMonths(this._store, String user, this._today)
    : _key = 'finance.$user.months';

  final FitnessStore _store;
  final String _key;
  final DateTime _today;

  static String _monthKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}';

  Map<String, FinanceMonth> _read() {
    final raw = _store.read(_key);
    if (raw == null) return {};
    try {
      return {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map).entries)
          key as String: monthFromJson((value as Map).cast(), fromPhone: true),
      };
    } on Object {
      return {};
    }
  }

  Future<void> _write(Map<String, FinanceMonth> months) {
    final current = _monthKey(_today);
    final others = months.keys.where((k) => k != current).toList()..sort();
    return _store.write(
      _key,
      jsonEncode({
        for (final MapEntry(:key, :value) in months.entries)
          if (key == current || key == others.lastOrNull)
            key: monthToJson(value),
      }),
    );
  }

  Future<void> keep(FinanceMonth month) =>
      _write(_read()..[_monthKey(month.month)] = month);

  /// What to show for [month] with no connection, or null. This month borrows
  /// the budget of the latest one before it when it was never kept. A past
  /// one doesn't: it would look like nothing was logged.
  FinanceMonth? offline(DateTime month) {
    final months = _read();
    final key = _monthKey(month);
    if (key.compareTo(_monthKey(_today)) < 0) return months[key];
    return _offline(months, month);
  }

  static FinanceMonth? _offline(
    Map<String, FinanceMonth> months,
    DateTime month,
  ) {
    final key = _monthKey(month);
    if (months[key] case final kept?) return kept;
    final earlier = months.keys.where((k) => k.compareTo(key) < 0).toList()
      ..sort();
    final from = months[earlier.lastOrNull];
    if (from == null) return null;
    return FinanceMonth(
      month: month,
      categories: from.categories,
      transactions: const [],
      repeating: from.repeating,
      unplannedIncome: from.incomeCandidates,
      fromPhone: true,
    );
  }

  Future<void> forget(String id) => _write({
    for (final MapEntry(:key, :value) in _read().entries)
      key: value.without({id}),
  });

  /// Puts what the server just confirmed into the kept months, so it's still
  /// there if the next load can't reach the server.
  Future<void> record(WaitingEntry sent) {
    final months = _read();
    final date = sent.transaction.date;
    final key = _monthKey(date);
    // A month newer than any kept one starts from the latest budget.
    if (!sent.deleted &&
        !months.containsKey(key) &&
        months.keys.every((k) => k.compareTo(key) < 0)) {
      if (_offline(months, date) case final fresh?) months[key] = fresh;
    }
    return _write({
      for (final MapEntry(:key, :value) in months.entries)
        key: value.withWaiting([sent]),
    });
  }
}

/// New entries, and changes to ones still waiting, go to the phone first;
/// everything else passes straight to the server. With no phone store or no
/// signed-in user it behaves exactly like the server one.
class QueuedFinanceRepository implements FinanceRepository {
  QueuedFinanceRepository(this._server, this._ref);

  /// How long a month's first load may take before the kept one stands in,
  /// so a weak signal doesn't hold up logging.
  static const patience = Duration(seconds: 4);

  final FinanceRepository _server;
  final Ref _ref;

  /// Loaded from the server since the app started. Reloading one of these
  /// waits for the answer: the kept copy could be older than what's shown.
  final _loaded = <(String, DateTime)>{};

  String? get _user => _ref.read(financePhoneStoreProvider) == null
      ? null
      : _ref.read(fitnessUserIdProvider);

  KeptMonths? get _kept => switch (_user) {
    final user? => KeptMonths(
      _ref.read(financePhoneStoreProvider)!,
      user,
      _ref.read(todayProvider),
    ),
    null => null,
  };

  /// A change the server took also goes into the kept months, in case the
  /// reload after it can't connect. Failing to isn't a failed change.
  Future<void> _keepChange(
    Future<void> Function(KeptMonths months) change,
  ) async {
    try {
      if (_kept case final months?) await change(months);
    } on Exception {
      return;
    }
  }

  WaitingEntries get _queue => _ref.read(waitingEntriesProvider.notifier);

  /// Runs [change] on the phone copy. False leaves it to the server.
  Future<bool> _onPhone(
    Future<bool> Function(WaitingEntries queue) change,
  ) async {
    if (_user == null) return false;
    try {
      return await change(_queue);
    } on Exception {
      throw const FinanceFailure("Couldn't keep it on this phone. Try again.");
    }
  }

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    final user = _user;
    if (user == null) return _server.loadMonth(month);
    final kept = _kept!;
    final last = kept.offline(month);
    final seen = (user, DateTime(month.year, month.month));

    Future<FinanceMonth> load() async {
      final queue = _queue;
      final sent = queue.sentCount;
      final loaded = (await _server.loadMonth(month))
          .withWaiting(queue.sentSince(sent));
      if (_ref.mounted && _user == user) {
        _loaded.add(seen);
        await kept.keep(loaded);
      }
      return loaded;
    }

    FinanceMonth standIn() {
      _ref.read(monthFromPhoneProvider.notifier).report(month, fromPhone: true);
      return last!;
    }

    final loading = load();
    try {
      final loaded = last == null || _loaded.contains(seen)
          ? await loading
          : await loading.timeout(patience);
      if (_user == user) {
        _ref
            .read(monthFromPhoneProvider.notifier)
            .report(month, fromPhone: false);
      }
      return loaded;
    } on TimeoutException {
      // Still under way. Once it lands this month counts as loaded, so the
      // reload waits for the server instead of standing in again.
      unawaited(
        loading.then((_) {
          if (_ref.mounted && _user == user) {
            // Through the container: the month watches this repository, so
            // Riverpod calls it a circle from [_ref].
            _ref.container.invalidate(financeMonthProvider(seen.$2));
          }
        }, onError: (_) {}),
      );
      if (_user != user) return loading;
      return standIn();
    } on FinanceFailure catch (e) {
      if (!e.offline || last == null || _user != user) rethrow;
      return standIn();
    }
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
    final kept = await _onPhone(
      (queue) => queue.add(
        Transaction(
          id: id,
          categoryId: categoryId,
          amountCents: amountCents,
          date: date,
          note: note,
          location: location,
          items: items,
          splitBillId: splitBillId,
          createdAt: savedAt ?? DateTime.now(),
        ),
        everyMonth: everyMonth,
      ),
    );
    if (kept) return;
    await _server.addTransaction(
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

  @override
  Future<void> updateTransaction(
    Transaction transaction, {
    Transaction? from,
  }) async {
    if (await _onPhone((queue) => queue.edit(transaction, from: from))) return;
    await _server.updateTransaction(transaction, from: from);
    await _keepChange(
      (months) => months.record(WaitingEntry(transaction: transaction)),
    );
  }

  @override
  Future<void> deleteTransaction(String id) async {
    if (await _onPhone((queue) => queue.delete(id))) return;
    await _server.deleteTransaction(id);
    await _keepChange((months) => months.forget(id));
  }

  @override
  Future<void> restoreTransaction(Transaction transaction) async {
    if (await _onPhone((queue) => queue.restore(transaction.id))) return;
    await _server.restoreTransaction(transaction);
    await _keepChange(
      (months) => months.record(WaitingEntry(transaction: transaction)),
    );
  }

  @override
  Future<DateTime?> firstDataMonth() => _server.firstDataMonth();

  @override
  Future<SpendingHistory> loadHistory(DateTime today, {DateTime? from}) =>
      _server.loadHistory(today, from: from);

  @override
  Future<String> startRepeating(String transactionId) =>
      _server.startRepeating(transactionId);

  @override
  Future<void> stopRepeating(String repeatingId) =>
      _server.stopRepeating(repeatingId);

  @override
  Future<void> resumeRepeating(String repeatingId) =>
      _server.resumeRepeating(repeatingId);

  @override
  Future<Transaction?> logRepeat(
    RepeatingEntry repeat,
    DateTime date, {
    required String title,
  }) => _server.logRepeat(repeat, date, title: title);

  @override
  Future<Transaction?> newestRepeatLog(String repeatingId) =>
      _server.newestRepeatLog(repeatingId);

  @override
  Future<String?> repeatOf(String transactionId) =>
      _server.repeatOf(transactionId);

  @override
  Future<BudgetPlan> loadPlan(DateTime month) => _server.loadPlan(month);

  @override
  Future<void> savePlan(DateTime month, List<PlanEdit> edits) =>
      _server.savePlan(month, edits);
}
