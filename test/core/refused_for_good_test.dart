import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vi_os/core/supabase/refused_for_good.dart';

void main() {
  bool refused(String? code) =>
      refusedForGood(PostgrestException(message: 'no', code: code));

  test('bad data, broken rules and row security are for good', () {
    for (final code in ['22003', '23503', '42501', '400', '404']) {
      expect(refused(code), isTrue, reason: code);
    }
  });

  test('a rejected token, a busy server or no code is worth another try', () {
    for (final code in ['401', '403', '408', '429', '503', 'PGRST301', null]) {
      expect(refused(code), isFalse, reason: '$code');
    }
  });
}
