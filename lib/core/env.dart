/// Compile-time config, supplied via `--dart-define-from-file=env/dev.json`.
///
/// Only the Supabase publishable (formerly "anon") key belongs here.
/// Never the secret / service role key.
abstract final class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
