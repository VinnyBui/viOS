import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/auth/domain/auth_repository.dart';

/// Real GoTrueClient and repository; only the server's reply is faked.
Future<String> _failureFor(Future<http.Response> Function() reply) async {
  final repo = SupabaseAuthRepository(
    GoTrueClient(
      url: 'https://worst.case.supabase.co/auth/v1',
      httpClient: MockClient((_) => reply()),
      autoRefreshToken: false,
    ),
    timeout: const Duration(milliseconds: 50),
  );
  try {
    await repo.signIn(email: 'me@example.com', password: 'pw');
  } on AuthFailure catch (e) {
    return e.message;
  }
  fail('signIn should have thrown');
}

http.Response _json(int status, String body) =>
    http.Response(body, status, headers: {'content-type': 'application/json'});

void main() {
  test('wrong password', () async {
    expect(
      await _failureFor(
        () async => _json(
          400,
          '{"code":"invalid_credentials","error_code":"invalid_credentials",'
          '"msg":"Invalid login credentials"}',
        ),
      ),
      'Wrong email or password.',
    );
  });

  test('paused project (5xx HTML) is not reported as offline', () async {
    final message = await _failureFor(
      () async => http.Response('<html><h1>503</h1></html>', 503),
    );
    expect(message, contains('paused'));
    expect(message, isNot(contains('<')));
  });

  test('offline', () async {
    expect(
      await _failureFor(() async => throw const SocketException('lookup')),
      startsWith('No connection'),
    );
  });

  test('a request that never returns times out', () async {
    expect(
      await _failureFor(() => Completer<http.Response>().future),
      "Supabase didn't respond. Try again.",
    );
  });

  test('unknown errors never show developer text', () async {
    expect(
      await _failureFor(() async => http.Response('', 404)),
      'Sign-in failed (404). Try again.',
    );
  });

  test('long server messages are capped', () async {
    final message = await _failureFor(
      () async => _json(
        422,
        '{"code":"validation_failed","error_code":"validation_failed",'
        '"msg":"${'Password cannot be longer than 72 characters. ' * 6}"}',
      ),
    );
    expect(message.length, lessThanOrEqualTo(160));
    expect(message, endsWith('…'));
  });

  group('saving profile settings', () {
    // A signed-in client whose user-update calls hit [onPut].
    Future<SupabaseAuthRepository> signedIn(
      Future<http.Response> Function(http.Request) onPut,
    ) async {
      final auth = GoTrueClient(
        url: 'https://worst.case.supabase.co/auth/v1',
        httpClient: MockClient((r) => onPut(r)),
        autoRefreshToken: false,
      );
      String seg(Map<String, Object?> m) =>
          base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
      final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      final jwt =
          '${seg({'alg': 'HS256', 'typ': 'JWT'})}.'
          '${seg({'sub': 'u1', 'exp': exp})}.sig';
      await auth.recoverSession(
        jsonEncode({
          'access_token': jwt,
          'refresh_token': 'r',
          'token_type': 'bearer',
          'expires_in': 3600,
          'expires_at': exp,
          'user': {
            'id': 'u1',
            'aud': 'authenticated',
            'email': 'me@example.com',
            'app_metadata': <String, Object?>{},
            'user_metadata': <String, Object?>{},
            'created_at': '2026-01-01T00:00:00Z',
          },
        }),
      );
      return SupabaseAuthRepository(
        auth,
        timeout: const Duration(milliseconds: 50),
      );
    }

    http.Response ok(http.Request r) {
      final data = (jsonDecode(r.body) as Map)['data'] as Map;
      return _json(
        200,
        jsonEncode({
          'id': 'u1',
          'aud': 'authenticated',
          'email': 'me@example.com',
          'app_metadata': <String, Object?>{},
          'user_metadata': data,
          'created_at': '2026-01-01T00:00:00Z',
        }),
      );
    }

    test('the nickname goes out as user data', () async {
      Map<String, dynamic>? sent;
      final repo = await signedIn((r) async {
        sent = jsonDecode(r.body) as Map<String, dynamic>;
        return ok(r);
      });
      await repo.setDisplayName('  Alex ');
      expect(sent!['data'], {'display_name': 'Alex'});
      expect(repo.displayName, 'Alex');
    });

    test('the home module goes out as user data', () async {
      Map<String, dynamic>? sent;
      final repo = await signedIn((r) async {
        sent = jsonDecode(r.body) as Map<String, dynamic>;
        return ok(r);
      });
      await repo.setHomeModule(HomeModule.fitness);
      expect(sent!['data'], {'home_module': 'fitness'});
      expect(repo.homeModule, HomeModule.fitness);
    });

    test(
      'first run is pending until set, then goes out as user data',
      () async {
        Map<String, dynamic>? sent;
        final repo = await signedIn((r) async {
          sent = jsonDecode(r.body) as Map<String, dynamic>;
          return ok(r);
        });
        expect(repo.firstRun, FirstRun.pending);
        await repo.setFirstRun(FirstRun.budgetDone);
        expect(sent!['data'], {'first_run': 'budgetDone'});
        expect(repo.firstRun, FirstRun.budgetDone);
      },
    );

    test('an unknown first_run value reads as pending', () {
      expect(FirstRun.fromName('nonsense'), FirstRun.pending);
      expect(FirstRun.fromName(null), FirstRun.pending);
      expect(FirstRun.fromName('done'), FirstRun.done);
    });

    Future<String> failure(Future<http.Response> Function() reply) async {
      final repo = await signedIn((_) => reply());
      try {
        await repo.setHomeModule(HomeModule.fitness);
      } on AuthFailure catch (e) {
        return e.message;
      }
      fail('should have thrown');
    }

    test('offline says so', () async {
      expect(
        await failure(() async => throw const SocketException('lookup')),
        startsWith('No connection'),
      );
    });

    test('a 5xx gets fixed copy, never server text', () async {
      expect(
        await failure(() async => http.Response('<html>503</html>', 503)),
        "Couldn't save. Try again.",
      );
    });

    test('a rejected update gets fixed copy', () async {
      expect(
        await failure(
          () async => _json(422, '{"code":"validation_failed","msg":"bad"}'),
        ),
        "Couldn't save. Try again.",
      );
    });
  });
}
