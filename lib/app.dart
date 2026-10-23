import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';

class ViosApp extends ConsumerWidget {
  const ViosApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ColorScheme.fromSeed(seedColor: Colors.teal);
    return MaterialApp.router(
      title: 'viOS',
      theme: ThemeData(colorScheme: theme),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
      ),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
