import 'dart:async';

import 'package:vi_os/features/auth/domain/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.signedIn = false});

  bool signedIn;
  String email = 'alex.morgan@example.com';
  final _changes = StreamController<bool>.broadcast();

  /// Set to make the next [signIn] fail with this message.
  String? failWith;

  /// Completes [signIn]; replace to hold it in flight.
  Completer<void>? pending;

  final calls = <(String, String)>[];

  @override
  bool get isSignedIn => signedIn;

  @override
  String? get currentEmail => signedIn ? email : null;

  String? nickname;

  @override
  String? get displayName => signedIn ? nickname : null;

  @override
  Future<void> setDisplayName(String name) async {
    if (saveFailWith != null) throw AuthFailure(saveFailWith!);
    final trimmed = name.trim();
    nickname = trimmed.isEmpty ? null : trimmed;
  }

  HomeModule home = HomeModule.finance;

  /// Set to make the next save fail with this message.
  String? saveFailWith;

  @override
  HomeModule get homeModule => home;

  @override
  Future<void> setHomeModule(HomeModule module) async {
    if (saveFailWith != null) throw AuthFailure(saveFailWith!);
    home = module;
  }

  /// Defaults to done so tests that aren't about first run skip the flow.
  FirstRun first = FirstRun.done;

  @override
  FirstRun get firstRun => first;

  @override
  Future<void> setFirstRun(FirstRun step) async {
    if (saveFailWith != null) throw AuthFailure(saveFailWith!);
    first = step;
  }

  @override
  Stream<bool> get signedInChanges => _changes.stream;

  @override
  Future<void> signIn({required String email, required String password}) async {
    calls.add((email, password));
    await pending?.future;
    if (failWith != null) throw AuthFailure(failWith!);
    _set(true);
  }

  @override
  Future<void> signOut() async => _set(false);

  /// Sends an auth event without changing who is signed in.
  void emit(bool value) => _changes.add(value);

  void _set(bool value) {
    signedIn = value;
    _changes.add(value);
  }
}
