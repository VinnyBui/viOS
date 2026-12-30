import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vi_os/features/split/data/supabase_split_group_repository.dart';
import 'package:vi_os/features/split/domain/split_group_repository.dart';

void main() {
  test('people and bills load oldest first, so the owner leads', () async {
    final order = <String, String?>{};
    final repository = SupabaseSplitGroupRepository(
      SupabaseClient(
        'https://worst.case.supabase.co',
        'publishable-key',
        httpClient: MockClient((request) async {
          order[request.url.pathSegments.last] =
              request.url.queryParameters['order'];
          return http.Response(
            '[]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );

    await repository.loadGroups();

    expect(order['split_people'], startsWith('sort_order.asc'));
    expect(order['split_people'], contains(',created_at.asc'));
    expect(order['split_bills'], startsWith('occurred_on.asc'));
    expect(order['split_bills'], contains(',created_at.asc'));
  });

  test('deleting a group is one request', () async {
    final calls = <String>[];
    final repository = SupabaseSplitGroupRepository(
      SupabaseClient(
        'https://worst.case.supabase.co',
        'publishable-key',
        httpClient: MockClient((request) async {
          calls.add(
            '${request.method} ${request.url.pathSegments.last} '
            '${request.body}',
          );
          return http.Response('', 204, request: request);
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );

    await repository.deleteGroup('group');

    expect(calls, ['POST delete_split_group {"p_id":"group"}']);
  });

  test('a group that could not be deleted says so', () async {
    final repository = SupabaseSplitGroupRepository(
      SupabaseClient(
        'https://worst.case.supabase.co',
        'publishable-key',
        httpClient: MockClient(
          (request) async => http.Response(
            '{"message":"boom","code":"XX000"}',
            500,
            headers: {'content-type': 'application/json'},
            request: request,
          ),
        ),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );

    await expectLater(
      repository.deleteGroup('group'),
      throwsA(
        isA<SplitGroupFailure>().having(
          (f) => f.message,
          'message',
          "Couldn't delete the group. Try again.",
        ),
      ),
    );
  });

  test(
    'every new person sends a name, since a missing one goes in as null',
    () async {
      List<Object?>? people;
      final repository = SupabaseSplitGroupRepository(
        SupabaseClient(
          'https://worst.case.supabase.co',
          'publishable-key',
          // Postgrest reads the request back off the response.
          httpClient: MockClient((request) async {
            if (request.url.path.endsWith('split_people')) {
              people = jsonDecode(request.body) as List<Object?>;
            }
            return http.Response(
              jsonEncode({'id': 'group'}),
              201,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }),
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

      await repository.createGroup('Roommates', [' Anna ']);

      expect(people, [
        {'group_id': 'group', 'is_me': true, 'name': '', 'sort_order': 0},
        {'group_id': 'group', 'is_me': false, 'name': 'Anna', 'sort_order': 1},
      ]);
    },
  );

  test('a deleted bill put back is linked to its entry again', () async {
    final calls = <String>[];
    final repository = SupabaseSplitGroupRepository(
      SupabaseClient(
        'https://worst.case.supabase.co',
        'publishable-key',
        httpClient: MockClient((request) async {
          final what = request.url.pathSegments.last;
          calls.add(
            '${request.method} $what'
            '${request.method == 'PATCH' ? ' ${request.url.query}' : ''}',
          );
          return http.Response(
            switch ((request.method, what)) {
              ('GET', 'transactions') => '[{"id":"entry"}]',
              ('POST', 'save_split_bill') => '"bill"',
              _ => '',
            },
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );
    Future<void> save() => repository.saveBill(
      id: 'bill',
      groupId: 'group',
      paidBy: 'me',
      place: 'Bistro',
      date: DateTime(2026, 12, 5),
      shares: {'me': 100},
      draft: {},
    );

    await repository.deleteBill('bill');
    await save();
    await save();

    final patches = calls.where((c) => c.startsWith('PATCH')).toList();
    expect(patches, hasLength(1));
    expect(patches.single, contains('id=in.%28%22entry%22%29'));
    expect(patches.single, contains('split_bill_id=is.null'));
  });
}
