import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/env.dart';
import 'features/finance/data/supabase_finance_repository.dart';
import 'features/finance/data/wallet_sync.dart';
import 'features/finance/domain/wallet_import.dart';

/// Started by the Android wallet listener in a headless Flutter engine when
/// it keeps a payment, so the entry is logged while viOS is closed. Nothing
/// is shown. A payment it can't log (offline, signed out, no budget) stays
/// in the inbox for the next time viOS opens.
@pragma('vm:entry-point')
Future<void> walletBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (!Env.isConfigured) return;
    // This engine must never refresh the auth token: a rotated refresh token
    // that the app's own engine doesn't see would sign the user out. So check
    // the saved session first, since initialize() would refresh an expired one.
    if (!await _sessionFresh()) return;
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabasePublishableKey,
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null) return;

    final result = await WalletImporter(
      inbox: const ChannelWalletInbox(),
      payments: SupabaseWalletPaymentRepository(client),
      finance: SupabaseFinanceRepository(client),
    ).run();
    await recordWalletRun(const PrefsWalletStatusStore(), result);
  } on Object {
    // Nothing to show here; the payment waits in the inbox.
  } finally {
    try {
      await const MethodChannel('vios/wallet').invokeMethod<void>('done');
    } on PlatformException {
      // The engine is going away either way.
    }
  }
}

/// Whether the session supabase_flutter saved is good for another minute.
/// It keeps it in SharedPreferences under `sb-<project ref>-auth-token`, as
/// JSON with `expires_at` in epoch seconds.
Future<bool> _sessionFresh() async {
  final ref = Uri.parse(Env.supabaseUrl).host.split('.').first;
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getString('sb-$ref-auth-token');
  if (saved == null) return false;
  final json = jsonDecode(saved);
  final expiresAt = json is Map ? json['expires_at'] : null;
  if (expiresAt is! num) return false;
  final left =
      expiresAt.toInt() - DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return left > 60;
}
