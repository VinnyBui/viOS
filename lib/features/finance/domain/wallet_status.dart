import 'wallet_import.dart';

/// What the Wallet payments screen reports, kept on this phone only.
class WalletStatus {
  const WalletStatus({
    this.lastAddedAt,
    this.todayDate,
    this.todayCount = 0,
    this.waiting = 0,
    this.reason = WalletWaiting.none,
    this.accessWasOn = false,
  });

  final DateTime? lastAddedAt;

  /// The day [todayCount] was counted for.
  final DateTime? todayDate;
  final int todayCount;
  final int waiting;
  final WalletWaiting reason;

  /// Notification access was on the last time it was checked, so turning it
  /// off in Android can be told apart from never having turned it on.
  final bool accessWasOn;

  /// Entries added on [now]'s day.
  int addedOn(DateTime now) {
    final d = todayDate;
    return d != null &&
            d.year == now.year &&
            d.month == now.month &&
            d.day == now.day
        ? todayCount
        : 0;
  }

  WalletStatus copyWith({bool? accessWasOn}) => WalletStatus(
    lastAddedAt: lastAddedAt,
    todayDate: todayDate,
    todayCount: todayCount,
    waiting: waiting,
    reason: reason,
    accessWasOn: accessWasOn ?? this.accessWasOn,
  );

  /// The status after a run that finished at [now].
  WalletStatus after(WalletImportResult result, DateTime now) {
    final added = result.added;
    return WalletStatus(
      lastAddedAt: added > 0 ? now : lastAddedAt,
      todayDate: added > 0 ? DateTime(now.year, now.month, now.day) : todayDate,
      todayCount: added > 0 ? addedOn(now) + added : todayCount,
      waiting: result.waiting,
      reason: result.waiting > 0 ? result.reason : WalletWaiting.none,
      accessWasOn: accessWasOn,
    );
  }
}

abstract interface class WalletStatusStore {
  Future<WalletStatus> read();
  Future<void> save(WalletStatus status);
}

/// Android's notification access for viOS.
abstract interface class WalletAccess {
  Future<bool> hasAccess();
  Future<void> openAccessSettings();
}

/// How the Wallet payments screen sees this phone.
enum WalletAccessState { on, off, unavailable }
