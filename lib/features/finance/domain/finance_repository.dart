import 'finance_month.dart';

/// The owner's budget and transactions.
///
/// Screens depend on this interface, not on Supabase.
abstract interface class FinanceRepository {
  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<FinanceMonth> loadMonth(DateTime month);
}

class FinanceFailure implements Exception {
  const FinanceFailure(this.message);

  final String message;

  @override
  String toString() => 'FinanceFailure: $message';
}
