import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/env.dart';
import 'features/finance/data/waiting_entries.dart';
import 'features/finance/data/wallet_sync.dart';
import 'features/fitness/data/fitness_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!Env.isConfigured) {
    // Fail loudly instead of crashing later on the first Supabase call.
    runApp(const _MissingConfigApp());
    return;
  }

  await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabasePublishableKey,
  );

  // The wallet listener only keeps payments while someone is signed in.
  // Only a real sign-out turns it off: a session that is null because a
  // token refresh failed offline must not empty the inbox of unlogged
  // payments.
  final auth = Supabase.instance.client.auth;
  if (auth.currentSession != null) unawaited(setWalletSignedIn(true));
  auth.onAuthStateChange.listen((state) {
    if (state.event == AuthChangeEvent.signedOut) {
      setWalletSignedIn(false);
    } else if (state.session != null) {
      setWalletSignedIn(true);
    }
  });

  final prefs = await SharedPreferences.getInstance();
  final store = PrefsFitnessStore(prefs);

  runApp(
    ProviderScope(
      overrides: [
        fitnessStoreProvider.overrideWithValue(store),
        financePhoneStoreProvider.overrideWithValue(store),
      ],
      child: const ViosApp(),
    ),
  );
}

class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Missing Supabase config.\n\n'
              'Run with --dart-define-from-file=env/dev.json',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
