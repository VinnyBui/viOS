import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/finance/data/finance_providers.dart';
import '../../features/finance/presentation/month_switcher.dart'
    show mayLeaveBudget;
import '../router/app_router.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import 'section_label.dart';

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

/// Opens the sidebar on a rightward swipe that starts inside [child], clear of
/// Android's system back-gesture zones so the back arrow never shows.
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
  static const _margin = 16.0;
  double _dragged = 0;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.systemGestureInsetsOf(context);
    final width = MediaQuery.sizeOf(context).width;
    return RawGestureDetector(
      // Taps and vertical scrolls still reach the screen underneath, and inner
      // horizontal gestures (charts, swipe rows) win the arena first.
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      gestures: {
        _InsideDragRecognizer:
            GestureRecognizerFactoryWithHandlers<_InsideDragRecognizer>(
              () => _InsideDragRecognizer(),
              (r) => r
                ..minX = insets.left + _margin
                ..maxX = width - insets.right - _margin
                ..onStart = ((_) => _dragged = 0)
                ..onUpdate = ((d) => _dragged += d.delta.dx)
                ..onEnd = (d) {
                  if (_dragged > 48 || (d.primaryVelocity ?? 0) > 300) {
                    openModuleSidebar(context, widget.module);
                  }
                },
            ),
      },
      child: widget.child,
    );
  }
}

/// A horizontal drag that only starts between [minX] and [maxX].
class _InsideDragRecognizer extends HorizontalDragGestureRecognizer {
  double minX = 0;
  double maxX = double.infinity;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      event.position.dx >= minX &&
      event.position.dx <= maxX &&
      super.isPointerAllowed(event);
}

/// The sidebar drawn in place, for the first-run tour, which shows it
/// without opening a route. [modulesKey] and [gearKey] mark what the tour
/// points at.
class ModuleSidebarPreview extends StatelessWidget {
  const ModuleSidebarPreview({
    super.key,
    required this.module,
    this.modulesKey,
    this.gearKey,
  });

  final AppModule module;
  final Key? modulesKey, gearKey;

  @override
  Widget build(BuildContext context) =>
      _ModuleSidebar(module: module, modulesKey: modulesKey, gearKey: gearKey);
}

class _ModuleSidebar extends ConsumerWidget {
  const _ModuleSidebar({required this.module, this.modulesKey, this.gearKey});

  /// The module you're in.
  final AppModule module;

  final Key? modulesKey, gearKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final width = _panelWidth(context);
    const hairline = Divider(height: 1, thickness: 1, color: NightColors.rule);

    return _SwipeToClose(
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: 'Menu',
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
                                  Column(
                                    key: modulesKey,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (final m in AppModule.values) ...[
                                        if (m.index > 0)
                                          const SizedBox(height: 4),
                                        _ModuleRow(
                                          module: m,
                                          selected: m == module,
                                          onTap: () => _open(context, ref, m),
                                        ),
                                      ],
                                    ],
                                  ),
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
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: _SettingsButton(
                                      key: gearKey,
                                      onTap: () =>
                                          _openSettings(context, ref, module),
                                    ),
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

/// The round gear at the bottom-left.
class _SettingsButton extends StatelessWidget {
  const _SettingsButton({super.key, required this.onTap});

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

/// Closes the sidebar on a swipe left anywhere: over the panel or the scrim.
/// Translucent, so a tap on the scrim still reaches the barrier.
class _SwipeToClose extends StatefulWidget {
  const _SwipeToClose({required this.child});

  final Widget child;

  @override
  State<_SwipeToClose> createState() => _SwipeToCloseState();
}

class _SwipeToCloseState extends State<_SwipeToClose> {
  double _dragged = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      onHorizontalDragStart: (_) => _dragged = 0,
      onHorizontalDragUpdate: (d) => _dragged += d.delta.dx,
      onHorizontalDragEnd: (d) {
        if (_dragged < -48 || (d.primaryVelocity ?? 0) < -300) {
          Navigator.of(context).pop();
        }
      },
      child: widget.child,
    );
  }
}
