import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../auth/data/supabase_auth_repository.dart';

/// "Finance ▾" at the top of a finance tab: tap to switch module or sign
/// out.
class ModuleTitle extends ConsumerWidget {
  const ModuleTitle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: 'Finance, switch module',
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
                  'Finance',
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

  /// Every module, to switch between. Only Finance exists so far; sign out
  /// waits at the bottom until there's a settings page for it.
  void _showModules(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Modules', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: const Text('Finance'),
                  trailing: const Icon(Icons.check, color: AppColors.teal),
                  selected: true,
                  selectedColor: AppColors.ink,
                  onTap: () => Navigator.of(context).pop(),
                ),
                Text(
                  'Gym, runs and the rest will show up here.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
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
