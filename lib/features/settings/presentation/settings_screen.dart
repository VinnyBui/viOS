import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/section_label.dart';
import '../../auth/data/supabase_auth_repository.dart';
import '../../auth/domain/auth_repository.dart';
import '../../finance/data/finance_providers.dart';
import '../../finance/data/wallet_sync.dart';
import '../../finance/domain/wallet_import.dart';
import '../../finance/domain/wallet_status.dart';
import '../../finance/presentation/every_month_row.dart';
import '../../finance/presentation/month_switcher.dart';
import '../data/app_info.dart';
import 'how_it_works_sheet.dart';
import 'nickname_sheet.dart';

/// App-level settings, reachable from every module. It takes the theme of the
/// module it was opened from (the router decides). Grouped cards: the
/// profile, which module opens first, Finance's wallet payments and
/// repeating entries, About and sign out.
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

  /// Off: explain first, then go on to Android's page. On: straight there.
  Future<void> _walletTap(WalletAccessState access) async {
    if (access == WalletAccessState.on) return _openAccess();
    final go = await showHowItWorksSheet(context, openSettings: true);
    if (go == true) await _openAccess();
  }

  /// The link explains; with access off, its primary also opens Android's
  /// page, like a tap on the row does.
  Future<void> _howItWorks(WalletAccessState access) async {
    final off = access == WalletAccessState.off;
    final go = await showHowItWorksSheet(context, openSettings: off);
    if (off && go == true) await _openAccess();
  }

  Future<void> _checkForUpdates() async {
    final opened = await ref.read(openUrlProvider)(Uri.parse(releasesUrl));
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text("Couldn't open the browser.")),
      );
  }

  /// Set once sign out starts, so a second tap does nothing.
  bool _signingOut = false;

  Future<void> _signOut() async {
    if (_signingOut) return;
    _signingOut = true;
    final auth = ref.read(authRepositoryProvider);
    // The next account starts on this month, with its own name and home.
    ref.invalidate(viewedMonthProvider);
    ref.invalidate(displayNameProvider);
    ref.invalidate(homeModuleProvider);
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
    final version = ref.watch(appVersionProvider).value;
    final unavailable = access == WalletAccessState.unavailable;
    // Null until loaded, and if it can't be: the row still opens the list.
    final repeats = ref
        .watch(financeMonthProvider(ref.watch(thisMonthProvider)))
        .value
        ?.repeating
        .length;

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
                  padding: const EdgeInsets.only(left: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      tooltip: 'Back',
                      color: AppColors.ink,
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      icon: const Icon(Icons.arrow_back, size: 24),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Text('Settings', style: theme.textTheme.headlineLarge),
                ),
                _ProfileCard(onTap: () => showNicknameSheet(context)),
                const _Section('App', children: [_OpenOn()]),
                _Section(
                  'Finance',
                  children: [
                    if (access != null) ...[
                      _WalletRow(
                        access: access,
                        onTap: unavailable ? null : () => _walletTap(access),
                      ),
                      _LinkRow(
                        icon: Icons.info_outline,
                        label: 'How it works',
                        onTap: () => _howItWorks(access),
                      ),
                    ],
                    _LinkRow(
                      icon: Icons.repeat,
                      label: 'Repeating entries',
                      value: switch (repeats) {
                        null => null,
                        0 => 'None',
                        final n => '$n',
                      },
                      onTap: () => context.push(Routes.repeating),
                    ),
                  ],
                ),
                if (access != null) ...[
                  if (access == WalletAccessState.on)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                      child: _StatusCard(status: status),
                    ),
                  if (unavailable)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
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
                                "Wallet payments aren't available on this "
                                'phone.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: AppColors.seal,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                _Section(
                  'About',
                  children: [
                    if (version != null) _VersionRow(version: version),
                    _LinkRow(
                      label: 'Check for updates',
                      icon: null,
                      trailing: Icons.arrow_outward,
                      onTap: _checkForUpdates,
                    ),
                  ],
                ),
                _Section(
                  'Account',
                  children: [
                    _LinkRow(
                      icon: Icons.replay,
                      label: 'Replay intro',
                      onTap: () => context.push(Routes.welcomeTour),
                    ),
                    _SignOutRow(onTap: _signOut),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A labelled card of rows divided by hairlines.
class _Section extends StatelessWidget {
  const _Section(this.label, {required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: SectionLabel(label),
        ),
        _Group(children: children),
      ],
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 24),
    child: Material(
      color: NightColors.card,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                color: NightColors.rule,
              ),
            child,
          ],
        ],
      ),
    ),
  );
}

/// A tappable row: darkens while pressed, no ripple.
class _Tap extends StatelessWidget {
  const _Tap({required this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    highlightColor: NightColors.pressed,
    splashFactory: NoSplash.splashFactory,
    child: child,
  );
}

class _ProfileCard extends ConsumerWidget {
  const _ProfileCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final name = ref.watch(displayNameProvider);
    final email = ref.watch(authRepositoryProvider).currentEmail ?? '';
    final hasName = name != null && name.isNotEmpty;
    final initial = (hasName ? name : email).characters
        .take(1)
        .toString()
        .toUpperCase();

    return _Group(
      children: [
        Semantics(
          button: true,
          excludeSemantics: true,
          label: hasName
              ? '$name, $email, edit nickname'
              : 'No nickname, $email, add a nickname',
          onTap: onTap,
          child: _Tap(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 80),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.ink,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      initial,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: NightColors.ground,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasName ? name : 'Add a nickname',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: hasName ? AppColors.ink : AppColors.inkMuted,
                          ),
                        ),
                        // Wraps in full, so the domain is never cut off.
                        Text(
                          email,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Icon(
                    Icons.expand_more,
                    size: 24,
                    color: AppColors.inkSoft,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Open on": closed it's one row with the current module; open, two radio
/// rows sit under it. Opens and closes like Budget's icon row.
class _OpenOn extends ConsumerStatefulWidget {
  const _OpenOn();

  @override
  ConsumerState<_OpenOn> createState() => _OpenOnState();
}

class _OpenOnState extends ConsumerState<_OpenOn>
    with SingleTickerProviderStateMixin {
  var _open = false;
  var _picking = false;

  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.disclosure,
  );
  late final _rows = [
    for (final row in [0, 1])
      CurvedAnimation(
        parent: _controller,
        curve: _row(row, Motion.easeOut),
        // Flipped so closing eases out too, rather than starting slow.
        reverseCurve: _row(row, Motion.easeOut.flipped),
      ),
  ];

  // Each row runs for the whole minus one stagger.
  static Interval _row(int row, Curve curve) {
    final stagger =
        Motion.disclosureStagger.inMicroseconds /
        Motion.disclosure.inMicroseconds;
    return Interval(row * stagger, 1 - (1 - row) * stagger, curve: curve);
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    _open ? _controller.forward() : _controller.reverse();
  }

  Future<void> _pick(HomeModule module) async {
    if (_picking) return;
    _picking = true;
    HapticFeedback.selectionClick();
    final notifier = ref.read(homeModuleProvider.notifier);
    if (module != ref.read(homeModuleProvider)) {
      // The value shows at once; a failed save puts it back.
      notifier.save(module).catchError((Object _) {
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(content: Text(saveFailedMessage)));
        }
      });
    }
    await Future<void>.delayed(Motion.picked);
    _picking = false;
    if (mounted && _open) _toggle();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduced = Motion.reduced(context);
    final home = ref.watch(homeModuleProvider);
    final label = home == HomeModule.fitness ? 'Fitness' : 'Finance';

    // Kept in the tree until it has finished closing.
    final radios = AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => _controller.isDismissed
          ? const SizedBox(width: double.infinity)
          : child!,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Semantics(
          container: true,
          label: 'Open on',
          child: Column(
            children: [
              for (final (i, m) in HomeModule.values.indexed)
                _enter(
                  _rows[i],
                  reduced,
                  _RadioRow(
                    label: m == HomeModule.fitness ? 'Fitness' : 'Finance',
                    picked: m == home,
                    onTap: () => _pick(m),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          label: 'Open on, $label',
          excludeSemantics: true,
          onTap: _toggle,
          child: _Tap(
            onTap: _toggle,
            child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Open on',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Turns a quarter to point down; under reduced motion it
                  // just changes.
                  if (reduced)
                    Icon(
                      _open ? Icons.expand_more : Icons.chevron_right,
                      size: 20,
                      color: AppColors.inkSoft,
                    )
                  else
                    AnimatedRotation(
                      turns: _open ? 0.25 : 0,
                      duration: Motion.disclosure,
                      curve: Motion.easeOut,
                      child: const Icon(
                        Icons.chevron_right,
                        size: 20,
                        color: AppColors.inkSoft,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        // Under reduced motion the space just opens; the rows still fade.
        if (reduced)
          radios
        else
          SizeTransition(
            sizeFactor: _rows.first,
            alignment: Alignment.topCenter,
            child: radios,
          ),
      ],
    );
  }

  /// Fades in from 95%, never from nothing; reduced motion keeps the fade.
  static Widget _enter(Animation<double> row, bool reduced, Widget child) =>
      FadeTransition(
        opacity: row,
        child: reduced
            ? child
            : ScaleTransition(
                scale: Tween(begin: 0.95, end: 1.0).animate(row),
                child: child,
              ),
      );
}

class _RadioRow extends StatelessWidget {
  const _RadioRow({
    required this.label,
    required this.picked,
    required this.onTap,
  });

  final String label;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    final ring = picked ? AppColors.teal : AppColors.inkMuted;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: picked,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
        child: Material(
          color: picked ? NightColors.rule : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: ring, width: 2),
                    ),
                    child: picked
                        ? Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: AppColors.teal,
                              shape: BoxShape.circle,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        fontWeight: picked ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row that opens something: icon, label, chevron (or [trailing]).
class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.label,
    required this.icon,
    required this.onTap,
    this.trailing = Icons.chevron_right,
    this.value,
  });

  final String label;
  final IconData? icon;
  final IconData trailing;
  final VoidCallback onTap;

  /// What's behind the row, quieter, before the chevron.
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plain = icon == null;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: value == null ? label : '$label, $value',
      onTap: onTap,
      child: _Tap(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: plain ? 56 : 52),
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: plain ? 12 : 8,
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: AppColors.inkSoft),
                const SizedBox(width: 12),
              ],
              Expanded(
                // At large text the value drops under the label rather than
                // breaking its words.
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Text(
                      label,
                      style: plain
                          ? theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                            )
                          : theme.textTheme.labelLarge,
                    ),
                    if (value case final value?)
                      Text(
                        value,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.inkSoft,
                          fontFeatures: AppFonts.tabular,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(trailing, size: 20, color: AppColors.inkSoft),
            ],
          ),
        ),
      ),
    );
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({required this.version});

  final String version;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(
            'Version',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            version,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.inkSoft,
              fontFeatures: AppFonts.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// The Wallet payments row. The whole row opens Android's page (after the
/// explainer, when off); the switch only shows what the phone says.
class _WalletRow extends StatelessWidget {
  const _WalletRow({required this.access, required this.onTap});

  final WalletAccessState access;
  final VoidCallback? onTap;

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
            ToggleSwitch(on: on),
          ],
        ],
      ),
    );

    if (unavailable) return row;
    return Semantics(
      button: true,
      toggled: on,
      label: 'Wallet payments',
      onTap: onTap,
      child: ExcludeSemantics(
        child: _Tap(onTap: onTap, child: row),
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
    return Semantics(
      button: true,
      label: 'Sign out',
      excludeSemantics: true,
      onTap: onTap,
      child: _Tap(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.logout, size: 20, color: AppColors.inkSoft),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Sign out',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
