import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/analytics.dart';
import '../domain/budget_plan.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';

class SupabaseFinanceRepository implements FinanceRepository {
  SupabaseFinanceRepository(
    this._client, {
    this.timeout = const Duration(seconds: 15),
    DateTime Function()? today,
  }) : _today = today ?? DateTime.now;

  final SupabaseClient _client;

  /// Which month has started is the app's call, not the server's.
  final DateTime Function() _today;

  /// A request that never returns gives up after this, so screens don't
  /// sit on a spinner.
  final Duration timeout;

  static const _offline = 'No connection. Check your internet and try again.';
  static const _noResponse = "Supabase didn't respond. Try again.";

  static const _entryColumns =
      'id, category_id, amount_cents, occurred_on, note, location, '
      'created_at, wallet_key, category_guessed, repeating_id, '
      'split_bill_id, receipt_items(line_no, name, cents, my_cents)';

  /// The most rows the API hands back at once.
  static const _page = 1000;

  /// Postgres's code for a broken unique rule.
  static const _duplicate = '23505';

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    final first = DateTime(month.year, month.month);
    final next = DateTime(month.year, month.month + 1);

    final [categories, budgets, transactions, repeats] = await _guard(
      "Couldn't load this month. Try again.",
      () => Future.wait([
        _client.from('categories').select('id, group, name, icon, sort_order'),
        _client
            .from('category_budgets')
            .select('category_id, effective_month, amount_cents, removed')
            .lte('effective_month', _date(first)),
        _client
            .from('transactions')
            .select(_entryColumns)
            .gte('occurred_on', _date(first))
            .lt('occurred_on', _date(next))
            // supabase-dart orders descending unless told otherwise.
            .order('occurred_on', ascending: true)
            .order('created_at', ascending: true),
        _client
            .from('repeating_entries')
            .select(
              'id, category_id, amount_cents, note, location, day_of_month, '
              'starts_month',
            )
            .isFilter('stopped_at', null),
      ]),
    );

    final planned = [
      for (final (row, budget) in _inPlan(categories, budgets, first))
        Category(
          id: row['id'] as String,
          name: row['name'] as String,
          group: BudgetGroup.values.byName(row['group'] as String),
          budgetCents: (budget['amount_cents'] as num).toInt(),
          icon: CategoryIcon.fromName(row['icon'] as String? ?? ''),
        ),
    ];

    return FinanceMonth(
      month: first,
      categories: planned,
      transactions: [for (final row in transactions) _transaction(row)],
      repeating: [
        for (final row in repeats)
          RepeatingEntry(
            id: row['id'] as String,
            categoryId: row['category_id'] as String,
            amountCents: (row['amount_cents'] as num).toInt(),
            note: row['note'] as String? ?? '',
            location: row['location'] as String?,
            dayOfMonth: (row['day_of_month'] as num).toInt(),
            startsMonth: DateTime.parse(row['starts_month'] as String),
          ),
      ],
    );
  }

  static Transaction _transaction(Map<String, dynamic> row) => Transaction(
    id: row['id'] as String,
    categoryId: row['category_id'] as String,
    amountCents: (row['amount_cents'] as num).toInt(),
    date: DateTime.parse(row['occurred_on'] as String),
    note: row['note'] as String? ?? '',
    location: row['location'] as String?,
    walletKey: row['wallet_key'] as String?,
    categoryGuessed: row['category_guessed'] as bool? ?? false,
    repeatingId: row['repeating_id'] as String?,
    splitBillId: row['split_bill_id'] as String?,
    items: _items(row['receipt_items']),
    createdAt: switch (row['created_at']) {
      final String at => DateTime.parse(at),
      _ => null,
    },
  );

  static List<ReceiptLine> _items(Object? rows) {
    final sorted = [...(rows as List? ?? const []).cast<Map<String, dynamic>>()]
      ..sort((a, b) => (a['line_no'] as num).compareTo(b['line_no'] as num));
    return [
      for (final row in sorted)
        ReceiptLine(
          name: row['name'] as String,
          cents: (row['cents'] as num).toInt(),
          myCents: (row['my_cents'] as num?)?.toInt(),
        ),
    ];
  }

  @override
  Future<SpendingHistory> loadHistory(DateTime today) =>
      _guard("Couldn't load your spending. Try again.", () async {
        final start = _date(historyStart(today));
        final next = _date(DateTime(today.year, today.month + 1));

        Future<List<Transaction>> entries() async {
          final all = <Transaction>[];
          while (true) {
            final rows = await _client
                .from('transactions')
                .select(_entryColumns)
                .gte('occurred_on', start)
                .lt('occurred_on', next)
                .order('occurred_on', ascending: true)
                .order('created_at', ascending: true)
                // Ties would let a row slip between two pages.
                .order('id', ascending: true)
                .range(all.length, all.length + _page - 1);
            all.addAll(rows.map(_transaction));
            if (rows.length < _page) return all;
          }
        }

        final (list, categories, earlier) = await (
          entries(),
          _client.from('categories').select('id, group, name, icon'),
          _client
              .from('transactions')
              .select('id')
              .lt('occurred_on', start)
              .limit(1),
        ).wait;
        return SpendingHistory(
          today: today,
          entries: list,
          categories: [
            for (final row in categories)
              Category(
                id: row['id'] as String,
                name: row['name'] as String,
                group: BudgetGroup.values.byName(row['group'] as String),
                budgetCents: 0,
                icon: CategoryIcon.fromName(row['icon'] as String? ?? ''),
              ),
          ],
          hasEarlier: earlier.isNotEmpty,
        );
      });

  @override
  Future<DateTime?> firstDataMonth() async {
    final [budgets, transactions] = await _guard(
      "Couldn't load older months. Try again.",
      () => Future.wait([
        _client
            .from('category_budgets')
            .select('effective_month')
            .order('effective_month', ascending: true)
            .limit(1),
        _client
            .from('transactions')
            .select('occurred_on')
            .order('occurred_on', ascending: true)
            .limit(1),
      ]),
    );
    final dates = [
      for (final row in budgets)
        DateTime.parse(row['effective_month'] as String),
      for (final row in transactions)
        DateTime.parse(row['occurred_on'] as String),
    ]..sort();
    if (dates.isEmpty) return null;
    return DateTime(dates.first.year, dates.first.month);
  }

  @override
  Future<void> addTransaction({
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
    String? location,
    bool everyMonth = false,
    List<ReceiptLine> items = const [],
    String? splitBillId,
  }) {
    final place = location?.trim() ?? '';
    final entry = {
      'category_id': categoryId,
      'amount_cents': amountCents,
      'occurred_on': _date(date),
      'note': note.trim(),
      'location': place.isEmpty ? null : place,
    };
    return _guard("Couldn't save it. Try again.", () {
      if (items.isNotEmpty || splitBillId != null) {
        return _saveEntry(entry, {
          'p_items': _itemRows(items),
          'p_split_bill_id': splitBillId,
          'p_every_month': everyMonth,
        });
      }
      return everyMonth
          ? _client.rpc<void>('add_repeating_transaction', params: _args(entry))
          : _client.from('transactions').insert(entry);
    });
  }

  /// An entry with items or a bill link goes through one RPC, so none of it
  /// is saved without the rest.
  Future<void> _saveEntry(
    Map<String, Object?> entry,
    Map<String, Object?> more,
  ) => _client.rpc<void>('save_entry', params: {..._args(entry), ...more});

  static Map<String, Object?> _args(Map<String, Object?> columns) => {
    for (final MapEntry(:key, :value) in columns.entries) 'p_$key': value,
  };

  static List<Map<String, Object?>> _itemRows(List<ReceiptLine> items) => [
    for (final item in items)
      {'name': item.name, 'cents': item.cents, 'my_cents': item.myCents},
  ];

  @override
  Future<void> updateTransaction(Transaction transaction) =>
      _guard("Couldn't save the change. Try again.", () async {
        try {
          await _client
              .from('transactions')
              .update(_row(transaction))
              .eq('id', transaction.id);
        } on PostgrestException catch (e) {
          // The only unique rule an edit can break: one log a month.
          if (e.code != _duplicate) rethrow;
          throw const FinanceFailure(
            'This repeating entry is already logged in that month.',
          );
        }
      });

  @override
  Future<void> deleteTransaction(String id) => _guard(
    "Couldn't delete it. Try again.",
    () => _client.from('transactions').delete().eq('id', id),
  );

  @override
  Future<void> restoreTransaction(Transaction transaction) =>
      _guard("Couldn't put it back. Try again.", () {
        final row = {
          'id': transaction.id,
          ..._row(transaction),
          // Undo keeps the wallet mark and the guess.
          'category_guessed': transaction.categoryGuessed,
          'wallet_key': ?(transaction.walletKey ?? _keyFor(transaction)),
          // And the month stays logged for its repeat.
          'repeating_id': ?transaction.repeatingId,
          if (transaction.createdAt case final at?)
            'created_at': at.toUtc().toIso8601String(),
        };
        if (transaction.items.isEmpty && transaction.splitBillId == null) {
          return _client.from('transactions').insert(row);
        }
        return _saveEntry(row, {
          'p_items': _itemRows(transaction.items),
          'p_split_bill_id': transaction.splitBillId,
        });
      });

  @override
  Future<String> startRepeating(String transactionId) => _guard(
    "Couldn't turn on Every month. Try again.",
    () => _client.rpc<String>(
      'start_repeating',
      params: {'p_transaction_id': transactionId},
    ),
  );

  @override
  Future<void> stopRepeating(String repeatingId) => _guard(
    "Couldn't turn off Every month. Try again.",
    () => _client
        .from('repeating_entries')
        .update({'stopped_at': _today().toUtc().toIso8601String()})
        .eq('id', repeatingId),
  );

  @override
  Future<void> resumeRepeating(String repeatingId) => _guard(
    "Couldn't turn on Every month. Try again.",
    () => _client
        .from('repeating_entries')
        .update({'stopped_at': null})
        .eq('id', repeatingId),
  );

  @override
  Future<Transaction?> logRepeat(
    RepeatingEntry repeat,
    DateTime date, {
    required String title,
  }) => _guard("Couldn't log $title. Try again.", () async {
    try {
      final row = await _client
          .from('transactions')
          .insert({
            'category_id': repeat.categoryId,
            'amount_cents': repeat.amountCents,
            'occurred_on': _date(date),
            'note': repeat.note,
            'location': repeat.location,
            'repeating_id': repeat.id,
          })
          .select(_entryColumns)
          .single();
      return _transaction(row);
    } on PostgrestException catch (e) {
      // Already logged this month, from another tap or phone.
      if (e.code == _duplicate) return null;
      rethrow;
    }
  });

  @override
  Future<Transaction?> newestRepeatLog(String repeatingId) =>
      _guard("Couldn't open it. Try again.", () async {
        final rows = await _client
            .from('transactions')
            .select(_entryColumns)
            .eq('repeating_id', repeatingId)
            .order('occurred_on', ascending: false)
            .limit(1);
        return rows.isEmpty ? null : _transaction(rows.first);
      });

  static String? _keyFor(Transaction t) =>
      t.wallet == null ? null : '${t.wallet!.name}:${t.id}';

  /// What the owner can change about an entry, as the table stores it.
  static Map<String, Object?> _row(Transaction t) {
    final place = t.location?.trim() ?? '';
    return {
      'category_id': t.categoryId,
      'amount_cents': t.amountCents,
      'occurred_on': _date(t.date),
      'note': t.note.trim(),
      'location': place.isEmpty ? null : place,
      // Saving or re-filing the entry settles the category.
      'category_guessed': false,
    };
  }

  @override
  Future<BudgetPlan> loadPlan(DateTime month) async {
    final first = DateTime(month.year, month.month);
    final [categories, budgets] = await _guard(
      "Couldn't load the budget. Try again.",
      () => Future.wait([
        _client.from('categories').select('id, group, name, icon, sort_order'),
        _client
            .from('category_budgets')
            .select(
              'category_id, effective_month, amount_cents, due_day, removed',
            )
            .lte('effective_month', _date(first)),
      ]),
    );

    return BudgetPlan(
      month: first,
      categories: [
        for (final (row, budget) in _inPlan(categories, budgets, first))
          PlanCategory(
            id: row['id'] as String,
            group: BudgetGroup.values.byName(row['group'] as String),
            name: row['name'] as String,
            icon: CategoryIcon.fromName(row['icon'] as String? ?? ''),
            amountCents: (budget['amount_cents'] as num).toInt(),
            dueDay: (budget['due_day'] as num?)?.toInt(),
          ),
      ],
    );
  }

  @override
  Future<void> savePlan(DateTime month, List<PlanEdit> edits) async {
    if (edits.isEmpty) return;
    await _guard(
      "Couldn't save the budget. Try again.",
      () => _client.rpc<void>(
        'save_plan',
        params: {
          'p_month': _date(DateTime(month.year, month.month)),
          'p_today': _date(_today()),
          'p_items': [
            for (final e in edits)
              {
                'id': e.category.id,
                'group': e.category.group.name,
                'name': e.category.name.trim(),
                'icon': e.category.icon.name,
                'sort_order': e.sortOrder,
                'details': e.detailsChanged,
                'budget': e.budgetChanged,
                'amount_cents': e.category.amountCents,
                'due_day': e.category.dueDay,
                'removed': e.category.removed,
              },
          ],
        },
      ),
    );
  }

  /// The categories in the plan for the month starting [first], each with
  /// its budget row, in group then sheet order.
  ///
  /// A month's budget is the row with the latest effective_month on or
  /// before it. A category whose first row is later than the month, or
  /// whose latest row says removed, isn't part of that month's plan.
  static List<(Map<String, dynamic>, Map<String, dynamic>)> _inPlan(
    List<Map<String, dynamic>> categories,
    List<Map<String, dynamic>> budgets,
    DateTime first,
  ) {
    final latest = <String, (DateTime, Map<String, dynamic>)>{};
    for (final row in budgets) {
      final from = DateTime.parse(row['effective_month'] as String);
      if (from.isAfter(first)) continue;
      final id = row['category_id'] as String;
      final current = latest[id];
      if (current == null || from.isAfter(current.$1)) latest[id] = (from, row);
    }

    int sortOf(Map<String, dynamic> row) =>
        (row['sort_order'] as num?)?.toInt() ?? 0;
    int groupOf(Map<String, dynamic> row) =>
        BudgetGroup.values.byName(row['group'] as String).index;

    return [
      for (final row in categories)
        if (latest[row['id']] case (_, final budget)
            when budget['removed'] != true)
          (row, budget),
    ]..sort((a, b) {
      final byGroup = groupOf(a.$1) - groupOf(b.$1);
      return byGroup != 0 ? byGroup : sortOf(a.$1) - sortOf(b.$1);
    });
  }

  /// Runs [call] and turns every way it can fail into a [FinanceFailure].
  /// Server wording is never shown; [failed] says what didn't happen.
  Future<T> _guard<T>(String failed, Future<T> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on TimeoutException {
      throw const FinanceFailure(_noResponse);
    } on SocketException {
      throw const FinanceFailure(_offline);
    } on AuthException {
      throw const FinanceFailure('Your session ended. Sign in again.');
    } on PostgrestException {
      throw FinanceFailure(failed);
    } on FormatException {
      throw FinanceFailure(failed);
    } on TypeError {
      throw FinanceFailure(failed);
    }
  }

  /// A calendar date as Postgres reads it, with no time or zone attached.
  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
