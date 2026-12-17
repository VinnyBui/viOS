/// Sign-in state for the single app user.
///
/// Screens and the router depend on this interface, not on Supabase.
abstract interface class AuthRepository {
  bool get isSignedIn;

  /// The signed-in user's email, or null when signed out.
  String? get currentEmail;

  /// The nickname the user chose, or null when they haven't set one.
  String? get displayName;

  /// Saves the nickname on the account. Blank clears it.
  /// Throws [AuthFailure] with a user-facing message on failure.
  Future<void> setDisplayName(String name);

  /// The module the app opens on. Defaults to Finance when unset.
  HomeModule get homeModule;

  /// Saves which module the app opens on, on the account.
  /// Throws [AuthFailure] with a user-facing message on failure.
  Future<void> setHomeModule(HomeModule module);

  /// How far the first-run flow got. [FirstRun.pending] when unset.
  FirstRun get firstRun;

  /// Saves how far the first-run flow got, on the account.
  /// Throws [AuthFailure] with a user-facing message on failure.
  Future<void> setFirstRun(FirstRun step);

  /// Emits whenever the signed-in state may have changed.
  Stream<bool> get signedInChanges;

  /// Throws [AuthFailure] with a user-facing message on failure.
  Future<void> signIn({required String email, required String password});

  Future<void> signOut();
}

/// Which module the app opens on. Stored per account as its [name].
enum HomeModule {
  finance,
  fitness;

  static HomeModule fromName(Object? name) =>
      values.firstWhere((m) => m.name == name, orElse: () => finance);
}

/// How far a new account got through the first-run flow. Stored per account
/// as its [name]; absent means [pending].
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
