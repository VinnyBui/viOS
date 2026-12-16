import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/supabase_auth_repository.dart';
import '../../features/finance/data/finance_providers.dart';
import '../../features/finance/presentation/month_switcher.dart'
    show mayLeaveBudget;
import '../../features/fitness/presentation/fitness_widgets.dart'
    show SectionLabel;
import '../router/app_router.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';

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

  /// The module's own colour, filling its tile while you're in it.
  final Color color;
}

/// Modules still to be built: listed, not tappable.
const _comingSoon = [
  ('Email', Icons.mail_outline_rounded),
  ('Contacts', Icons.person_outline_rounded),
  ('Vault', Icons.lock_outline_rounded),
];

const _corners = BorderRadius.horizontal(right: Radius.circular(24));

/// Slides the sidebar in from the left over a scrim; a tap on the scrim, a
/// swipe left or system back closes it. A route of its own rather than
/// `Scaffold.drawer`, which can't swap its slide for a fade under reduced
/// motion.
void openModuleSidebar(BuildContext context, AppModule module) {
  // The route sits above the module's own theme.
  final theme = Theme.of(context);
  final route = _SidebarRoute(
    barrierDismissible: true,
    barrierLabel: 'Close menu',
    barrierColor: NightColors.ground.withValues(alpha: 0.6),
    transitionDuration: Motion.medium,
    pageBuilder: (context, _, _) => Theme(
      data: theme,
      child: _ModuleSidebar(module: module),
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Motion.easeOut,
        reverseCurve: Motion.easeOut.flipped,
      );
      if (Motion.reduced(context)) {
        return FadeTransition(opacity: curved, child: child);
      }
      // The offset is a share of the screen; the panel only travels its own
      // width.
      final screen = MediaQuery.sizeOf(context).width;
      return SlideTransition(
        position: Tween(
          begin: Offset(-_panelWidth(context) / screen, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
  Navigator.of(context, rootNavigator: true).push(route);
}

double _panelWidth(BuildContext context) =>
    math.min(MediaQuery.sizeOf(context).width * 0.88, 420.0);

/// A dialog route that closes quicker than it opens.
class _SidebarRoute extends RawDialogRoute<void> {
  _SidebarRoute({
    required super.pageBuilder,
    required super.barrierDismissible,
    required super.barrierLabel,
    required super.barrierColor,
    required super.transitionDuration,
    required super.transitionBuilder,
  });

  @override
  Duration get reverseTransitionDuration => Motion.fast;
}

/// Opens the sidebar on a swipe in from the left edge of [child].
class ModuleSidebarSwipe extends StatefulWidget {
  const ModuleSidebarSwipe({
    super.key,
    required this.module,
    required this.child,
  });

  final AppModule module;
  final Widget child;

  @override
  State<ModuleSidebarSwipe> createState() => _ModuleSidebarSwipeState();
}

class _ModuleSidebarSwipeState extends State<ModuleSidebarSwipe> {
  double _dragged = 0;

  @override
  Widget build(BuildContext context) {
    // Android's back gesture owns the very edge, so the strip reaches past it.
    final width = MediaQuery.systemGestureInsetsOf(context).left + 24;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: width,
          child: GestureDetector(
            // Taps and vertical scrolls still reach the screen underneath.
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onHorizontalDragStart: (_) => _dragged = 0,
            onHorizontalDragUpdate: (d) => _dragged += d.delta.dx,
            onHorizontalDragEnd: (d) {
              if (_dragged > 48 || (d.primaryVelocity ?? 0) > 300) {
                openModuleSidebar(context, widget.module);
              }
            },
          ),
        ),
      ],
    );
  }
}

class _ModuleSidebar extends ConsumerWidget {
  const _ModuleSidebar({required this.module});

  /// The module you're in.
  final AppModule module;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final email = ref.watch(authRepositoryProvider).currentEmail;
    final width = _panelWidth(context);
    const hairline = Divider(height: 1, thickness: 1, color: NightColors.rule);

    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: 'Menu',
        child: GestureDetector(
          onHorizontalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < -300) Navigator.of(context).pop();
          },
          child: SizedBox(
            width: width,
            height: double.infinity,
            // The outer fill shows as a 1px line down the right edge.
            child: Material(
              color: Color.alphaBlend(
                AppColors.ink.withValues(alpha: 0.16),
                NightColors.card,
              ),
              borderRadius: _corners,
              child: Padding(
                padding: const EdgeInsets.only(right: 1),
                child: Material(
                  color: NightColors.card,
                  borderRadius: _corners,
                  clipBehavior: Clip.antiAlias,
                  child: SafeArea(
                    right: false,
                    minimum: const EdgeInsets.only(top: 28, bottom: 24),
                    child: LayoutBuilder(
                      // Scrolls only when a short screen or large text
                      // leaves no room.
                      builder: (context, constraints) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: IntrinsicHeight(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Text(
                                      'viOS',
                                      style: theme.textTheme.headlineMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  hairline,
                                  const Padding(
                                    padding: EdgeInsets.fromLTRB(12, 20, 12, 8),
                                    child: SectionLabel('Modules'),
                                  ),
                                  for (final m in AppModule.values) ...[
                                    if (m.index > 0) const SizedBox(height: 4),
                                    _ModuleRow(
                                      module: m,
                                      selected: m == module,
                                      onTap: () => _open(context, ref, m),
                                    ),
                                  ],
                                  const Padding(
                                    padding: EdgeInsets.fromLTRB(12, 24, 12, 8),
                                    child: SectionLabel('Coming soon'),
                                  ),
                                  for (final (label, icon) in _comingSoon)
                                    _SoonRow(label: label, icon: icon),
                                  const Spacer(),
                                  const SizedBox(height: 16),
                                  hairline,
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      _SettingsButton(
                                        onTap: () =>
                                            _openSettings(context, ref, module),
                                      ),
                                      if (email != null) ...[
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: _Account(
                                            email: email,
                                            onTap: () => _openSettings(
                                              context,
                                              ref,
                                              module,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, AppModule m) async {
    if (m == module) {
      Navigator.of(context).pop();
      return;
    }
    final router = GoRouter.of(context);
    if (!await _closeToLeave(context, ref)) return;
    HapticFeedback.selectionClick();
    router.go(m.route);
  }

  Future<void> _openSettings(
    BuildContext context,
    WidgetRef ref,
    AppModule module,
  ) async {
    final router = GoRouter.of(context);
    if (!await _closeToLeave(context, ref)) return;
    router.push(Routes.settings, extra: module);
  }

  /// Closes the sidebar, and says whether to go ahead with leaving. "Keep
  /// editing" leaves it open; a save in flight closes it to show why not.
  Future<bool> _closeToLeave(BuildContext context, WidgetRef ref) async {
    final saving =
        ref.exists(budgetChangesProvider) &&
        ref.read(budgetChangesProvider).saving;
    final ok = await mayLeaveBudget(context, ref);
    if (!context.mounted) return false;
    if (ok || saving) Navigator.of(context).pop();
    return ok;
  }
}

class _ModuleRow extends StatelessWidget {
  const _ModuleRow({
    required this.module,
    required this.selected,
    required this.onTap,
  });

  final AppModule module;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: Material(
        color: selected ? NightColors.rule : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: selected ? module.color : NightColors.rule,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    module.icon,
                    size: 22,
                    color: selected ? AppColors.ink : AppColors.inkSoft,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    module.label,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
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

class _SoonRow extends StatelessWidget {
  const _SoonRow({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$label, coming soon',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              child: Icon(icon, size: 22, color: AppColors.inkMuted),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Who's signed in: the email's first letter and the address.
class _Account extends StatelessWidget {
  const _Account({required this.email, required this.onTap});

  final String email;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      button: true,
      label: 'Signed in as $email, settings',
      excludeSemantics: true,
      child: Material(
        color: NightColors.rule,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.ink,
                    shape: BoxShape.circle,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      email.characters.take(1).toString().toUpperCase(),
                      style: text.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: NightColors.ground,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  // Wraps in full, so the domain is never cut off.
                  child: Text(email, style: text.bodyMedium),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The round gear at the bottom-left, beside the account.
class _SettingsButton extends StatelessWidget {
  const _SettingsButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: 'Settings',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Settings',
        child: Material(
          color: NightColors.rule,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: const SizedBox(
              width: 48,
              height: 48,
              child: Icon(
                Icons.settings_outlined,
                size: 22,
                color: AppColors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
