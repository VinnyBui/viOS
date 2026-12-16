import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../auth/data/supabase_auth_repository.dart';
import '../../finance/data/finance_providers.dart';
import '../../finance/data/wallet_sync.dart';
import '../../finance/domain/wallet_import.dart';
import '../../finance/domain/wallet_status.dart';
import '../../finance/presentation/month_switcher.dart';
import '../../fitness/presentation/fitness_widgets.dart' show SectionLabel;

/// App-level settings, reachable from every module. It takes the theme of the
/// module it was opened from (the router decides). Today it holds a Finance
/// section (the wallet payments switch, which lives in Android's own
/// Notification access page) and sign out.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Coming back from Android's page shows the new state.
    _lifecycle = AppLifecycleListener(onResume: _recheck);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _recheck() {
    ref.invalidate(walletAccessProvider);
    ref.invalidate(walletStatusProvider);
  }

  Future<void> _openAccess() async {
    try {
      await ref.read(walletAccessChannelProvider).openAccessSettings();
    } on PlatformException {
      // Nothing to open on this build; the screen already says so.
    } on MissingPluginException {
      // Same.
    }
  }

  /// Set once sign out starts, so a second tap does nothing.
  bool _signingOut = false;

  Future<void> _signOut() async {
    if (_signingOut) return;
    _signingOut = true;
    final auth = ref.read(authRepositoryProvider);
    // The next account starts on this month.
    ref.invalidate(viewedMonthProvider);
    // The router redirect sends us to login once the session clears.
    try {
      await auth.signOut();
    } catch (_) {
      // The session on this phone is cleared before the server is told, so
      // they are already signed out. There is nothing to tell them.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final access = ref.watch(walletAccessProvider).value;
    final status =
        ref.watch(walletStatusProvider).value ?? const WalletStatus();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      tooltip: 'Back',
                      color: AppColors.ink,
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                  child: Text('Settings', style: theme.textTheme.headlineLarge),
                ),
                if (access != null) ...[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
                    child: SectionLabel('Finance'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: _WalletRow(access: access, onTap: _openAccess),
                  ),
                  ..._body(context, access, status),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
                  child: _SignOutRow(onTap: _signOut),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    WalletAccessState access,
    WalletStatus status,
  ) {
    final theme = Theme.of(context);
    if (access == WalletAccessState.unavailable) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
          child: Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 20,
                  color: AppColors.seal,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    "Wallet payments aren't available on this phone.",
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.seal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    final on = access == WalletAccessState.on;
    return [
      if (on)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: _StatusCard(status: status),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
        child: Text(
          'PRIVACY',
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppColors.inkMuted,
            letterSpacing: 1.4,
          ),
        ),
      ),
      const SizedBox(height: 4),
      const _PrivacyRow(
        icon: Icons.visibility_outlined,
        title: 'Reads',
        body: 'Only Google Wallet and Samsung Wallet payment notifications.',
      ),
      const _PrivacyRow(
        icon: Icons.notifications_off_outlined,
        title: 'Ignores',
        body:
            'Every other notification. viOS drops it without reading or '
            'keeping it.',
      ),
      const _PrivacyRow(
        icon: Icons.arrow_outward,
        title: 'Sends',
        body:
            'The amount, place and day become an entry in your Finance. '
            'Nothing else leaves the phone.',
      ),
      if (!on)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Text(
            'Android will say viOS can read all notifications. viOS ignores '
            'everything but your wallet.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.inkSoft,
            ),
          ),
        ),
    ];
  }
}

/// The Wallet payments row. The whole row opens Android's page; the switch
/// only shows what the phone says.
class _WalletRow extends StatelessWidget {
  const _WalletRow({required this.access, required this.onTap});

  final WalletAccessState access;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unavailable = access == WalletAccessState.unavailable;
    final on = access == WalletAccessState.on;
    final state = unavailable
        ? 'Not available'
        : on
        ? 'On'
        : 'Off';

    final row = Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Wallet payments', style: theme.textTheme.titleMedium),
                Text(
                  state,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          if (!unavailable) ...[
            const SizedBox(width: 12),
            _WalletSwitch(on: on),
          ],
        ],
      ),
    );

    return Material(
      color: NightColors.card,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: unavailable
          ? row
          : Semantics(
              button: true,
              toggled: on,
              label: 'Wallet payments',
              onTap: onTap,
              child: ExcludeSemantics(
                child: InkWell(onTap: onTap, child: row),
              ),
            ),
    );
  }
}

class _WalletSwitch extends StatelessWidget {
  const _WalletSwitch({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final duration = Motion.reduced(context) ? Duration.zero : Motion.fast;
    final thumb = on ? 24.0 : 16.0;
    return AnimatedContainer(
      duration: duration,
      curve: Motion.easeOut,
      width: 52,
      height: 32,
      decoration: BoxDecoration(
        color: on ? AppColors.teal : NightColors.rule,
        borderRadius: BorderRadius.circular(16),
      ),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      padding: EdgeInsets.symmetric(horizontal: on ? 4 : 8),
      child: AnimatedContainer(
        duration: duration,
        curve: Motion.easeOut,
        width: thumb,
        height: thumb,
        decoration: BoxDecoration(
          color: on ? NightColors.ground : AppColors.inkMuted,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _PrivacyRow extends StatelessWidget {
  const _PrivacyRow({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title, body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.inkSoft),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.labelLarge),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends ConsumerWidget {
  const _StatusCard({required this.status});

  final WalletStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = ref.watch(todayProvider);
    final waiting = status.waiting;
    final noBudget = waiting > 0 && status.reason == WalletWaiting.noBudget;
    final payments = waiting == 1 ? '1 payment' : '$waiting payments';

    final addedToday = status.addedOn(now);
    final last = status.lastAddedAt;
    final String line;
    if (noBudget) {
      line =
          "$payments waiting: set up ${monthLong(DateTime(now.year, now.month))}'s "
          'budget to add them.';
    } else if (waiting > 0) {
      line = "$payments waiting: they'll be added when you're back online.";
    } else if (addedToday > 0 && last != null) {
      final time = MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(last),
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
      line =
          'Added ${addedToday == 1 ? '1 payment' : '$addedToday payments'} '
          'today · last at $time';
    } else {
      line = 'Nothing yet. Your next wallet payment shows up here.';
    }

    return Material(
      color: NightColors.card,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(line, style: theme.textTheme.bodyMedium),
          ),
          if (noBudget)
            InkWell(
              onTap: () => context.go(Routes.budget),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Set up budget',
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppColors.inkSoft,
                    ),
                  ],
                ),
              ),
            ),
          const Divider(height: 1, thickness: 1, color: NightColors.rule),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Wallets counted · ',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.inkSoft,
                    ),
                  ),
                  TextSpan(
                    text: 'Google Wallet, Samsung Wallet',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SignOutRow extends StatelessWidget {
  const _SignOutRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NightColors.card,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        label: 'Sign out',
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Icon(Icons.logout, size: 22, color: AppColors.inkSoft),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Sign out',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
