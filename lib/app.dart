import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/finance/data/wallet_sync.dart';
import 'features/fitness/data/workout_upload_sync.dart';

class ViosApp extends ConsumerWidget {
  const ViosApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'viOS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.night(),
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(routerProvider),
      // App-wide, so payments are logged and waiting workouts upload
      // whichever module is open.
      builder: (context, child) => WorkoutUploadSync(
        child: WalletSync(child: child ?? const SizedBox()),
      ),
    );
  }
}
