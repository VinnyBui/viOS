import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/supabase_auth_repository.dart';
import '../../features/finance/data/finance_providers.dart';
import '../router/app_router.dart';
import '../theme/app_theme.dart';

enum AppModule {
  finance(
    'Finance',
    Icons.account_balance_wallet_outlined,
    Routes.finance,
    NightColors.azure,
  ),
  fitness(
    'Fitness',
    Icons.fitness_center_rounded,
    Routes.fitness,
    FitnessColors.record,
  );

  const AppModule(this.label, this.icon, this.route, this.color);

  final String label;
  final IconData icon;
  final String route;

  /// The module's own colour, shown on its row while you're in it.
  final Color color;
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text('Modules', style: theme.textTheme.headlineSmall),
                ),
                const SizedBox(height: 8),
                for (final m in AppModule.values)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    leading: Icon(
                      m.icon,
                      color: m == module ? m.color : AppColors.ink,
                    ),
                    title: Text(
                      m.label,
                      style: TextStyle(
                        color: m == module ? m.color : AppColors.ink,
                      ),
                    ),
                    selected: m == module,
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
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.logout, size: 20),
                    label: const Text('Sign out'),
                    // The router redirect sends us to login once the
                    // session clears.
                    onPressed: () {
                      Navigator.of(context).pop();
                      // The next account starts on this month.
                      ref.invalidate(viewedMonthProvider);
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
