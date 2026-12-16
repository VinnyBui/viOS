import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/finance_repository.dart';
import '../domain/wallet_import.dart';
import '../domain/wallet_payment.dart';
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

/// Logs waiting wallet payments when Finance opens and each time the app
/// comes back to the front, then refreshes the months on screen.
class WalletSync extends ConsumerStatefulWidget {
  const WalletSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WalletSync> createState() => _WalletSyncState();
}

class _WalletSyncState extends ConsumerState<WalletSync> {
  late final AppLifecycleListener _lifecycle;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _sync);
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

  Future<void> _sync({bool refresh = false}) async {
    if (_running) return;
    _running = true;
    try {
      // Checked first so nothing touches Supabase on an open with nothing
      // waiting (and tests, which have no client, never do).
      if ((await ref.read(walletInboxProvider).pending()).isEmpty) {
        if (refresh && mounted) _refresh();
        return;
      }
      if (!mounted) return;
      final added = (await ref.read(walletImporterProvider).run()).added;
      if ((added > 0 || refresh) && mounted) _refresh();
    } on PlatformException {
      // No listener on this build (tests, a non-Android device).
    } on MissingPluginException {
      // Same.
    } finally {
      _running = false;
    }
  }

  void _refresh() {
    ref.invalidate(financeMonthProvider);
    ref.invalidate(firstDataMonthProvider);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
