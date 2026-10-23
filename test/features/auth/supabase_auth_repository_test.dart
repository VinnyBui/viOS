import 'dart:async';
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
}
