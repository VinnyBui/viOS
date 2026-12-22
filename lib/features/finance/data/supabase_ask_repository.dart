import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/ask.dart';
import '../domain/ask_repository.dart';
import '../domain/finance_month.dart';
import 'transaction_row.dart';

/// Asks through the `ask` edge function, which answers with the ids of the
/// entries behind the answer; they're read here, as the user.
class SupabaseAskRepository implements AskRepository {
  SupabaseAskRepository(
    this._client, {
    this.timeout = const Duration(seconds: 60),
  });

  final SupabaseClient _client;

  /// Longer than the function's own limit on a question.
  final Duration timeout;

  static const _function = 'ask';

  /// Ids per request, to keep the query string short enough.
  static const _page = 100;

  /// Refresh calls per opening, so it can't loop for ever.
  static const _maxBatches = 200;

  bool _refreshing = false;

  @override
  Future<AskAccess> loadAccess() => _guard(() async {
    final row = await _client
        .from('ask_access')
        .select('enabled')
        .maybeSingle();
    return AskAccess(enabled: row?['enabled'] == true);
  });

  @override
  Future<AskAnswer> ask(
    String question, {
    required DateTime today,
    List<AskExchange> history = const [],
  }) => _guard(() async {
    final recent = history.length > askHistory
        ? history.sublist(history.length - askHistory)
        : history;
    final response = await _client.functions.invoke(
      _function,
      body: {
        'action': 'ask',
        'question': question.trim(),
        'today': _date(today),
        'history': [
          for (final e in recent) {'question': e.question, 'answer': e.answer},
        ],
      },
    );
    final data = response.data;
    if (data is! Map) throw const AskFailure(AskError.failed);
    final results = await _results(
      (data['entries'] as List? ?? const []).cast<Map<String, dynamic>>(),
    );
    final text = data['answer'] as String?;
    // Entries deleted since can leave nothing behind an unchecked answer.
    if (text == null && results.isEmpty) {
      throw const AskFailure(AskError.failed);
    }
    return AskAnswer(
      text: text ?? AskAnswer.unchecked,
      results: results,
      match: results.isEmpty
          ? AskMatch.none
          : AskMatch.values.asNameMap()[data['match']] ?? AskMatch.exact,
    );
  });

  @override
  Future<void> refreshSearch() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      for (var i = 0; i < _maxBatches; i++) {
        final response = await _client.functions
            .invoke(_function, body: {'action': 'refresh'})
            .timeout(timeout);
        final data = response.data;
        if (data is! Map || data['remaining'] != true) return;
        // Nothing stored means the next call would find the same rows.
        if ((data['embedded'] as num? ?? 0) == 0) return;
      }
    } catch (_) {
      // Keyword search still works; the next opening tries again.
    } finally {
      _refreshing = false;
    }
  }

  /// [refs] in the order given. An entry deleted in the meantime is left out.
  Future<List<AskResult>> _results(List<Map<String, dynamic>> refs) async {
    final ids = [
      for (final r in refs)
        if (r['type'] == 'entry') r['id'] as String,
    ];
    final matched = {
      for (final r in refs) r['id'] as String: r['matched_item'] as String?,
    };
    final entries = <String, AskEntry>{};
    if (ids.isNotEmpty) {
      final categories = {
        for (final row
            in await _client.from('categories').select('id, group, name, icon'))
          row['id'] as String: Category(
            id: row['id'] as String,
            name: row['name'] as String,
            group: BudgetGroup.values.byName(row['group'] as String),
            budgetCents: 0,
            icon: CategoryIcon.fromName(row['icon'] as String? ?? ''),
          ),
      };
      for (var from = 0; from < ids.length; from += _page) {
        final rows = await _client
            .from('transactions')
            .select(entryColumns)
            .inFilter('id', ids.skip(from).take(_page).toList());
        for (final row in rows) {
          final t = transactionFromRow(row);
          if (categories[t.categoryId] case final category?) {
            entries[t.id] = AskEntry(
              transaction: t,
              category: category,
              matchedItem: matched[t.id],
            );
          }
        }
      }
    }
    return [
      for (final r in refs)
        if (r['type'] == 'split')
          AskSplit(
            billId: r['id'] as String,
            groupId: r['group_id'] as String,
            place: r['place'] as String? ?? '',
            date: DateTime.parse(r['date'] as String),
            myShareCents: (r['my_share_cents'] as num).toInt(),
            billTotalCents: (r['bill_total_cents'] as num).toInt(),
            matchedItem: r['matched_item'] as String?,
          )
        else
          ?entries[r['id']],
    ];
  }

  /// The function answers errors with `{"error": "<code>"}`; anything else is
  /// never shown as is.
  static AskError _error(int status, Object? details) {
    final code = details is Map ? details['error'] : null;
    return switch ((status, code)) {
      (_, 'access_off') => AskError.accessOff,
      (_, 'daily_limit') => AskError.dailyLimit,
      (_, 'monthly_limit') => AskError.monthlyLimit,
      (401, _) => AskError.signedOut,
      _ => AskError.failed,
    };
  }

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on AskFailure {
      rethrow;
    } on TimeoutException {
      throw const AskFailure(AskError.failed);
    } on SocketException {
      throw const AskFailure(AskError.offline);
    } on AuthException {
      throw const AskFailure(AskError.signedOut);
    } on FunctionsFetchException {
      throw const AskFailure(AskError.offline);
    } on FunctionException catch (e) {
      throw AskFailure(_error(e.status, e.details));
    } on PostgrestException {
      throw const AskFailure(AskError.failed);
    } on FormatException {
      throw const AskFailure(AskError.failed);
    } on TypeError {
      throw const AskFailure(AskError.failed);
    }
  }

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
