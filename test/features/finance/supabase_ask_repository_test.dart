import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vi_os/features/finance/data/supabase_ask_repository.dart';
import 'package:vi_os/features/finance/domain/ask.dart';
import 'package:vi_os/features/finance/domain/ask_repository.dart';

SupabaseAskRepository _repository(
  Future<http.Response> Function(http.Request request) handler,
) => SupabaseAskRepository(
  SupabaseClient(
    'https://worst.case.supabase.co',
    'publishable-key',
    httpClient: MockClient(handler),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  ),
);

http.Response _json(Object? body, http.Request request, [int status = 200]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
      request: request,
    );

final _today = DateTime(2026, 12, 15);

Matcher _fails(AskError error) =>
    throwsA(isA<AskFailure>().having((f) => f.error, 'error', error));

void main() {
  test('access is off without a row', () async {
    final repository = _repository((r) async => _json([], r));
    expect((await repository.loadAccess()).enabled, isFalse);
  });

  test('sends the date and the last five exchanges, and reads what the '
      'answer lists', () async {
    Map<String, Object?>? sent;
    final repository = _repository((r) async {
      switch (r.url.pathSegments.last) {
        case 'ask':
          sent = (jsonDecode(r.body) as Map).cast();
          return _json({
            'answer': r'$28.50',
            'match': 'exact',
            'entries': [
              {'type': 'entry', 'id': 'gone'},
              {
                'type': 'split',
                'id': 'bill',
                'group_id': 'group',
                'date': '2026-12-06',
                'place': 'Lake Grill',
                'my_share_cents': 3200,
                'bill_total_cents': 9600,
                'matched_item': 'Grilled fish',
              },
              {'type': 'entry', 'id': 'e1', 'matched_item': 'Tomato soup'},
            ],
          }, r);
        case 'categories':
          return _json([
            {'id': 'c', 'group': 'expenses', 'name': 'Eating out'},
          ], r);
        default:
          return _json([
            {
              'id': 'e1',
              'category_id': 'c',
              'amount_cents': 2850,
              'occurred_on': '2026-12-05',
              'note': '',
              'location': 'Corner Bistro',
              'receipt_items': <Object>[],
            },
          ], r);
      }
    });

    final answer = await repository.ask(
      ' How much? ',
      today: _today,
      history: [
        for (var i = 0; i < 7; i++) AskExchange(question: 'q$i', answer: 'a'),
      ],
    );

    expect(sent!['question'], 'How much?');
    expect(sent!['today'], '2026-12-15');
    expect((sent!['history']! as List).map((e) => (e as Map)['question']), [
      'q2',
      'q3',
      'q4',
      'q5',
      'q6',
    ]);
    expect(answer.text, r'$28.50');
    expect(answer.results, hasLength(2));
    expect((answer.results[0] as AskSplit).myShareCents, 3200);
    final entry = answer.results[1] as AskEntry;
    expect(entry.transaction.amountCents, 2850);
    expect(entry.matchedItem, 'Tomato soup');
  });

  test('an answer that could not be checked shows what was found', () async {
    final repository = _repository(
      (r) async => _json({
        'answer': null,
        'match': 'exact',
        'entries': [
          {
            'type': 'split',
            'id': 'bill',
            'group_id': 'g',
            'date': '2026-12-06',
            'my_share_cents': 1,
            'bill_total_cents': 2,
          },
        ],
      }, r),
    );
    final answer = await repository.ask('q', today: _today);
    expect(answer.text, AskAnswer.unchecked);
  });

  test('the function codes become the errors the screen shows', () async {
    for (final (status, code, error) in [
      (403, 'access_off', AskError.accessOff),
      (429, 'daily_limit', AskError.dailyLimit),
      (429, 'monthly_limit', AskError.monthlyLimit),
      (429, 'busy', AskError.failed),
      (502, 'failed', AskError.failed),
      (401, 'unauthorized', AskError.signedOut),
    ]) {
      final repository = _repository(
        (r) async => _json({'error': code}, r, status),
      );
      await expectLater(
        repository.ask('q', today: _today),
        _fails(error),
        reason: code,
      );
    }
  });

  test('no connection reads as offline', () async {
    final repository = _repository(
      (r) async => throw const SocketException('down'),
    );
    await expectLater(
      repository.ask('q', today: _today),
      _fails(AskError.offline),
    );
  });

  test('refresh repeats until nothing is left, and never throws', () async {
    var calls = 0;
    await _repository(
      (r) async => _json({'embedded': 20, 'remaining': ++calls < 3}, r),
    ).refreshSearch();
    expect(calls, 3);

    calls = 0;
    await _repository((r) async {
      calls++;
      return _json({'embedded': 0, 'remaining': true}, r);
    }).refreshSearch();
    expect(calls, 1);

    calls = 0;
    await _repository((r) async {
      calls++;
      return _json({'error': 'failed'}, r, 500);
    }).refreshSearch();
    expect(calls, 3);

    calls = 0;
    await _repository(
      (r) async => ++calls == 1
          ? _json({'code': 'WORKER_LIMIT'}, r, 546)
          : _json({'embedded': 2, 'remaining': false}, r),
    ).refreshSearch();
    expect(calls, 2);
  });
}
