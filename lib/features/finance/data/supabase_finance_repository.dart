import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';

class SupabaseFinanceRepository implements FinanceRepository {
  SupabaseFinanceRepository(
    this._client, {
    this.timeout = const Duration(seconds: 15),
  });

  final SupabaseClient _client;

  /// A request that never returns gives up after this, so screens don't
  /// sit on a spinner.
  final Duration timeout;

  static const _offline = 'No connection. Check your internet and try again.';
  static const _noResponse = "Supabase didn't respond. Try again.";

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async {
    final first = DateTime(month.year, month.month);
    final next = DateTime(month.year, month.month + 1);

    final [categories, budgets, transactions] = await _guard(
      "Couldn't load this month. Try again.",
      () => Future.wait([
        _client
            .from('categories')
            .select('id, group, name, icon, sort_order')
            .isFilter('archived_at', null),
        _client
            .from('category_budgets')
            .select('category_id, effective_month, amount_cents')
            .lte('effective_month', _date(first)),
        _client
            .from('transactions')
            .select('id, category_id, amount_cents, occurred_on, note')
            .gte('occurred_on', _date(first))
            .lt('occurred_on', _date(next))
            .order('occurred_on')
            .order('created_at'),
      ]),
    );

    // Latest budget on or before the month wins. A category whose first
    // budget is later than this month isn't part of this month's plan.
    final budgetFor = <String, (DateTime, int)>{};
    for (final row in budgets) {
      final from = DateTime.parse(row['effective_month'] as String);
      if (from.isAfter(first)) continue;
      final id = row['category_id'] as String;
      final current = budgetFor[id];
      if (current == null || from.isAfter(current.$1)) {
        budgetFor[id] = (from, (row['amount_cents'] as num).toInt());
      }
    }

    final planned =
        [
          for (final row in categories)
            if (budgetFor[row['id']] case (_, final cents))
              (
                sort: (row['sort_order'] as num?)?.toInt() ?? 0,
                category: Category(
                  id: row['id'] as String,
                  name: row['name'] as String,
                  group: BudgetGroup.values.byName(row['group'] as String),
                  budgetCents: cents,
                  icon: CategoryIcon.fromName(row['icon'] as String? ?? ''),
                ),
              ),
        ]..sort((a, b) {
          final byGroup = a.category.group.index - b.category.group.index;
          return byGroup != 0 ? byGroup : a.sort - b.sort;
        });

    return FinanceMonth(
      month: first,
      categories: [for (final p in planned) p.category],
      transactions: [
        for (final row in transactions)
          Transaction(
            id: row['id'] as String,
            categoryId: row['category_id'] as String,
            amountCents: (row['amount_cents'] as num).toInt(),
            date: DateTime.parse(row['occurred_on'] as String),
            note: row['note'] as String? ?? '',
          ),
      ],
    );
  }

  @override
  Future<void> addTransaction({
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
  }) => _guard(
    "Couldn't save it. Try again.",
    () => _client.from('transactions').insert({
      'category_id': categoryId,
      'amount_cents': amountCents,
      'occurred_on': _date(date),
      'note': note.trim(),
    }),
  );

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
