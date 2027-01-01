import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vi_os/features/split/data/supabase_split_group_repository.dart';
import 'package:vi_os/features/split/domain/split_group.dart';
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
            if (request.method == 'POST' &&
                request.url.path.endsWith('split_people')) {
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

      await repository.createGroup(
        'group',
        name: 'Roommates',
        people: const [
          GroupPerson(id: 'me', name: '', isMe: true),
          GroupPerson(id: 'anna', name: ' Anna '),
        ],
      );

      expect(people, [
        {
          'id': 'me',
          'group_id': 'group',
          'is_me': true,
          'name': '',
          'sort_order': 0,
        },
        {
          'id': 'anna',
          'group_id': 'group',
          'is_me': false,
          'name': 'Anna',
          'sort_order': 1,
        },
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

  /// The requests a failed [SupabaseSplitGroupRepository.createGroup] makes
  /// when writing the people fails and [saved] is who's already there.
  Future<List<String>> failedStart(String saved) async {
    final calls = <String>[];
    final repository = SupabaseSplitGroupRepository(
      SupabaseClient(
        'https://worst.case.supabase.co',
        'publishable-key',
        httpClient: MockClient((request) async {
          final what = request.url.pathSegments.last;
          calls.add('${request.method} $what');
          final fails = request.method == 'POST' && what == 'split_people';
          return http.Response(
            fails
                ? '{"message":"boom","code":"XX000"}'
                : request.method == 'GET'
                ? saved
                : '',
            fails ? 500 : 200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );
    await expectLater(
      repository.createGroup(
        'group',
        name: 'Roommates',
        people: const [GroupPerson(id: 'me', name: '', isMe: true)],
      ),
      throwsA(isA<SplitGroupFailure>()),
    );
    return calls;
  }

  test('a failed start removes a group nobody is in', () async {
    expect(await failedStart('[]'), contains('DELETE split_groups'));
  });

  test('a failed retry keeps the group an earlier try saved', () async {
    expect(
      await failedStart('[{"id":"me"}]'),
      isNot(contains('DELETE split_groups')),
    );
  });

  /// A repository that gives up after 20 ms, where the request [slow] takes
  /// longer. Every request lands in [calls]; the group has nobody in it.
  SupabaseSplitGroupRepository impatient(
    List<String> calls, {
    required String slow,
    bool rejectsPeople = false,
  }) => SupabaseSplitGroupRepository(
    SupabaseClient(
      'https://worst.case.supabase.co',
      'publishable-key',
      httpClient: MockClient((request) async {
        final what = '${request.method} ${request.url.pathSegments.last}';
        calls.add(what);
        if (what == slow) {
          await Future<void>.delayed(const Duration(milliseconds: 60));
        }
        final fails = rejectsPeople && what == 'POST split_people';
        return http.Response(
          fails
              ? '{"message":"boom","code":"XX000"}'
              : request.method == 'GET'
              ? '[]'
              : '',
          fails ? 500 : 200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    ),
    timeout: const Duration(milliseconds: 20),
  );

  Future<void> givenUp(Future<void> call) async {
    await expectLater(call, throwsA(isA<SplitGroupFailure>()));
    // Long enough for anything the abandoned call still sends.
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }

  for (final (moment, slow, rejects, sent) in const [
    (
      'during the group write',
      'POST split_groups',
      false,
      ['POST split_groups'],
    ),
    (
      'before a late rejection',
      'POST split_people',
      true,
      ['POST split_groups', 'POST split_people'],
    ),
    (
      'during the cleanup check',
      'GET split_people',
      true,
      ['POST split_groups', 'POST split_people', 'GET split_people'],
    ),
  ]) {
    test('a start given up on $moment sends nothing more', () async {
      final calls = <String>[];
      final repository = impatient(calls, slow: slow, rejectsPeople: rejects);

      await givenUp(
        repository.createGroup(
          'group',
          name: 'Roommates',
          people: const [GroupPerson(id: 'me', name: '', isMe: true)],
        ),
      );

      expect(calls, sent);
    });
  }

  test('an edit given up on sends nothing more', () async {
    final calls = <String>[];
    final repository = impatient(calls, slow: 'PATCH split_groups');

    await givenUp(
      repository.updateGroup(
        'group',
        name: 'Roommates',
        renamed: {'anna': 'Ann'},
        added: const [GroupPerson(id: 'ben', name: 'Ben')],
        addAt: 2,
        removed: ['cleo'],
      ),
    );

    expect(calls, ['PATCH split_groups']);
  });

  test('a start writes over an earlier try and drops who left', () async {
    final requests = <http.Request>[];
    final repository = SupabaseSplitGroupRepository(
      SupabaseClient(
        'https://worst.case.supabase.co',
        'publishable-key',
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response('', 200, request: request);
        }),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );

    await repository.createGroup(
      'group',
      name: 'Roommates',
      people: const [
        GroupPerson(id: 'me', name: '', isMe: true),
        GroupPerson(id: 'anna', name: 'Anna'),
      ],
    );

    final [group, people, dropped] = requests;
    for (final write in [group, people]) {
      expect(write.method, 'POST');
      expect(write.headers['Prefer'], contains('resolution=merge-duplicates'));
    }
    expect(dropped.method, 'DELETE');
    expect(dropped.url.pathSegments.last, 'split_people');
    expect(dropped.url.queryParameters, {
      'group_id': 'eq.group',
      'id': 'not.in.(me,anna)',
    });
  });

  test('a group with nobody in it is left out', () async {
    final repository = SupabaseSplitGroupRepository(
      SupabaseClient(
        'https://worst.case.supabase.co',
        'publishable-key',
        httpClient: MockClient(
          (request) async => http.Response(
            request.url.pathSegments.last == 'split_groups'
                ? '[{"id":"group","name":"Roommates","settled_at":null}]'
                : '[]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          ),
        ),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );

    expect(await repository.loadGroups(), isEmpty);
  });
}
