import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../onboarding/data/onboarding_providers.dart';
import '../domain/finance_repository.dart';
import '../domain/merchant_name.dart';
import '../domain/wallet_import.dart';
import '../domain/wallet_payment.dart';
import '../domain/wallet_status.dart';
import 'finance_providers.dart';

const _channel = MethodChannel('vios/wallet');

/// What WalletNotificationListener (Android) has kept since the last open.
class ChannelWalletInbox implements WalletInbox {
  const ChannelWalletInbox();

  @override
  Future<List<WalletNotification>> pending() async {
    if (!Platform.isAndroid) return const [];
    final raw = await _channel.invokeListMethod<String>('pending') ?? const [];
    return [for (final json in raw) ?_decode(json)];
  }

  @override
  Future<void> remove(List<String> ids) async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('remove', {'ids': ids});
  }

  static WalletNotification? _decode(String json) {
    try {
      return WalletNotification.fromJson(
        (jsonDecode(json) as Map).cast<String, Object?>(),
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}

/// Notification access, asked of the Android side.
class ChannelWalletAccess implements WalletAccess {
  const ChannelWalletAccess();

  @override
  Future<bool> hasAccess() async {
    if (!Platform.isAndroid) throw MissingPluginException();
    return await _channel.invokeMethod<bool>('hasAccess') ?? false;
  }

  @override
  Future<void> openAccessSettings() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('openAccessSettings');
  }
}

/// [WalletStatus] in the phone's own preferences. Never synced. Read fresh
/// each time, since the background run writes it from another engine.
class PrefsWalletStatusStore implements WalletStatusStore {
  const PrefsWalletStatusStore();

  static const _last = 'wallet.lastAddedAt';
  static const _day = 'wallet.todayDate';
  static const _count = 'wallet.todayCount';
  static const _waiting = 'wallet.waiting';
  static const _reason = 'wallet.waitingReason';
  static const _was = 'wallet.accessWasOn';

  @override
  Future<WalletStatus> read() async {
    if (!Platform.isAndroid) return const WalletStatus();
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    DateTime? time(String key) => DateTime.tryParse(prefs.getString(key) ?? '');
    final reason = prefs.getString(_reason);
    return WalletStatus(
      lastAddedAt: time(_last),
      todayDate: time(_day),
      todayCount: prefs.getInt(_count) ?? 0,
      waiting: prefs.getInt(_waiting) ?? 0,
      reason: WalletWaiting.values.firstWhere(
        (r) => r.name == reason,
        orElse: () => WalletWaiting.none,
      ),
      accessWasOn: prefs.getBool(_was) ?? false,
    );
  }

  @override
  Future<void> save(WalletStatus status) async {
    if (!Platform.isAndroid) return;
    final prefs = await SharedPreferences.getInstance();
    Future<void> time(String key, DateTime? v) => v == null
        ? prefs.remove(key)
        : prefs.setString(key, v.toIso8601String());
    await time(_last, status.lastAddedAt);
    await time(_day, status.todayDate);
    await prefs.setInt(_count, status.todayCount);
    await prefs.setInt(_waiting, status.waiting);
    await prefs.setString(_reason, status.reason.name);
    await prefs.setBool(_was, status.accessWasOn);
  }
}

/// Saves what a run did. Never throws: the status line is a convenience.
Future<void> recordWalletRun(
  WalletStatusStore store,
  WalletImportResult result, {
  DateTime? now,
}) async {
  try {
    final status = await store.read();
    await store.save(status.after(result, now ?? DateTime.now()));
  } on Object {
    // Nothing to show it on this build.
  }
}

/// Tells the phone whether someone is signed in. While nobody is, the
/// listener keeps nothing, and signing out empties what it had.
Future<void> setWalletSignedIn(bool signedIn) async {
  if (!Platform.isAndroid) return;
  try {
    await _channel.invokeMethod<void>('setSignedIn', {'signedIn': signedIn});
  } on PlatformException {
    // No listener on this build.
  } on MissingPluginException {
    // Same.
  }
}

class SupabaseWalletPaymentRepository implements WalletPaymentRepository {
  SupabaseWalletPaymentRepository(
    this._client, {
    this.timeout = const Duration(seconds: 15),
  });

  final SupabaseClient _client;
  final Duration timeout;

  @override
  Future<String?> categoryAt(String merchant) async {
    // ilike with the wildcards escaped is a case-insensitive equals.
    final pattern = merchant.replaceAllMapped(
      RegExp(r'[\\%_]'),
      (m) => '\\${m[0]}',
    );
    final rows = await _guard(
      () => _client
          .from('transactions')
          .select('category_id')
          .ilike('location', pattern)
          .order('occurred_on', ascending: false)
          .order('created_at', ascending: false)
          .limit(1),
    );
    return rows.firstOrNull?['category_id'] as String?;
  }

  @override
  Future<List<KnownMerchant>> knownMerchants() async {
    final rows = await _guard(
      () => _client
          .from('transactions')
          .select('location, wallet_key')
          .not('location', 'is', null)
          .neq('location', '')
          .order('occurred_on', ascending: false)
          .order('created_at', ascending: false)
          .limit(1000),
    );
    return [
      for (final row in rows)
        (
          location: row['location'] as String,
          fromWallet: row['wallet_key'] != null,
        ),
    ];
  }

  @override
  Future<bool> add(
    WalletPayment payment, {
    required String categoryId,
    bool guessed = false,
  }) async {
    try {
      await _guard(
        () => _client.from('transactions').insert({
          'category_id': categoryId,
          'amount_cents': payment.amountCents,
          'occurred_on': _date(payment.date),
          'location': payment.merchant,
          'wallet_key': payment.key,
          'category_guessed': guessed,
        }),
      );
      return true;
    } on _Duplicate {
      return false;
    }
  }

  Future<T> _guard<T>(Future<T> Function() call) async {
    const failed = FinanceFailure("Couldn't add wallet payments. Try again.");
    try {
      return await call().timeout(timeout);
    } on PostgrestException catch (e) {
      // unique (user_id, wallet_key): this payment is already logged.
      if (e.code == '23505') throw const _Duplicate();
      throw failed;
    } on TimeoutException {
      throw failed;
    } on SocketException {
      throw failed;
    } on AuthException {
      throw failed;
    } on TypeError {
      throw failed;
    }
  }

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

class _Duplicate implements Exception {
  const _Duplicate();
}

final walletInboxProvider = Provider<WalletInbox>(
  (ref) => const ChannelWalletInbox(),
);

final walletPaymentRepositoryProvider = Provider<WalletPaymentRepository>(
  (ref) => SupabaseWalletPaymentRepository(ref.watch(supabaseClientProvider)),
);

final walletImporterProvider = Provider<WalletImporter>(
  (ref) => WalletImporter(
    inbox: ref.watch(walletInboxProvider),
    payments: ref.watch(walletPaymentRepositoryProvider),
    finance: ref.watch(financeRepositoryProvider),
  ),
);

final walletAccessChannelProvider = Provider<WalletAccess>(
  (ref) => const ChannelWalletAccess(),
);

final walletStatusStoreProvider = Provider<WalletStatusStore>(
  (ref) => const PrefsWalletStatusStore(),
);

/// What the Wallet payments screen shows: payments added and waiting.
final walletStatusProvider = FutureProvider<WalletStatus>((ref) async {
  try {
    return await ref.watch(walletStatusStoreProvider).read();
  } on Object {
    return const WalletStatus();
  }
});

/// Whether notification access is on. A platform error means this phone
/// can't do it.
final walletAccessProvider = FutureProvider<WalletAccessState>((ref) async {
  try {
    final on = await ref.watch(walletAccessChannelProvider).hasAccess();
    return on ? WalletAccessState.on : WalletAccessState.off;
  } on PlatformException {
    return WalletAccessState.unavailable;
  } on MissingPluginException {
    return WalletAccessState.unavailable;
  }
});

/// Something Home tells the user once: entries just added, or access that
/// was on and now isn't.
sealed class WalletNotice {
  const WalletNotice();
}

final class WalletAdded extends WalletNotice {
  const WalletAdded(this.result);
  final WalletImportResult result;
}

final class WalletTurnedOff extends WalletNotice {
  const WalletTurnedOff();
}

final walletNoticeProvider =
    NotifierProvider<WalletNoticeChoice, WalletNotice?>(WalletNoticeChoice.new);

class WalletNoticeChoice extends Notifier<WalletNotice?> {
  @override
  WalletNotice? build() => null;

  void tell(WalletNotice notice) => state = notice;
  void clear() => state = null;
}

/// Logs waiting wallet payments when Finance opens and each time the app
/// comes back to the front, then refreshes the months on screen. Coming back
/// on a new day also moves today on.
class WalletSync extends ConsumerStatefulWidget {
  const WalletSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WalletSync> createState() => _WalletSyncState();
}

class _WalletSyncState extends ConsumerState<WalletSync> {
  late final AppLifecycleListener _lifecycle;
  bool _running = false;

  // A payment kept while a sync was running; that sync may have read the
  // inbox before it arrived, so go round once more.
  bool _again = false;
  bool _againRefresh = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _resumed);
    // The listener says so when it keeps a payment or a background run
    // finishes; the background run may have logged entries already.
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'inboxChanged') await _sync(refresh: true);
    });
    _sync();
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    _lifecycle.dispose();
    super.dispose();
  }

  void _resumed() {
    // Left open overnight. The month shown only moves if this month did.
    if (!DateUtils.isSameDay(ref.read(todayProvider), DateTime.now())) {
      ref.invalidate(todayProvider);
    }
    _sync();
  }

  Future<void> _sync({bool refresh = false}) async {
    // The first-run tour shows sample data: nothing may import into it.
    if (ref.read(tourActiveProvider)) return;
    if (_running) {
      _again = true;
      _againRefresh |= refresh;
      return;
    }
    _running = true;
    try {
      await _checkAccess();
      // Checked first so nothing touches Supabase on an open with nothing
      // waiting (and tests, which have no client, never do).
      if ((await ref.read(walletInboxProvider).pending()).isEmpty) {
        if (refresh && mounted) _refresh();
        return;
      }
      if (!mounted) return;
      final result = await ref.read(walletImporterProvider).run();
      await recordWalletRun(ref.read(walletStatusStoreProvider), result);
      if (!mounted) return;
      if (result.added > 0) {
        ref.read(walletNoticeProvider.notifier).tell(WalletAdded(result));
      }
      if ((result.added > 0 || refresh) && mounted) _refresh();
    } on PlatformException {
      // No listener on this build (tests, a non-Android device).
    } on MissingPluginException {
      // Same.
    } on Object {
      // A bad status read or the like: the payments wait for the next sync.
    } finally {
      _running = false;
      if (_again && mounted) {
        final again = _againRefresh;
        _again = false;
        _againRefresh = false;
        unawaited(_sync(refresh: again));
      }
    }
  }

  /// Remembers that access is on, and says once if it has gone off.
  Future<void> _checkAccess() async {
    ref.invalidate(walletAccessProvider);
    ref.invalidate(walletStatusProvider);
    final access = await ref.read(walletAccessProvider.future);
    if (access == WalletAccessState.unavailable || !mounted) return;
    final store = ref.read(walletStatusStoreProvider);
    final status = await store.read();
    final on = access == WalletAccessState.on;
    if (on == status.accessWasOn) return;
    await store.save(status.copyWith(accessWasOn: on));
    if (!on && mounted) {
      ref.read(walletNoticeProvider.notifier).tell(const WalletTurnedOff());
    }
  }

  void _refresh() {
    ref.invalidate(spendingHistoryProvider);
    ref.invalidate(walletStatusProvider);
    ref.invalidate(financeMonthProvider);
    ref.invalidate(firstDataMonthProvider);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tourActiveProvider, (was, now) {
      if (was == true && !now) _sync(refresh: true);
    });
    return widget.child;
  }
}
