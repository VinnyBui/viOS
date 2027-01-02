import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vi_os/features/finance/domain/analytics.dart';
import 'package:vi_os/features/finance/data/supabase_finance_repository.dart';
import 'package:vi_os/features/finance/domain/budget_plan.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/finance/domain/wallet_payment.dart';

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
  group('firstDataMonth', () {
    Future<DateTime?> first(List<Object> budgets, List<Object> entries) =>
        _repo(
          (request) async => _json(
            request.url.pathSegments.last == 'category_budgets'
                ? budgets
                : entries,
          ),
        ).firstDataMonth();

    test('is the earlier of the first budget and the first entry', () async {
      expect(
        await first(
          [
            {'effective_month': '2026-03-01'},
          ],
          [
            {'occurred_on': '2025-11-17'},
          ],
        ),
        DateTime(2025, 11),
      );
    });

    test('is null with nothing saved', () async {
      expect(await first([], []), isNull);
    });
  });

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
            {..._budget('charge', '2026-10-01', 12000), 'due_day': 8},
            _budget('new', '2026-11-01', 5000),
          ]),
          'transactions' => _json([
            {
              'id': 't1',
              'category_id': 'eat',
              'amount_cents': 1840,
              'occurred_on': '2026-10-24',
              'note': 'Noodles',
              'location': 'Noodle Bar, Hayes St',
              'wallet_key': 'samsung:abc',
              'category_guessed': true,
              'repeating_id': 'r1',
            },
            {
              'id': 't2',
              'category_id': 'pay',
              'amount_cents': 100000,
              'occurred_on': '2026-10-15',
              'note': null,
            },
          ]),
          'repeating_entries' => _json([
            {
              'id': 'r1',
              'category_id': 'eat',
              'amount_cents': 4500,
              'note': 'Phone bill',
              'location': null,
              'day_of_month': 5,
              'starts_month': '2026-09-01',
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

    test('reads the due day', () {
      expect(month.category('charge')!.dueDay, 8);
      expect(month.category('eat')!.dueDay, isNull);
      final budgets = requests.firstWhere(
        (u) => u.pathSegments.last == 'category_budgets',
      );
      expect(budgets.queryParameters['select'], contains('due_day'));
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
      final noodles = month.transactions.first;
      expect(noodles.amountCents, 1840);
      expect(noodles.date, DateTime(2026, 10, 24));
      expect(noodles.note, 'Noodles');
      expect(month.transactions.last.note, '');
      expect(noodles.location, 'Noodle Bar, Hayes St');
      expect(month.transactions.last.location, isNull);
    });

    test('reads the wallet mark and the guess', () {
      final noodles = month.transactions.first;
      expect(noodles.wallet, Wallet.samsung);
      expect(noodles.walletKey, 'samsung:abc');
      expect(noodles.categoryGuessed, isTrue);
      final paycheck = month.transactions.last;
      expect(paycheck.wallet, isNull);
      expect(paycheck.categoryGuessed, isFalse);
    });

    test('selects wallet_key and category_guessed', () {
      final tx = requests.firstWhere(
        (u) => u.pathSegments.last == 'transactions',
      );
      expect(tx.queryParameters['select'], contains('wallet_key'));
      expect(tx.queryParameters['select'], contains('category_guessed'));
    });

    test('reads the active repeats and each entry\'s link', () {
      final repeat = month.repeating.single;
      expect(repeat.id, 'r1');
      expect(repeat.categoryId, 'eat');
      expect(repeat.amountCents, 4500);
      expect(repeat.note, 'Phone bill');
      expect(repeat.location, isNull);
      expect(repeat.dayOfMonth, 5);
      expect(repeat.startsMonth, DateTime(2026, 9));
      expect(month.transactions.first.repeatingId, 'r1');
      expect(month.transactions.last.repeatingId, isNull);
      final asked = requests.firstWhere(
        (u) => u.pathSegments.last == 'repeating_entries',
      );
      expect(asked.queryParameters['stopped_at'], 'is.null');
      final tx = requests.firstWhere(
        (u) => u.pathSegments.last == 'transactions',
      );
      expect(tx.queryParameters['select'], contains('repeating_id'));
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
    });

    test('asks for entries oldest first, in logged order', () {
      final tx = requests.firstWhere(
        (u) => u.pathSegments.last == 'transactions',
      );
      expect(
        tx.queryParameters['order'],
        'occurred_on.asc.nullslast,created_at.asc.nullslast',
      );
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
      id: 'new',
      categoryId: 'eat',
      amountCents: 1840,
      date: DateTime(2026, 10, 3, 23, 59),
      note: '  Noodles  ',
      location: '  Hayes St  ',
    );
    expect(method, 'POST');
    expect(body, {
      'id': 'new',
      'category_id': 'eat',
      'amount_cents': 1840,
      'occurred_on': '2026-10-03',
      'note': 'Noodles',
      'location': 'Hayes St',
    });
  });

  test('addTransaction sends a blank location as null', () async {
    late Map<String, Object?> body;
    await _repo((request) async {
      body = jsonDecode(request.body) as Map<String, Object?>;
      return http.Response('', 201);
    }).addTransaction(
      id: 'new',
      categoryId: 'eat',
      amountCents: 1840,
      date: DateTime(2026, 10, 3),
      location: '   ',
    );
    expect(body, containsPair('location', null));
  });

  final noodles = Transaction(
    id: 'abc',
    categoryId: 'eat',
    amountCents: 2150,
    date: DateTime(2026, 10, 3),
    note: ' Noodles ',
    location: '   ',
  );

  test('updateTransaction patches only that entry', () async {
    late http.Request sent;
    await _repo((request) async {
      sent = request;
      return http.Response('', 204);
    }).updateTransaction(noodles);
    expect(sent.method, 'PATCH');
    expect(sent.url.queryParameters['id'], 'eq.abc');
    expect(jsonDecode(sent.body), {
      'category_id': 'eat',
      'amount_cents': 2150,
      'occurred_on': '2026-10-03',
      'note': 'Noodles',
      'location': null,
      'category_guessed': false,
    });
  });

  test('updateTransaction with from writes only what differs', () async {
    late http.Request sent;
    await _repo((request) async {
      sent = request;
      return http.Response('', 204);
    }).updateTransaction(noodles.copyWith(note: 'Soup'), from: noodles);
    expect(jsonDecode(sent.body), {'note': 'Soup', 'category_guessed': false});
  });

  test('deleteTransaction deletes only that entry', () async {
    late http.Request sent;
    await _repo((request) async {
      sent = request;
      return http.Response('', 204);
    }).deleteTransaction('abc');
    expect(sent.method, 'DELETE');
    expect(sent.url.queryParameters['id'], 'eq.abc');
  });

  test('restoreTransaction puts it back with its id', () async {
    late http.Request sent;
    await _repo((request) async {
      sent = request;
      return http.Response('', 201);
    }).restoreTransaction(noodles);
    expect(sent.method, 'POST');
    expect(jsonDecode(sent.body), containsPair('id', 'abc'));
    expect(jsonDecode(sent.body), containsPair('amount_cents', 2150));
  });

  test('restoreTransaction keeps the wallet mark and the guess', () async {
    late http.Request sent;
    await _repo((request) async {
      sent = request;
      return http.Response('', 201);
    }).restoreTransaction(
      Transaction(
        id: 'abc',
        categoryId: 'eat',
        amountCents: 2150,
        date: DateTime(2026, 10, 3),
        walletKey: 'google:xyz',
        categoryGuessed: true,
      ),
    );
    final body = jsonDecode(sent.body) as Map;
    expect(body['wallet_key'], 'google:xyz');
    expect(body['category_guessed'], true);
  });

  test('updateTransaction clears the guess and leaves wallet_key', () async {
    late http.Request sent;
    await _repo((request) async {
      sent = request;
      return http.Response('', 204);
    }).updateTransaction(
      Transaction(
        id: 'abc',
        categoryId: 'eat',
        amountCents: 2150,
        date: DateTime(2026, 10, 3),
        walletKey: 'google:xyz',
        categoryGuessed: true,
      ),
    );
    final body = jsonDecode(sent.body) as Map;
    expect(body['category_guessed'], false);
    expect(body.containsKey('wallet_key'), isFalse);
  });

  test('restoreTransaction keeps when it was first logged', () async {
    late http.Request sent;
    await _repo((request) async {
      sent = request;
      return http.Response('', 201);
    }).restoreTransaction(
      Transaction(
        id: 'abc',
        categoryId: 'eat',
        amountCents: 2150,
        date: DateTime(2026, 10, 3),
        createdAt: DateTime.utc(2026, 10, 3, 21, 20),
      ),
    );
    expect(
      jsonDecode(sent.body),
      containsPair('created_at', '2026-10-03T21:20:00.000Z'),
    );
  });

  test('a failed delete never shows raw text', () async {
    final repo = _repo(
      (_) async =>
          _json({'code': '42501', 'message': 'permission denied'}, 403),
    );
    expect(
      await _failureOf(() => repo.deleteTransaction('abc')),
      "Couldn't delete it. Try again.",
    );
  });

  group('failures', () {
    // Reads retry on network errors, so a save shows it straight away.
    test('offline', () async {
      final repo = _repo((_) async => throw const SocketException('down'));
      expect(
        await _failureOf(
          () => repo.addTransaction(
            id: 'new',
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
          id: 'new',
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

  group('savedAt', () {
    Future<Map<String, Object?>> sent({required bool everyMonth}) async {
      late Map<String, Object?> body;
      await _repo((request) async {
        body = jsonDecode(request.body) as Map<String, Object?>;
        return http.Response('', 204);
      }).addTransaction(
        id: 'new',
        categoryId: 'eat',
        amountCents: 1,
        date: DateTime(2026, 10, 3),
        everyMonth: everyMonth,
        savedAt: DateTime.utc(2026, 10, 3, 21, 20),
      );
      return body;
    }

    test('reaches the insert', () async {
      expect(
        await sent(everyMonth: false),
        containsPair('created_at', '2026-10-03T21:20:00.000Z'),
      );
    });

    test('reaches save_entry', () async {
      expect(
        await sent(everyMonth: true),
        containsPair('p_created_at', '2026-10-03T21:20:00.000Z'),
      );
    });
  });

  group('what kind of failure', () {
    Future<FinanceFailure> failure(SupabaseFinanceRepository repo) async {
      try {
        await repo.addTransaction(
          id: 'new',
          categoryId: 'eat',
          amountCents: 1,
          date: DateTime(2026, 10),
        );
      } on FinanceFailure catch (e) {
        return e;
      }
      fail('should have thrown FinanceFailure');
    }

    test('a dropped connection is offline', () async {
      final f = await failure(
        _repo((_) async => throw http.ClientException('closed')),
      );
      expect((f.offline, f.permanent), (true, false));
    });

    test('a refusal is permanent', () async {
      final f = await failure(
        _repo((_) async => _json({'code': '23503', 'message': 'fk'}, 409)),
      );
      expect((f.offline, f.permanent), (false, true));
    });

    test('a server fault is neither', () async {
      final f = await failure(
        _repo((_) async => _json({'code': 'XX000', 'message': 'x'}, 500)),
      );
      expect((f.offline, f.permanent), (false, false));
    });

    test(
      'an expired token with no signal is offline, not signed out',
      () async {
        final client = SupabaseClient(
          'https://worst.case.supabase.co',
          'publishable-key',
          httpClient: MockClient(
            (_) async => throw http.ClientException('closed'),
          ),
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        );
        String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o)));
        await client.auth.setInitialSession(
          jsonEncode({
            'access_token':
                '${part({'alg': 'HS256'})}.${part({'exp': 1000})}.sig',
            'token_type': 'bearer',
            'refresh_token': 'r',
            'user': {
              'id': 'u',
              'aud': 'authenticated',
              'app_metadata': <String, Object?>{},
              'user_metadata': <String, Object?>{},
              'created_at': '2026-01-01T00:00:00Z',
            },
          }),
        );
        client.auth.onAuthStateChange.listen((_) {}, onError: (_) {});
        final f = await failure(
          SupabaseFinanceRepository(
            client,
            timeout: const Duration(minutes: 1),
          ),
        );
        expect(f.message, contains('No connection'));
        expect(f.offline, isTrue);
      },
    );
  });

  group('loadPlan', () {
    late BudgetPlan plan;

    setUp(() async {
      plan = await _repo((request) async {
        return switch (request.url.pathSegments.last) {
          'categories' => _json([
            _category('car', 'bills', 'Car Payment', 2, icon: 'bill'),
            _category('apple', 'bills', 'Apple', 1, icon: 'bill'),
            _category('gone', 'expenses', 'Gifts', 1),
            _category('back', 'expenses', 'Gym', 2),
          ]),
          'category_budgets' => _json([
            {..._budget('car', '2026-09-01', 50000), 'due_day': 11},
            {..._budget('car', '2026-10-01', 45000), 'due_day': 12},
            _budget('apple', '2026-01-01', 299),
            _budget('gone', '2026-01-01', 5000),
            {..._budget('gone', '2026-10-01', 0), 'removed': true},
            {..._budget('back', '2026-08-01', 0), 'removed': true},
            _budget('back', '2026-09-01', 3000),
          ]),
          _ => _json([], 404),
        };
      }).loadPlan(DateTime(2026, 10, 9));
    });

    test('takes the latest row, with its due day', () {
      final car = plan.categories.firstWhere((c) => c.id == 'car');
      expect(car.amountCents, 45000);
      expect(car.dueDay, 12);
      expect(plan.month, DateTime(2026, 10));
    });

    test('leaves out a category removed from this month on', () {
      expect(plan.categories.map((c) => c.id), ['apple', 'car', 'back']);
    });
  });

  test('loadMonth leaves out removed categories too', () async {
    final month = await _repo((request) async {
      return switch (request.url.pathSegments.last) {
        'categories' => _json([_category('gone', 'expenses', 'Gifts', 1)]),
        'category_budgets' => _json([
          _budget('gone', '2026-01-01', 5000),
          {..._budget('gone', '2026-10-01', 0), 'removed': true},
        ]),
        _ => _json([]),
      };
    }).loadMonth(DateTime(2026, 10));
    expect(month.categories, isEmpty);
  });

  test('pay logged under a removed income category stays its income', () async {
    final month = await _repo((request) async {
      return switch (request.url.pathSegments.last) {
        'categories' => _json([
          _category('ot', 'income', 'OT', 1, icon: 'pay'),
          _category('bonus', 'income', 'Bonus', 2),
        ]),
        'category_budgets' => _json([
          _budget('ot', '2026-01-01', 5000),
          {..._budget('ot', '2026-10-01', 0), 'removed': true},
        ]),
        'transactions' => _json([
          for (final id in ['t1', 't2'])
            {
              'id': id,
              'category_id': 'ot',
              'amount_cents': 100000,
              'occurred_on': '2026-10-15',
            },
        ]),
        _ => _json([]),
      };
    }).loadMonth(DateTime(2026, 10));
    expect(month.categories, isEmpty);
    expect(month.category('ot'), isNull);
    final ot = month.loggedCategory('ot')!;
    expect((ot.name, ot.icon, ot.budgetCents), ('OT', CategoryIcon.pay, 0));
    // Nothing was logged under it, so this month doesn't have it.
    expect(month.loggedCategory('bonus'), isNull);
    expect(month.loggedCents(BudgetGroup.income), 200000);
    expect(month.plannedCents(BudgetGroup.income), 0);
    expect(month.without({'t1', 't2'}).hasGroup(BudgetGroup.income), isFalse);
    expect(month.outCents, 0);
    expect(month.outThisWeekCents(DateTime(2026, 10, 17)), 0);
    // A swiped-away row rebuilds the month.
    expect(month.without({'t2'}).outCents, 0);
  });

  test('savePlan sends one call with every edit', () async {
    late Uri url;
    late Map<String, Object?> body;
    await _repo((request) async {
      url = request.url;
      body = jsonDecode(request.body) as Map<String, Object?>;
      return http.Response('', 204);
    }).savePlan(DateTime(2026, 11, 20), [
      const PlanEdit(
        category: PlanCategory(
          id: 'car',
          group: BudgetGroup.bills,
          name: ' Car Payment ',
          icon: CategoryIcon.bill,
          amountCents: 45000,
          dueDay: 11,
        ),
        sortOrder: 2,
        detailsChanged: false,
        budgetChanged: true,
      ),
      const PlanEdit(
        category: PlanCategory(
          newId: 'gym',
          group: BudgetGroup.expenses,
          name: 'Gym',
          icon: CategoryIcon.misc,
          amountCents: 3000,
        ),
        sortOrder: 6,
        detailsChanged: true,
        budgetChanged: true,
      ),
    ]);
    expect(url.path, '/rest/v1/rpc/save_plan');
    expect(body['p_month'], '2026-11-01');
    expect(body['p_today'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    expect(body['p_items'], [
      {
        'id': 'car',
        'group': 'bills',
        'name': 'Car Payment',
        'icon': 'bill',
        'sort_order': 2,
        'details': false,
        'budget': true,
        'amount_cents': 45000,
        'due_day': 11,
        'removed': false,
      },
      {
        'id': null,
        'new_id': 'gym',
        'group': 'expenses',
        'name': 'Gym',
        'icon': 'misc',
        'sort_order': 6,
        'details': true,
        'budget': true,
        'amount_cents': 3000,
        'due_day': null,
        'removed': false,
      },
    ]);
  });

  test('savePlan failure never shows raw text', () async {
    final repo = _repo(
      (_) async =>
          _json({'code': 'P0001', 'message': 'category 123 not found'}, 400),
    );
    final message = await _failureOf(
      () => repo.savePlan(DateTime(2026, 10), [
        const PlanEdit(
          category: PlanCategory(
            id: 'x',
            group: BudgetGroup.bills,
            name: 'X',
            icon: CategoryIcon.bill,
            amountCents: 1,
          ),
          sortOrder: 1,
          detailsChanged: true,
          budgetChanged: false,
        ),
      ]),
    );
    expect(message, "Couldn't save the budget. Try again.");
  });

  group('repeating', () {
    final repeat = RepeatingEntry(
      id: 'r1',
      categoryId: 'eat',
      amountCents: 4500,
      note: 'Phone bill',
      dayOfMonth: 5,
      startsMonth: DateTime(2026, 9),
    );

    Map<String, Object?> saved(String id, String date) => {
      'id': id,
      'category_id': 'eat',
      'amount_cents': 4500,
      'occurred_on': date,
      'note': 'Phone bill',
      'location': null,
      'repeating_id': 'r1',
    };

    final duplicate = {'code': '23505', 'message': 'duplicate key value'};

    Future<http.Request> sentBy(
      Future<void> Function(SupabaseFinanceRepository repo) call, {
      Object reply = '',
    }) async {
      late http.Request sent;
      await call(
        _repo((request) async {
          sent = request;
          return _json(reply);
        }),
      );
      return sent;
    }

    test('addTransaction with everyMonth calls the add RPC', () async {
      final sent = await sentBy(
        (repo) => repo.addTransaction(
          id: 'new',
          categoryId: 'eat',
          amountCents: 4500,
          date: DateTime(2026, 10, 5),
          note: ' Phone bill ',
          location: ' ',
          everyMonth: true,
        ),
        reply: 'r1',
      );
      expect(sent.url.path, '/rest/v1/rpc/save_entry');
      expect(jsonDecode(sent.body), {
        'p_id': 'new',
        'p_items': <Object?>[],
        'p_split_bill_id': null,
        'p_every_month': true,
        'p_category_id': 'eat',
        'p_amount_cents': 4500,
        'p_occurred_on': '2026-10-05',
        'p_note': 'Phone bill',
        'p_location': null,
      });
    });

    test('startRepeating returns the id the RPC gives', () async {
      late String id;
      final sent = await sentBy(
        (repo) async => id = await repo.startRepeating('t1'),
        reply: 'r1',
      );
      expect(sent.url.path, '/rest/v1/rpc/start_repeating');
      expect(jsonDecode(sent.body), {'p_transaction_id': 't1'});
      expect(id, 'r1');
    });

    test('stop sets stopped_at and resume clears it', () async {
      final stop = await sentBy((repo) => repo.stopRepeating('r1'));
      expect(stop.method, 'PATCH');
      expect(stop.url.path, '/rest/v1/repeating_entries');
      expect(stop.url.queryParameters['id'], 'eq.r1');
      expect((jsonDecode(stop.body) as Map)['stopped_at'], isNotNull);
      final resume = await sentBy((repo) => repo.resumeRepeating('r1'));
      expect(resume.url.queryParameters['id'], 'eq.r1');
      expect(jsonDecode(resume.body), {'stopped_at': null});
    });

    test('logRepeat inserts a linked entry and returns it', () async {
      Transaction? logged;
      final sent = await sentBy(
        (repo) async => logged = await repo.logRepeat(
          repeat,
          DateTime(2026, 10, 5),
          title: 'Phone bill',
        ),
        reply: saved('t9', '2026-10-05'),
      );
      expect(jsonDecode(sent.body), {
        'category_id': 'eat',
        'amount_cents': 4500,
        'occurred_on': '2026-10-05',
        'note': 'Phone bill',
        'location': null,
        'repeating_id': 'r1',
      });
      expect(logged!.id, 't9');
      expect(logged!.repeatingId, 'r1');
    });

    test('logRepeat is null when the month is already logged', () async {
      final repo = _repo((_) async => _json(duplicate, 409));
      expect(
        await repo.logRepeat(repeat, DateTime(2026, 10, 5), title: 'Phone'),
        isNull,
      );
    });

    test('newestRepeatLog asks for the latest date, or is null', () async {
      late http.Request sent;
      final found = await _repo((request) async {
        sent = request;
        return _json([saved('t9', '2026-10-05')]);
      }).newestRepeatLog('r1');
      expect(found!.id, 't9');
      expect(sent.url.queryParameters['repeating_id'], 'eq.r1');
      expect(sent.url.queryParameters['order'], startsWith('occurred_on.desc'));
      expect(sent.url.queryParameters['limit'], '1');
      expect(await _repo((_) async => _json([])).newestRepeatLog('r1'), isNull);
    });

    test(
      'restoreTransaction keeps the link; an update never sends it',
      () async {
        final entry = Transaction(
          id: 't9',
          categoryId: 'eat',
          amountCents: 4500,
          date: DateTime(2026, 10, 5),
          repeatingId: 'r1',
        );
        final restored = await sentBy((repo) => repo.restoreTransaction(entry));
        expect(jsonDecode(restored.body), containsPair('repeating_id', 'r1'));
        final updated = await sentBy((repo) => repo.updateTransaction(entry));
        expect(jsonDecode(updated.body), isNot(contains('repeating_id')));
      },
    );

    test('a clashing edit says the month is already logged', () async {
      final repo = _repo((_) async => _json(duplicate, 409));
      expect(
        await _failureOf(() => repo.updateTransaction(noodles)),
        'This repeating entry is already logged in that month.',
      );
    });

    test('failures name what did not happen', () async {
      final repo = _repo(
        (_) async => _json({'code': '42501', 'message': 'denied'}, 403),
      );
      expect(
        await _failureOf(() => repo.startRepeating('t1')),
        "Couldn't turn on Every month. Try again.",
      );
      expect(
        await _failureOf(() => repo.stopRepeating('r1')),
        "Couldn't turn off Every month. Try again.",
      );
      expect(
        await _failureOf(
          () => repo.logRepeat(repeat, DateTime(2026, 10, 5), title: 'Rent'),
        ),
        "Couldn't log Rent. Try again.",
      );
    });
  });

  group('receipt items', () {
    const items = [
      ReceiptLine(name: 'Soup', cents: 900, myCents: 450),
      ReceiptLine(name: 'Bread', cents: 300),
    ];
    const sentItems = [
      {'name': 'Soup', 'cents': 900, 'my_cents': 450},
      {'name': 'Bread', 'cents': 300, 'my_cents': null},
    ];

    Future<List<http.Request>> sentBy(
      Future<void> Function(SupabaseFinanceRepository repo) call,
    ) async {
      final sent = <http.Request>[];
      await call(
        _repo((request) async {
          sent.add(request);
          return _json('id');
        }),
      );
      return sent;
    }

    test('an entry with items and a bill saves in one call', () async {
      final sent = await sentBy(
        (repo) => repo.addTransaction(
          id: 'new',
          categoryId: 'eat',
          amountCents: 450,
          date: DateTime(2026, 10, 5),
          items: items,
          splitBillId: 'b1',
          everyMonth: true,
        ),
      );
      expect(sent.single.url.path, '/rest/v1/rpc/save_entry');
      expect(jsonDecode(sent.single.body), {
        'p_id': 'new',
        'p_category_id': 'eat',
        'p_amount_cents': 450,
        'p_occurred_on': '2026-10-05',
        'p_note': '',
        'p_location': null,
        'p_items': sentItems,
        'p_split_bill_id': 'b1',
        'p_every_month': true,
      });
    });

    test('Undo sends the items and the link back', () async {
      final sent = await sentBy(
        (repo) => repo.restoreTransaction(
          Transaction(
            id: 'abc',
            categoryId: 'eat',
            amountCents: 450,
            date: DateTime(2026, 10, 5),
            items: items,
            splitBillId: 'b1',
          ),
        ),
      );
      expect(sent.single.url.path, '/rest/v1/rpc/save_entry');
      final body = jsonDecode(sent.single.body) as Map;
      expect(body['p_id'], 'abc');
      expect(body['p_items'], sentItems);
      expect(body['p_split_bill_id'], 'b1');
    });

    test('loads them with the entry, in bill order', () async {
      final history = await _repo((request) async {
        if (request.url.pathSegments.last == 'categories') {
          return _json([_category('eat', 'expenses', 'Eating out', 0)]);
        }
        if (request.url.queryParameters['select'] == 'id') return _json([]);
        return _json([
          {
            'id': 'abc',
            'category_id': 'eat',
            'amount_cents': 450,
            'occurred_on': '2026-10-05',
            'split_bill_id': 'b1',
            'receipt_items': [
              {'line_no': 2, 'name': 'Bread', 'cents': 300, 'my_cents': null},
              {'line_no': 1, 'name': 'Soup', 'cents': 900, 'my_cents': 450},
            ],
          },
        ]);
      }).loadHistory(DateTime(2026, 10, 15));
      expect(history.entries.single.items, items);
      expect(history.entries.single.splitBillId, 'b1');
      expect(history.hasEarlier, isFalse);
      expect(history.total(Span.month(history.thisMonth)), 450);
    });

    test('history reads six months, page by page', () async {
      final requests = <Uri>[];
      final history = await _repo((request) async {
        requests.add(request.url);
        if (request.url.pathSegments.last == 'categories') return _json([]);
        if (request.url.queryParameters['select'] == 'id') {
          return _json([
            {'id': 'old'},
          ]);
        }
        final offset = int.parse(request.url.queryParameters['offset'] ?? '0');
        return _json([
          for (var i = offset; i < 1001 && i < offset + 1000; i++)
            {
              'id': '$i',
              'category_id': 'eat',
              'amount_cents': 1,
              'occurred_on': '2026-10-05',
            },
        ]);
      }).loadHistory(DateTime(2026, 10, 15));
      expect(history.entries, hasLength(1001));
      expect(history.hasEarlier, isTrue);
      final first = requests.firstWhere(
        (u) => u.pathSegments.last == 'transactions',
      );
      expect(first.queryParametersAll['occurred_on'], [
        'gte.2026-05-01',
        'lt.2026-11-01',
      ]);
    });

    test('history reaches back to the day asked for', () async {
      final requests = <Uri>[];
      final history = await _repo((request) async {
        requests.add(request.url);
        return _json([]);
      }).loadHistory(DateTime(2026, 10, 15), from: DateTime(2026, 2));
      expect(history.start, DateTime(2026, 2));
      expect(
        requests.map((u) => u.queryParametersAll['occurred_on']),
        containsAll([
          ['gte.2026-02-01', 'lt.2026-11-01'],
          ['lt.2026-02-01'],
        ]),
      );
    });
  });

  group('a retry after a timeout', () {
    late Map<String, Map<String, Object?>> rows;
    late Set<String> running;
    late List<String> calls;
    late SupabaseFinanceRepository repo;

    setUp(() {
      rows = {};
      running = {};
      calls = [];
      var first = true;
      http.Response taken(String constraint) => _json({
        'code': '23505',
        'message':
            'duplicate key value violates unique constraint "$constraint"',
      }, 409);
      void repeat(String id) {
        final repeatId = rows[id]!['repeating_id'] ??= 'r1';
        running.add(repeatId as String);
      }

      repo = _repo((request) async {
        final path = request.url.pathSegments.last;
        calls.add('${request.method} $path');
        final body = jsonDecode(request.body) as Map<String, Object?>;
        final http.Response reply;
        if (path == 'save_entry' ||
            (path == 'transactions' && request.method == 'POST')) {
          final rpc = path == 'save_entry';
          final id = body[rpc ? 'p_id' : 'id']! as String;
          if (rows.containsKey(id)) return taken('transactions_pkey');
          rows[id] = {
            'amount_cents': body[rpc ? 'p_amount_cents' : 'amount_cents'],
          };
          if (body['p_every_month'] == true) repeat(id);
          reply = http.Response('', 201);
        } else if (path == 'transactions') {
          final id = request.url.queryParameters['id']!.substring(3);
          rows[id]!.addAll(body);
          reply = _json({'repeating_id': rows[id]!['repeating_id']});
        } else if (path == 'repeating_entries') {
          running.clear();
          reply = http.Response('', 204);
        } else {
          repeat(body['p_transaction_id']! as String);
          reply = _json('r1');
        }
        // The first request lands, too late for the phone to hear.
        if (first) {
          first = false;
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
        return reply;
      });
    });

    Future<void> add(
      int cents, {
      bool everyMonth = false,
      List<ReceiptLine> items = const [],
    }) => repo.addTransaction(
      id: 'one',
      categoryId: 'eat',
      amountCents: cents,
      date: DateTime(2026, 10, 5),
      everyMonth: everyMonth,
      items: items,
    );

    test('leaves one row with the latest values', () async {
      await expectLater(add(100), throwsA(isA<FinanceFailure>()));
      await add(250);
      expect(rows.keys, ['one']);
      expect(rows['one']!['amount_cents'], 250);
      expect(running, isEmpty);
    });

    test('through the RPC too', () async {
      const items = [ReceiptLine(name: 'Fries', cents: 100, myCents: 100)];
      await expectLater(add(100, items: items), throwsA(isA<FinanceFailure>()));
      await add(250, items: items);
      expect(rows.keys, ['one']);
      expect(rows['one']!['amount_cents'], 250);
    });

    test('with Every month still on restarts the repeat fresh', () async {
      await expectLater(
        add(100, everyMonth: true),
        throwsA(isA<FinanceFailure>()),
      );
      calls.clear();
      await add(250, everyMonth: true);
      expect(calls, [
        'POST save_entry',
        'PATCH transactions',
        'PATCH repeating_entries',
        'POST start_repeating',
      ]);
      expect(running, {'r1'});
    });

    test('with Every month turned off stops the repeat', () async {
      await expectLater(
        add(100, everyMonth: true),
        throwsA(isA<FinanceFailure>()),
      );
      await add(100);
      expect(rows.keys, ['one']);
      expect(running, isEmpty);
    });

    test('other unique rules still fail', () async {
      final other = _repo(
        (_) async => _json({
          'code': '23505',
          'message':
              'duplicate key value violates unique constraint '
              '"transactions_repeating_month_key"',
        }, 409),
      );
      expect(
        await _failureOf(
          () => other.addTransaction(
            id: 'one',
            categoryId: 'eat',
            amountCents: 1,
            date: DateTime(2026, 10),
          ),
        ),
        "Couldn't save it. Try again.",
      );
    });
  });
}
