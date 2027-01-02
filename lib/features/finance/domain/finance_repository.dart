import 'analytics.dart';
import 'budget_plan.dart';
import 'finance_month.dart';

/// Every method throws [FinanceFailure] with a user-facing message on failure.
abstract interface class FinanceRepository {
  Future<FinanceMonth> loadMonth(DateTime month);

  /// The earliest month with a budget or a transaction; null when there's
  /// neither.
  Future<DateTime?> firstDataMonth();

  /// Every entry from [from] through [today], with their categories (removed
  /// ones too), and whether anything was logged before [from]. Without [from],
  /// it starts with the month five before [today]'s.
  Future<SpendingHistory> loadHistory(DateTime today, {DateTime? from});

  /// Logs [amountCents] (always positive) against [categoryId] on the day
  /// of [date]. [items] and [splitBillId] come from the split it was logged
  /// from. With [everyMonth], it also starts repeating. All or nothing.
  ///
  /// [id] is made on the phone. Calling again with it, after a failure that
  /// may still have saved, leaves one entry with the latest values.
  /// [savedAt] is when the user saved it; null takes the server's clock.
  Future<void> addTransaction({
    required String id,
    required String categoryId,
    required int amountCents,
    required DateTime date,
    String note = '',
    String? location,
    bool everyMonth = false,
    List<ReceiptLine> items = const [],
    String? splitBillId,
    DateTime? savedAt,
  });

  /// Replaces what was logged as [transaction]'s id with [transaction]. With
  /// [from], only what differs between the two is written, so a copy that is
  /// behind can't undo a newer value.
  Future<void> updateTransaction(Transaction transaction, {Transaction? from});

  Future<void> deleteTransaction(String id);

  /// Puts back a deleted [transaction] as it was, id, items, bill link and
  /// all, for Undo.
  Future<void> restoreTransaction(Transaction transaction);

  /// Turns "every month" on for the entry and returns the repeat's id. A
  /// stopped repeat starts again with this entry's values.
  Future<String> startRepeating(String transactionId);

  /// Stops it showing as due; logged entries keep their link.
  Future<void> stopRepeating(String repeatingId);

  /// Undo of [stopRepeating]: the repeat comes back as it was.
  Future<void> resumeRepeating(String repeatingId);

  /// Logs [repeat] on the day of [date] and returns the entry; null when that
  /// month already has one. [title] names it in the failure message.
  Future<Transaction?> logRepeat(
    RepeatingEntry repeat,
    DateTime date, {
    required String title,
  });

  /// The latest dated entry linked to the repeat, or null when none is left.
  Future<Transaction?> newestRepeatLog(String repeatingId);

  /// The repeat the entry is linked to; null when it has none or isn't there.
  Future<String?> repeatOf(String transactionId);

  Future<BudgetPlan> loadPlan(DateTime month);

  /// Saves [edits] from [month] on; earlier months keep what they had. A
  /// past [month] changes on its own: later months keep theirs too.
  /// All or nothing.
  Future<void> savePlan(DateTime month, List<PlanEdit> edits);
}

class FinanceFailure implements Exception {
  const FinanceFailure(
    this.message, {
    this.offline = false,
    this.permanent = false,
  });

  final String message;

  /// The server couldn't be reached.
  final bool offline;

  /// The server refused it for good: the same request will fail again.
  final bool permanent;

  @override
  String toString() => 'FinanceFailure: $message';
}

/// [onto] with whatever differs between [from] and [to].
Transaction withChanges(Transaction onto, Transaction from, Transaction to) =>
    onto.copyWith(
      categoryId: to.categoryId == from.categoryId ? null : to.categoryId,
      amountCents: to.amountCents == from.amountCents ? null : to.amountCents,
      date: to.date == from.date ? null : to.date,
      note: to.note == from.note ? null : to.note,
      location: to.location == from.location ? null : () => to.location,
    );
