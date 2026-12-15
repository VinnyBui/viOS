import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(ref.watch(supabaseClientProvider).auth),
);

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(
    this._auth, {
    this.timeout = const Duration(seconds: 15),
  });

  final GoTrueClient _auth;

  /// A request that never returns (dead Wi-Fi, captive portal) gives up
  /// after this, so the form doesn't stay locked on a spinner.
  final Duration timeout;

  static const _offline = 'No connection. Check your internet and try again.';
  static const _maxMessageLength = 160;

  @override
  bool get isSignedIn => _auth.currentSession != null;

  @override
  String? get currentEmail => _auth.currentUser?.email;

  @override
  Stream<bool> get signedInChanges =>
      _auth.onAuthStateChange.map((state) => state.session != null);

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _auth
          .signInWithPassword(email: email, password: password)
          .timeout(timeout);
    } on TimeoutException {
      throw const AuthFailure("Supabase didn't respond. Try again.");
    } on AuthRetryableFetchException catch (e) {
      // No status code means the request never reached Supabase.
      throw AuthFailure(
        e.statusCode == null
            ? _offline
            : "Supabase isn't responding. If the project is paused, "
                  'restore it in the dashboard.',
      );
    } on AuthException catch (e) {
      throw AuthFailure(_messageFor(e));
    } on SocketException {
      throw const AuthFailure(_offline);
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  static String _messageFor(AuthException e) {
    if (e is AuthUnknownException) {
      final status = e.statusCode == null ? '' : ' (${e.statusCode})';
      return 'Sign-in failed$status. Try again.';
    }
    return switch (e.code) {
      'invalid_credentials' => 'Wrong email or password.',
      'email_not_confirmed' => "This email hasn't been confirmed yet.",
      'over_request_rate_limit' || 'over_email_send_rate_limit' =>
        'Too many attempts. Wait a minute and try again.',
      _ => _cap(e.message),
    };
  }

  /// Server wording is shown as-is, but never as a wall of text.
  static String _cap(String message) => message.length <= _maxMessageLength
      ? message
      : '${message.substring(0, _maxMessageLength - 1).trimRight()}…';
}
