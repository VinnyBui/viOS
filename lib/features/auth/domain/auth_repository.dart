/// Sign-in state for the single app user.
///
/// Screens and the router depend on this interface, not on Supabase.
abstract interface class AuthRepository {
  bool get isSignedIn;

  /// The signed-in user's email, or null when signed out.
  String? get currentEmail;

  /// Emits whenever the signed-in state may have changed.
  Stream<bool> get signedInChanges;

  /// Throws [AuthFailure] with a user-facing message on failure.
  Future<void> signIn({required String email, required String password});

  Future<void> signOut();
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => 'AuthFailure: $message';
}
