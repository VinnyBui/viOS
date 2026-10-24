import 'finance_month.dart';

/// The owner's budget and transactions.
///
/// Screens depend on this interface, not on Supabase.
abstract interface class FinanceRepository {
  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<FinanceMonth> loadMonth(DateTime month);

  /// Logs [amountCents] (always positive) against [categoryId] on the day
  /// of [date]. Throws [FinanceFailure] with a user-facing message on failure.
  Future<void> addTransaction({
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
  });
}

class FinanceFailure implements Exception {
  const FinanceFailure(this.message);

  final String message;

  @override
  String toString() => 'FinanceFailure: $message';
}
