import 'finance_month.dart';
import 'finance_repository.dart';
import 'merchant_name.dart';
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

  /// Newest first.
  Future<List<KnownMerchant>> knownMerchants();

  /// Logs [payment] against [categoryId]. [guessed] says the category was a
  /// fallback, not where the user filed that place before. No note is
  /// written. False when it's already logged.
  Future<bool> add(
    WalletPayment payment, {
    required String categoryId,
    bool guessed = false,
  });
}

/// Why payments are still in the inbox after a run.
enum WalletWaiting { none, noBudget, offline }

/// What one [WalletImporter.run] logged, and what it left waiting.
class WalletImportResult {
  const WalletImportResult({
    this.byWallet = const {},
    this.waiting = 0,
    this.reason = WalletWaiting.none,
  });

  /// Entries added, per wallet.
  final Map<Wallet, int> byWallet;

  /// Payments left in the inbox, and why.
  final int waiting;
  final WalletWaiting reason;

  int get added => byWallet.values.fold(0, (a, b) => a + b);
}

/// Payments waiting longer than this are dropped, not logged, so a phone
/// that hasn't opened viOS in months doesn't backfill closed months.
const walletMaxAge = Duration(days: 60);

/// Logs what's in the [inbox] as transactions.
class WalletImporter {
  WalletImporter({
    required this.inbox,
    required this.payments,
    required this.finance,
    DateTime Function()? today,
  }) : _today = today ?? DateTime.now;

  final DateTime Function() _today;

  final WalletInbox inbox;
  final WalletPaymentRepository payments;
  final FinanceRepository finance;

  /// What it added. Anything it can't log yet (offline, no
  /// budget to file it under) stays in the inbox for next time.
  Future<WalletImportResult> run() async {
    final waiting = await inbox.pending();
    if (waiting.isEmpty) return const WalletImportResult();
    waiting.sort((a, b) => a.postedAt.compareTo(b.postedAt));

    final done = <String>[];
    final months = <DateTime, FinanceMonth>{};
    final added = <Wallet, int>{};
    List<KnownMerchant>? known;
    var offline = false;
    var noBudget = false;
    final now = _today();
    final oldest = DateTime(now.year, now.month, now.day - walletMaxAge.inDays);
    try {
      for (final n in waiting) {
        var payment = parseWalletNotification(n);
        if (payment == null) {
          done.add(n.id);
          continue;
        }
        if (payment.date.isBefore(oldest)) {
          done.add(n.id);
          continue;
        }
        final key = DateTime(payment.date.year, payment.date.month);
        final month = months[key] ??= await finance.loadMonth(key);
        final raw = payment.merchant;
        if (raw != null) {
          final cleaned = cleanMerchant(raw);
          known ??= await payments.knownMerchants();
          final name = matchKnownMerchant(cleaned, known) ?? cleaned;
          known.insert(0, (location: name, fromWallet: true));
          payment = payment.withMerchant(name);
        }
        final pick = await _categoryFor(payment, month, raw: raw);
        if (pick == null) {
          noBudget = true;
          continue;
        }
        final logged = await payments.add(
          payment,
          categoryId: pick.id,
          guessed: pick.guessed,
        );
        if (logged) added[payment.wallet] = (added[payment.wallet] ?? 0) + 1;
        done.add(n.id);
      }
    } on FinanceFailure {
      // Offline or signed out: what's left is tried on the next open.
      offline = true;
    } finally {
      if (done.isNotEmpty) await inbox.remove(done);
    }
    return WalletImportResult(
      byWallet: added,
      waiting: waiting.length - done.length,
      reason: offline
          ? WalletWaiting.offline
          : noBudget
          ? WalletWaiting.noBudget
          : WalletWaiting.none,
    );
  }

  /// Where the owner last filed this merchant, if that category is still in
  /// the month's plan. Otherwise the catch-all expense (the one with the
  /// misc icon), else the first expense. Null when the month has none.
  Future<({String id, bool guessed})?> _categoryFor(
    WalletPayment payment,
    FinanceMonth month, {
    String? raw,
  }) async {
    // Entries saved before names were cleaned are under the raw one.
    for (final merchant in {?payment.merchant, ?raw}) {
      final learned = await payments.categoryAt(merchant);
      if (learned != null && month.category(learned) != null) {
        return (id: learned, guessed: false);
      }
    }
    final expenses = month.expenses;
    final fallback =
        expenses.where((c) => c.icon == CategoryIcon.misc).firstOrNull?.id ??
        expenses.firstOrNull?.id;
    return fallback == null ? null : (id: fallback, guessed: true);
  }
}
