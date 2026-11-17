import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/supabase_auth_repository.dart';
import '../router/app_router.dart';
import '../theme/app_theme.dart';

enum AppModule {
  finance('Finance', Icons.account_balance_wallet_outlined, Routes.finance),
  fitness('Fitness', Icons.fitness_center_rounded, Routes.fitness);

  const AppModule(this.label, this.icon, this.route);

  final String label;
  final IconData icon;
  final String route;
}

/// "Finance ▾" or "Fitness ▾" at the top of a module: tap to switch module
/// or sign out.
class ModuleTitle extends ConsumerWidget {
  const ModuleTitle({super.key, this.module = AppModule.finance});

  final AppModule module;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: '${module.label}, switch module',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _showModules(context, ref),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  module.label,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.expand_more, color: AppColors.ink),
            ],
          ),
        ),
      ),
    );
  }

  /// Every module, to switch between; sign out waits at the bottom until
  /// there's a settings page for it.
  void _showModules(BuildContext context, WidgetRef ref) {
    final router = GoRouter.of(context);
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Modules', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                for (final m in AppModule.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(m.icon, color: AppColors.ink),
                    title: Text(m.label),
                    trailing: m == module
                        ? const Icon(Icons.check, color: AppColors.teal)
                        : null,
                    selected: m == module,
                    selectedColor: AppColors.ink,
                    onTap: () {
                      Navigator.of(context).pop();
                      if (m != module) router.go(m.route);
                    },
                  ),
                const SizedBox(height: 8),
                const Divider(height: 1),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.inkSoft,
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.logout, size: 20),
                    label: const Text('Sign out'),
                    // The router redirect sends us to login once the
                    // session clears.
                    onPressed: () {
                      Navigator.of(context).pop();
                      ref.read(authRepositoryProvider).signOut();
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
