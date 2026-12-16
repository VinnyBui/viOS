import 'finance_month.dart';
import 'finance_repository.dart';
import 'wallet_payment.dart';

/// Wallet notifications the phone has kept for the app.
abstract interface class WalletInbox {
  Future<List<WalletNotification>> pending();

  /// Forgets [ids] once they're logged, or known not to be purchases.
  Future<void> remove(List<String> ids);
}

/// The server side of logging wallet payments.
///
/// Throws [FinanceFailure] with a user-facing message on failure.
abstract interface class WalletPaymentRepository {
  /// The category of the latest entry at [merchant] (any case), so a place
  /// the owner has re-filed keeps going where they put it.
  Future<String?> categoryAt(String merchant);

  /// Logs [payment] against [categoryId]. False when it's already logged.
  Future<bool> add(WalletPayment payment, {required String categoryId});
}

/// Logs what's in the [inbox] as transactions.
class WalletImporter {
  WalletImporter({
    required this.inbox,
    required this.payments,
    required this.finance,
  });

  final WalletInbox inbox;
  final WalletPaymentRepository payments;
  final FinanceRepository finance;

  /// How many entries it added. Anything it can't log yet (offline, no
  /// budget to file it under) stays in the inbox for next time.
  Future<int> run() async {
    final waiting = await inbox.pending();
    if (waiting.isEmpty) return 0;
    waiting.sort((a, b) => a.postedAt.compareTo(b.postedAt));

    final done = <String>[];
    final months = <DateTime, FinanceMonth>{};
    var added = 0;
    try {
      for (final n in waiting) {
        final payment = parseWalletNotification(n);
        if (payment == null) {
          done.add(n.id);
          continue;
        }
        final key = DateTime(payment.date.year, payment.date.month);
        final month = months[key] ??= await finance.loadMonth(key);
        final categoryId = await _categoryFor(payment, month);
        if (categoryId == null) continue;
        if (await payments.add(payment, categoryId: categoryId)) added++;
        done.add(n.id);
      }
    } on FinanceFailure {
      // Offline or signed out: what's left is tried on the next open.
    } finally {
      if (done.isNotEmpty) await inbox.remove(done);
    }
    return added;
  }

  /// Where the owner last filed this merchant, if that category is still in
  /// the month's plan. Otherwise the catch-all expense (the one with the
  /// misc icon), else the first expense. Null when the month has none.
  Future<String?> _categoryFor(
    WalletPayment payment,
    FinanceMonth month,
  ) async {
    if (payment.merchant case final merchant?) {
      final learned = await payments.categoryAt(merchant);
      if (learned != null && month.category(learned) != null) return learned;
    }
    final expenses = month.expenses;
    return expenses.where((c) => c.icon == CategoryIcon.misc).firstOrNull?.id ??
        expenses.firstOrNull?.id;
  }
}
