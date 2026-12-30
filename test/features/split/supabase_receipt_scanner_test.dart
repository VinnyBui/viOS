import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vi_os/features/split/data/supabase_receipt_scanner.dart';
import 'package:vi_os/features/split/domain/receipt_scanner.dart';

SupabaseReceiptScanner _refusing(String code) => SupabaseReceiptScanner(
  SupabaseClient(
    'https://worst.case.supabase.co',
    'publishable-key',
    httpClient: MockClient(
      (request) async => http.Response(
        '{"error":"$code"}',
        429,
        headers: {'content-type': 'application/json'},
        request: request,
      ),
    ),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  ),
);

Matcher _failsWith(String message) =>
    throwsA(isA<ScanFailure>().having((f) => f.message, 'message', message));

void main() {
  test("the day's limit says when to scan again", () async {
    await expectLater(
      _refusing('daily_limit').scan(Uint8List(1)),
      _failsWith(
        "You've used today's 20 scans. Type the items in, or scan again "
        'tomorrow.',
      ),
    );
  });

  test('a busy reader says to wait', () async {
    await expectLater(
      _refusing('busy').scan(Uint8List(1)),
      _failsWith('Too many scans at once. Wait a minute, or type it in.'),
    );
  });
}
