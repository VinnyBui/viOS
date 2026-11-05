// Dev-only harness: the real login screen against worst-case server replies.
//
//   flutter run -t dev/break_ui_login.dart
//
// The data enters where production data does: a fake HTTP client behind the
// real GoTrueClient and SupabaseAuthRepository. Never built into the APK.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/auth/presentation/login_screen.dart';

/// Each scenario is a realistic reply from Supabase Auth.
final _scenarios = <String, Future<http.Response> Function()>{
  'Demo': () async => _json(400, {
    'code': 'invalid_credentials',
    'error_code': 'invalid_credentials',
    'msg': 'Invalid login credentials',
  }),
  // Free-tier projects pause after a week idle; the gateway answers in HTML.
  'Paused': () async => http.Response(
    '<html><head><title>503 Service Temporarily Unavailable</title></head>'
    '<body><center><h1>503 Service Temporarily Unavailable</h1></center>'
    '<hr><center>nginx</center></body></html>',
    503,
  ),
  'Empty 404': () async => http.Response('', 404),
  'Rate limit': () async => _json(429, {
    'code': 'over_request_rate_limit',
    'error_code': 'over_request_rate_limit',
    'msg': 'Request rate limit reached',
  }),
  // A >72 character password, which GoTrue rejects with its own wording.
  'Long msg': () async => _json(422, {
    'code': 'validation_failed',
    'error_code': 'validation_failed',
    'msg':
        'Password cannot be longer than 72 characters. Passwords longer '
        'than 72 bytes are truncated by bcrypt and are therefore rejected '
        'to avoid unexpected behaviour when signing in on other clients.',
  }),
  'Offline': () async =>
      throw const SocketException('Failed host lookup: worst.case.supabase.co'),
  // Captive portal / dead Wi-Fi: the request never returns.
  'Hangs': () => Completer<http.Response>().future,
};

http.Response _json(int status, Map<String, Object> body) => http.Response(
  '{${body.entries.map((e) => '"${e.key}":"${e.value}"').join(',')}}',
  status,
  headers: {'content-type': 'application/json'},
);

final _scenario = ValueNotifier('Demo');

void main() {
  final client = MockClient((_) => _scenarios[_scenario.value]!());
  final auth = GoTrueClient(
    url: 'https://worst.case.supabase.co/auth/v1',
    httpClient: client,
    autoRefreshToken: false,
  );

  runApp(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(SupabaseAuthRepository(auth)),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.cobalt(),
        home: const LoginScreen(),
        builder: (context, child) => Stack(
          children: [
            child!,
            const Positioned(
              left: 0,
              right: 0,
              bottom: 4,
              child: Center(child: _Toggle()),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Plain dev chrome, deliberately outside the design under test.
class _Toggle extends StatelessWidget {
  const _Toggle();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _scenario,
      builder: (context, current, _) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color(0xFFDDDDDD),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (final name in _scenarios.keys)
              GestureDetector(
                onTap: () => _scenario.value = name,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: name == current ? Colors.white : null,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 11,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
