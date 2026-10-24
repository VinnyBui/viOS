import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vi_os/features/finance/data/supabase_finance_repository.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';

/// Real SupabaseClient and repository; only the server's reply is faked.
SupabaseFinanceRepository _repo(
  Future<http.Response> Function(http.Request request) reply,
) => SupabaseFinanceRepository(
  SupabaseClient(
    'https://worst.case.supabase.co',
    'publishable-key',
    // Postgrest reads the request back off the response.
    httpClient: MockClient((request) async {
      final r = await reply(request);
      return http.Response(
        r.body,
        r.statusCode,
        headers: r.headers,
        request: request,
      );
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  ),
  timeout: const Duration(milliseconds: 200),
);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, Object?> _category(
  String id,
  String group,
  String name,
  int sort, {
  String icon = 'misc',
}) => {
  'id': id,
  'group': group,
  'name': name,
  'icon': icon,
  'sort_order': sort,
};

Map<String, Object?> _budget(String category, String month, int cents) => {
  'category_id': category,
  'effective_month': month,
  'amount_cents': cents,
};

Future<String> _failureOf(Future<void> Function() call) async {
  try {
    await call();
  } on FinanceFailure catch (e) {
    return e.message;
  }
  fail('should have thrown FinanceFailure');
}

void main() {
  group('loadMonth', () {
    late FinanceMonth month;
    final requests = <Uri>[];

    setUp(() async {
      requests.clear();
      month = await _repo((request) async {
        requests.add(request.url);
        return switch (request.url.pathSegments.last) {
          'categories' => _json([
            _category('eat', 'expenses', 'Eat Out', 2, icon: 'food'),
            _category('pay', 'income', 'Paychecks', 1, icon: 'pay'),
            _category('charge', 'expenses', 'Charging', 1, icon: 'nope'),
            _category('new', 'expenses', 'Gifts', 3),
          ]),
          'category_budgets' => _json([
            _budget('eat', '2026-09-01', 25000),
            _budget('eat', '2026-10-01', 30000),
            _budget('eat', '2026-11-01', 99999),
            _budget('pay', '2026-01-01', 200000),
            _budget('charge', '2026-10-01', 12000),
            _budget('new', '2026-11-01', 5000),
          ]),
          'transactions' => _json([
            {
              'id': 't1',
              'category_id': 'eat',
              'amount_cents': 1840,
              'occurred_on': '2026-10-24',
              'note': 'Pho',
            },
            {
              'id': 't2',
              'category_id': 'pay',
              'amount_cents': 100000,
              'occurred_on': '2026-10-15',
              'note': null,
            },
          ]),
          _ => _json([], 404),
        };
      }).loadMonth(DateTime(2026, 10, 17));
    });

    test('takes the latest budget on or before the month', () {
      expect(month.category('eat')!.budgetCents, 30000);
      expect(month.category('pay')!.budgetCents, 200000);
    });

    test('leaves out categories whose budget starts later', () {
      expect(month.category('new'), isNull);
    });

    test('sorts by group, then sort order', () {
      expect(month.categories.map((c) => c.id), ['pay', 'charge', 'eat']);
    });

    test('maps groups, icons and transactions', () {
      expect(month.month, DateTime(2026, 10));
      expect(month.category('eat')!.group, BudgetGroup.expenses);
      expect(month.category('eat')!.icon, CategoryIcon.food);
      expect(month.category('charge')!.icon, CategoryIcon.misc);
      final pho = month.transactions.first;
      expect(pho.amountCents, 1840);
      expect(pho.date, DateTime(2026, 10, 24));
      expect(pho.note, 'Pho');
      expect(month.transactions.last.note, '');
    });

    test('asks only for this month and earlier', () {
      final tx = requests.firstWhere(
        (u) => u.pathSegments.last == 'transactions',
      );
      expect(tx.queryParametersAll['occurred_on'], [
        'gte.2026-10-01',
        'lt.2026-11-01',
      ]);
      final budgets = requests.firstWhere(
        (u) => u.pathSegments.last == 'category_budgets',
      );
      expect(budgets.queryParameters['effective_month'], 'lte.2026-10-01');
      final categories = requests.firstWhere(
        (u) => u.pathSegments.last == 'categories',
      );
      expect(categories.queryParameters['archived_at'], 'is.null');
    });
  });

  test('addTransaction sends a plain date and the amount in cents', () async {
    late Map<String, Object?> body;
    late String method;
    await _repo((request) async {
      method = request.method;
      body = jsonDecode(request.body) as Map<String, Object?>;
      return http.Response('', 201);
    }).addTransaction(
      categoryId: 'eat',
      amountCents: 1840,
      date: DateTime(2026, 10, 3, 23, 59),
      note: '  Pho  ',
    );
    expect(method, 'POST');
    expect(body, {
      'category_id': 'eat',
      'amount_cents': 1840,
      'occurred_on': '2026-10-03',
      'note': 'Pho',
    });
  });

  group('failures', () {
    // Reads retry on network errors, so a save shows it straight away.
    test('offline', () async {
      final repo = _repo((_) async => throw const SocketException('down'));
      expect(
        await _failureOf(
          () => repo.addTransaction(
            categoryId: 'eat',
            amountCents: 1,
            date: DateTime(2026, 10),
          ),
        ),
        contains('No connection'),
      );
    });

    test('server error never shows raw text', () async {
      final repo = _repo(
        (_) async => _json({
          'code': '42501',
          'message': 'new row violates row-level security policy',
        }, 403),
      );
      final message = await _failureOf(
        () => repo.addTransaction(
          categoryId: 'eat',
          amountCents: 1,
          date: DateTime(2026, 10),
        ),
      );
      expect(message, "Couldn't save it. Try again.");
    });

    test('no response', () async {
      final repo = _repo((_) async {
        await Future<void>.delayed(const Duration(seconds: 1));
        return _json([]);
      });
      expect(
        await _failureOf(() => repo.loadMonth(DateTime(2026, 10))),
        contains("didn't respond"),
      );
    });
  });
}
