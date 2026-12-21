import 'analytics.dart';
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

  /// Every entry of [today]'s month and the five before, with their
  /// categories (removed ones too), and whether anything was logged earlier.
  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<SpendingHistory> loadHistory(DateTime today);

  /// Logs [amountCents] (always positive) against [categoryId] on the day
  /// of [date]. [items] and [splitBillId] come from the split it was logged
  /// from. With [everyMonth], it also starts repeating. All or nothing.
  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<void> addTransaction({
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
    String? location,
    bool everyMonth = false,
    List<ReceiptLine> items = const [],
    String? splitBillId,
  });

  /// Replaces what was logged as [transaction]'s id with [transaction].
  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<void> updateTransaction(Transaction transaction);

  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<void> deleteTransaction(String id);

  /// Puts back a deleted [transaction] as it was, id, items, bill link and
  /// all, for Undo.
  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<void> restoreTransaction(Transaction transaction);

  /// Turns "every month" on for the entry and returns the repeat's id. A
  /// stopped repeat starts again with this entry's values. Throws
  /// [FinanceFailure] with a user-facing message on failure.
  Future<String> startRepeating(String transactionId);

  /// Stops it showing as due; logged entries keep their link. Throws
  /// [FinanceFailure] with a user-facing message on failure.
  Future<void> stopRepeating(String repeatingId);

  /// Undo of [stopRepeating]: the repeat comes back as it was. Throws
  /// [FinanceFailure] with a user-facing message on failure.
  Future<void> resumeRepeating(String repeatingId);

  /// Logs [repeat] on the day of [date] and returns the entry; null when that
  /// month already has one. [title] names it in the failure message. Throws
  /// [FinanceFailure] with a user-facing message on failure.
  Future<Transaction?> logRepeat(
    RepeatingEntry repeat,
    DateTime date, {
    required String title,
  });

  /// The latest dated entry linked to the repeat, or null when none is left.
  /// Throws [FinanceFailure] with a user-facing message on failure.
  Future<Transaction?> newestRepeatLog(String repeatingId);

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
