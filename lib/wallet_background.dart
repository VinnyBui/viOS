import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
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
    // Android only starts this run while the app's own engine isn't alive
    // (WalletBackgroundRunner), so this is the only isolate using the session
    // and it may refresh an expired token, saving the new one for the app.
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabasePublishableKey,
    );
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null) {
      // Signed out while viOS was closed: stop collecting, as sign-out in
      // the app does.
      await setWalletSignedIn(false);
      return;
    }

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
