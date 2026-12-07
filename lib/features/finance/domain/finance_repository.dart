import 'budget_plan.dart';
import 'finance_month.dart';

/// The owner's budget and transactions.
///
/// Screens depend on this interface, not on Supabase.
abstract interface class FinanceRepository {
  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<FinanceMonth> loadMonth(DateTime month);

  /// The earliest month with a budget or a transaction; null when there's
  /// neither. Throws [FinanceFailure] with a user-facing message on failure.
  Future<DateTime?> firstDataMonth();

  /// Logs [amountCents] (always positive) against [categoryId] on the day
  /// of [date]. Throws [FinanceFailure] with a user-facing message on failure.
  Future<void> addTransaction({
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
    String? location,
  });

  /// Replaces what was logged as [transaction]'s id with [transaction].
  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<void> updateTransaction(Transaction transaction);

  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<void> deleteTransaction(String id);

  /// Puts back a deleted [transaction] as it was, id and all, for Undo.
  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<void> restoreTransaction(Transaction transaction);

  /// The plan as it stands for [month]. Throws [FinanceFailure] with a
  /// user-facing message on failure.
  Future<BudgetPlan> loadPlan(DateTime month);

  /// Saves [edits] from [month] on; earlier months keep what they had. A
  /// past [month] changes on its own: later months keep theirs too.
  /// All or nothing. Throws [FinanceFailure] with a user-facing message on
  /// failure.
  Future<void> savePlan(DateTime month, List<PlanEdit> edits);
}

class FinanceFailure implements Exception {
  const FinanceFailure(this.message);

  final String message;

  @override
  String toString() => 'FinanceFailure: $message';
}
