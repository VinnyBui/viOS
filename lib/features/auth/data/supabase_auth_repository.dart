import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(ref.watch(supabaseClientProvider).auth),
);

/// Calls [onChange] when someone signs in or out, but not on other auth
/// events such as a saved metadata update, which would reset a pick made
/// while another save is still running.
StreamSubscription<bool> _onSignInOrOut(
  AuthRepository auth,
  void Function() onChange,
) {
  var signedIn = auth.isSignedIn;
  return auth.signedInChanges.listen((now) {
    if (now == signedIn) return;
    signedIn = now;
    onChange();
  });
}

/// The signed-in user's nickname. Screens watch this and call [save], so a
/// new name shows everywhere at once.
final displayNameProvider = NotifierProvider<DisplayNameNotifier, String?>(
  DisplayNameNotifier.new,
);

class DisplayNameNotifier extends Notifier<String?> {
  @override
  String? build() {
    final auth = ref.watch(authRepositoryProvider);
    // Another account on this phone brings its own name.
    final sub = _onSignInOrOut(auth, () => state = auth.displayName);
    ref.onDispose(sub.cancel);
    return auth.displayName;
  }

  /// Throws [AuthFailure] with a user-facing message on failure.
  Future<void> save(String name) async {
    final auth = ref.read(authRepositoryProvider);
    await auth.setDisplayName(name);
    state = auth.displayName;
  }
}

/// Which module the app opens on. [save] shows the new choice at once and
/// puts the old one back if the save fails.
final homeModuleProvider = NotifierProvider<HomeModuleNotifier, HomeModule>(
  HomeModuleNotifier.new,
);

class HomeModuleNotifier extends Notifier<HomeModule> {
  @override
  HomeModule build() {
    final auth = ref.watch(authRepositoryProvider);
    final sub = _onSignInOrOut(auth, () => state = auth.homeModule);
    ref.onDispose(sub.cancel);
    return auth.homeModule;
  }

  /// Throws [AuthFailure] with a user-facing message on failure.
  Future<void> save(HomeModule module) async {
    final previous = state;
    state = module;
    try {
      await ref.read(authRepositoryProvider).setHomeModule(module);
    } on AuthFailure {
      // A newer pick made while this one was saving wins.
      if (state == module) state = previous;
      rethrow;
    }
  }
}

/// How far the first-run flow got. [save] shows the new step at once and
/// puts the old one back if the save fails.
final firstRunProvider = NotifierProvider<FirstRunNotifier, FirstRun>(
  FirstRunNotifier.new,
);

class FirstRunNotifier extends Notifier<FirstRun> {
  @override
  FirstRun build() {
    final auth = ref.watch(authRepositoryProvider);
    final sub = _onSignInOrOut(auth, () => state = auth.firstRun);
    ref.onDispose(sub.cancel);
    return auth.firstRun;
  }

  /// Throws [AuthFailure] with a user-facing message on failure.
  Future<void> save(FirstRun step) async {
    final previous = state;
    state = step;
    try {
      await ref.read(authRepositoryProvider).setFirstRun(step);
    } on AuthFailure {
      if (state == step) state = previous;
      rethrow;
    }
  }
}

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

  /// Kept in the account's user metadata, so it follows the user to any
  /// phone and needs no table of its own.
  static const _displayNameKey = 'display_name';

  @override
  String? get displayName {
    final name = _auth.currentUser?.userMetadata?[_displayNameKey];
    return name is String && name.trim().isNotEmpty ? name.trim() : null;
  }

  @override
  Future<void> setDisplayName(String name) {
    final trimmed = name.trim();
    return _updateMetadata({_displayNameKey: trimmed.isEmpty ? null : trimmed});
  }

  static const _homeModuleKey = 'home_module';

  @override
  HomeModule get homeModule =>
      HomeModule.fromName(_auth.currentUser?.userMetadata?[_homeModuleKey]);

  @override
  Future<void> setHomeModule(HomeModule module) =>
      _updateMetadata({_homeModuleKey: module.name});

  static const _firstRunKey = 'first_run';

  @override
  FirstRun get firstRun =>
      FirstRun.fromName(_auth.currentUser?.userMetadata?[_firstRunKey]);

  @override
  Future<void> setFirstRun(FirstRun step) =>
      _updateMetadata({_firstRunKey: step.name});

  Future<void> _updateMetadata(Map<String, Object?> data) async {
    try {
      await _auth.updateUser(UserAttributes(data: data)).timeout(timeout);
    } on TimeoutException {
      throw const AuthFailure("Supabase didn't respond. Try again.");
    } on AuthRetryableFetchException catch (e) {
      throw AuthFailure(e.statusCode == null ? _offline : saveFailedMessage);
    } on AuthException {
      throw const AuthFailure(saveFailedMessage);
    } on SocketException {
      throw const AuthFailure(_offline);
    }
  }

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
