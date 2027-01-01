import 'package:supabase_flutter/supabase_flutter.dart';

/// Postgres says no for good with a data exception (22), a constraint
/// violation (23) or a syntax or privilege error (42, which includes row
/// security); a 4xx from the gateway is the same, except a rejected sign-in
/// token, being told to slow down or that the request timed out.
bool refusedForGood(PostgrestException e) {
  final code = e.code ?? '';
  // Postgres codes are five characters; 429 from the gateway isn't one.
  if (code.length == 5 &&
      const ['22', '23', '42'].any((group) => code.startsWith(group))) {
    return true;
  }
  final status = int.tryParse(code);
  return status != null &&
      status >= 400 &&
      status < 500 &&
      status != 401 &&
      status != 403 &&
      status != 408 &&
      status != 429;
}
