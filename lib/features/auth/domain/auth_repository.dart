/// Screens and the router depend on this interface, not on Supabase.
abstract interface class AuthRepository {
  bool get isSignedIn;

  String? get currentEmail;

  String? get displayName;

  /// Blank clears it. Throws [AuthFailure] with a user-facing message on
  /// failure.
  Future<void> setDisplayName(String name);

  HomeModule get homeModule;

  Future<void> setHomeModule(HomeModule module);

  /// [FirstRun.pending] when unset.
  FirstRun get firstRun;

  Future<void> setFirstRun(FirstRun step);

  Stream<bool> get signedInChanges;

  /// Throws [AuthFailure] with a user-facing message on failure.
  Future<void> signIn({required String email, required String password});

  Future<void> signOut();
}

/// Stored per account as its [name].
enum HomeModule {
  finance,
  fitness;

  static HomeModule fromName(Object? name) =>
      values.firstWhere((m) => m.name == name, orElse: () => finance);
}

/// Stored per account as its [name]; absent means [pending].
enum FirstRun {
  pending,
  budgetDone,
  done;

  static FirstRun fromName(Object? name) =>
      values.firstWhere((s) => s.name == name, orElse: () => pending);
}

/// What a failed save of an account setting says, wherever it shows.
const saveFailedMessage = "Couldn't save. Try again.";

class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => 'AuthFailure: $message';
}
