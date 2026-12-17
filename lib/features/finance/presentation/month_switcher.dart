import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/press_scale.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/finance_providers.dart';
import '../domain/finance_repository.dart';

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// "October".
String monthLong(DateTime month) => _monthNames[month.month - 1];

/// "October 2026".
String monthName(DateTime month) => '${monthLong(month)} ${month.year}';

/// "Oct 2026".
String monthShort(DateTime month) =>
    '${monthLong(month).substring(0, 3)} ${month.year}';

/// Asks before [changes] unsaved budget edits are thrown away.
Future<bool> confirmDiscard(BuildContext context, int changes) async {
  final discard = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Discard $changes ${changes == 1 ? 'change' : 'changes'}?'),
      content: const Text("They haven't been saved."),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Keep editing'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Discard'),
        ),
      ],
    ),
  );
  return discard ?? false;
}

/// Shows [month] on every finance tab. Budget edits belong to the month they
/// were made in, so leaving it asks first, from whichever tab.
Future<void> showMonth(
  BuildContext context,
  WidgetRef ref,
  DateTime month,
) async {
  if (month == ref.read(viewedMonthProvider)) return;
  if (!await mayLeaveBudget(context, ref) || !context.mounted) return;
  ref.read(viewedMonthProvider.notifier).show(month);
}

/// Whether unsaved budget edits can be left behind: asks before discarding
/// them, and says no while they're saving.
Future<bool> mayLeaveBudget(BuildContext context, WidgetRef ref) async {
  final budget = ref.exists(budgetChangesProvider)
      ? ref.read(budgetChangesProvider)
      : null;
  // A save on its way can't be discarded, so you stay until it lands.
  if (budget != null && budget.saving) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Still saving the budget. Try again in a moment.'),
        ),
      );
    return false;
  }
  final unsaved = budget?.count ?? 0;
  return unsaved == 0 || await confirmDiscard(context, unsaved);
}

/// The month being viewed; tapping it picks another. It stays paper white on a
/// past month, so that's hard to miss.
class MonthPill extends ConsumerStatefulWidget {
  const MonthPill({super.key, this.enabled = true});

  final bool enabled;

  @override
  ConsumerState<MonthPill> createState() => _MonthPillState();
}

class _MonthPillState extends ConsumerState<MonthPill> {
  bool _open = false;

  Future<void> _pick() async {
    setState(() => _open = true);
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (_) => const _MonthSheet(),
    );
    if (!mounted) return;
    setState(() => _open = false);
    if (picked != null) await showMonth(context, ref, picked);
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(viewedMonthProvider);
    final past = month != ref.watch(thisMonthProvider);
    final reduced = Motion.reduced(context);
    final enabled = widget.enabled;
    const shape = StadiumBorder();
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Viewing ${monthName(month)}. Change month',
      // So a screen reader says the new month when it changes.
      liveRegion: true,
      onTap: enabled ? _pick : null,
      excludeSemantics: true,
      child: PressScale(
        child: InkWell(
          onTap: enabled ? _pick : null,
          customBorder: shape,
          // A 48dp target around a shorter pill.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: past ? 1 : 0),
                duration: Motion.monthTurn,
                curve: Motion.easeOut,
                builder: (context, lit, _) {
                  Color fade(Color from) =>
                      Color.lerp(from, NightColors.ground, lit)!;
                  return Container(
                    constraints: const BoxConstraints(minHeight: 36),
                    padding: const EdgeInsets.fromLTRB(14, 7, 10, 7),
                    decoration: ShapeDecoration(
                      color: Color.lerp(NightColors.card, AppColors.ink, lit),
                      shape: shape,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            monthShort(month),
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: fade(AppColors.ink),
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        // Points up while the list is open.
                        AnimatedRotation(
                          turns: _open ? 0.5 : 0,
                          duration: reduced ? Duration.zero : Motion.medium,
                          curve: Motion.easeOut,
                          child: Icon(
                            Icons.expand_more,
                            size: 18,
                            color: fade(AppColors.inkSoft),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Under the header on a past month: says so, and goes back.
class PastMonthRow extends ConsumerWidget {
  const PastMonthRow({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(viewedMonthProvider);
    final current = ref.watch(thisMonthProvider);
    final row = month == current
        ? const SizedBox(width: double.infinity)
        : _row(context, ref, current);
    // Opens rather than shoving the page down; reduced motion just shows it.
    if (Motion.reduced(context)) return row;
    return AnimatedSize(
      duration: Motion.fast,
      curve: Motion.easeOut,
      alignment: Alignment.topCenter,
      child: row,
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, DateTime current) {
    final text = Theme.of(context).textTheme.labelLarge;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: Material(
        color: NightColors.card,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.only(left: 16, right: 4),
          // At large text the way back drops to its own line.
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(
                'Past month',
                style: text?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextButton(
                onPressed: enabled
                    ? () {
                        HapticFeedback.selectionClick();
                        showMonth(context, ref, current);
                      }
                    : null,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.ink,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: Text('Back to ${monthLong(current)}')),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right, size: 18),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A month's content arriving: it slides in from the left for an older month
/// and the right for a newer one, once there's something to show.
class MonthTurn extends StatefulWidget {
  const MonthTurn({
    super.key,
    required this.month,
    required this.ready,
    required this.child,
  });

  final DateTime month;

  /// False while [month] is still loading.
  final bool ready;

  final Widget child;

  @override
  State<MonthTurn> createState() => _MonthTurnState();
}

class _MonthTurnState extends State<MonthTurn>
    with SingleTickerProviderStateMixin {
  static const _travel = 32.0;

  late final _in = AnimationController(
    vsync: this,
    duration: Motion.monthTurn,
    value: 1,
  );
  late final _eased = CurvedAnimation(parent: _in, curve: Motion.easeOut);
  late DateTime _month = widget.month;
  double _side = -1;

  @override
  void didUpdateWidget(MonthTurn old) {
    super.didUpdateWidget(old);
    if (!widget.ready || widget.month == _month) return;
    _side = widget.month.isBefore(_month) ? -1 : 1;
    _month = widget.month;
    _in.forward(from: 0);
  }

  @override
  void dispose() {
    _eased.dispose();
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final travel = Motion.reduced(context) ? 0.0 : _travel;
    return FadeTransition(
      opacity: _eased,
      child: AnimatedBuilder(
        animation: _eased,
        builder: (context, child) => Transform.translate(
          offset: Offset(_side * travel * (1 - _eased.value), 0),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}

/// Every month with something in it, newest first, three at a time.
class _MonthSheet extends ConsumerStatefulWidget {
  const _MonthSheet();

  @override
  ConsumerState<_MonthSheet> createState() => _MonthSheetState();
}

class _MonthSheetState extends ConsumerState<_MonthSheet>
    with SingleTickerProviderStateMixin {
  static const _shown = 3;
  static const _row = 64.0;

  ScrollController? _scroll;

  /// The row just tapped, on show until the sheet closes.
  DateTime? _picked;

  /// The pause before closing. It's a wait, not movement, so reduced motion
  /// keeps it.
  late final _hold = AnimationController(
    vsync: this,
    duration: Motion.picked,
    animationBehavior: AnimationBehavior.preserve,
  );

  void _choose(DateTime month) {
    if (_picked != null) return;
    if (month == ref.read(viewedMonthProvider)) {
      return Navigator.of(context).pop();
    }
    HapticFeedback.selectionClick();
    setState(() => _picked = month);
    _hold.forward().whenComplete(() {
      // Not if the sheet was swiped away meanwhile.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop(month);
      }
    });
  }

  @override
  void dispose() {
    _hold.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  static int _monthsBetween(DateTime from, DateTime to) =>
      (to.year - from.year) * 12 + to.month - from.month;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final viewed = ref.watch(viewedMonthProvider);
    final current = ref.watch(thisMonthProvider);
    final data = ref.watch(firstDataMonthProvider);

    // Until the first month is known the list would be one row long, then
    // grow, so a skeleton holds its place and the list is built once.
    final loading = data.isLoading && !data.hasValue;
    var first = viewed;
    if (data.value case final month? when month.isBefore(first)) first = month;
    final count = math.max(0, _monthsBetween(first, current)) + 1;
    final extent = math.max(_row, MediaQuery.textScalerOf(context).scale(_row));
    final index = _monthsBetween(viewed, current);
    // Opens with the month being viewed in sight.
    final scroll = loading
        ? null
        : _scroll ??= ScrollController(
            initialScrollOffset: math.max(0, index - _shown + 1) * extent,
          );

    return SafeArea(
      child: Padding(
        // The rows' own padding makes up the rest of the page margin.
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Semantics(
                header: true,
                child: Text(
                  'Choose a month',
                  style: theme.textTheme.headlineSmall,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SizedBox(
                // Holds three rows while loading, so the sheet doesn't grow
                // under the thumb.
                height: (loading ? _shown : math.min(count, _shown)) * extent,
                child: AnimatedSwitcher(
                  duration: Motion.fast,
                  child: scroll == null
                      ? _MonthsSkeleton(
                          key: const ValueKey('loading'),
                          extent: extent,
                          onRetry: () => ref.invalidate(firstDataMonthProvider),
                        )
                      : Scrollbar(
                          key: const ValueKey('list'),
                          controller: scroll,
                          thumbVisibility: count > _shown,
                          child: ListView.builder(
                            controller: scroll,
                            // Keeps the filled row clear of the scrollbar.
                            padding: const EdgeInsets.only(right: 12),
                            itemExtent: extent,
                            itemCount: count,
                            itemBuilder: (context, i) {
                              final month = DateTime(
                                current.year,
                                current.month - i,
                              );
                              return _MonthRow(
                                month: month,
                                current: i == 0,
                                selected: month == (_picked ?? viewed),
                                onTap: () => _choose(month),
                              );
                            },
                          ),
                        ),
                ),
              ),
            ),
            if (data case AsyncValue(:final error?, isLoading: false)) ...[
              const SizedBox(height: 8),
              Text(
                error is FinanceFailure
                    ? error.message
                    : "Couldn't load older months. Try again.",
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.seal,
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => ref.invalidate(firstDataMonthProvider),
                  child: const Text('Try again'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Three [_MonthRow]s' worth of placeholder, so the sheet keeps its height.
class _MonthsSkeleton extends StatelessWidget {
  const _MonthsSkeleton({
    super.key,
    required this.extent,
    required this.onRetry,
  });

  final double extent;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // The sheet is night-card, so the bars sit a step lighter.
    const bar = NightColors.rule;
    return Skeleton(
      label: 'Loading months',
      onRetry: onRetry,
      child: Column(
        children: [
          for (var i = 0; i < 3; i++)
            SizedBox(
              height: extent,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonText(style: text.bodyLarge, width: 120, color: bar),
                    if (i == 0)
                      SkeletonText(
                        style: text.bodySmall,
                        width: 64,
                        color: bar,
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

class _MonthRow extends StatelessWidget {
  const _MonthRow({
    required this.month,
    required this.current,
    required this.selected,
    required this.onTap,
  });

  final DateTime month;
  final bool current, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shape = BorderRadius.circular(14);
    final reduced = Motion.reduced(context);
    return Semantics(
      button: true,
      selected: selected,
      child: MergeSemantics(
        child: AnimatedContainer(
          duration: Motion.press,
          decoration: BoxDecoration(
            color: selected ? NightColors.rule : NightColors.card,
            borderRadius: shape,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: shape,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // A date is never cut short: it shrinks to fit.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              monthName(month),
                              style: text.bodyLarge?.copyWith(
                                color: AppColors.ink,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (current)
                            Text(
                              'This month',
                              maxLines: 1,
                              style: text.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    AnimatedOpacity(
                      opacity: selected ? 1 : 0,
                      duration: Motion.press,
                      child: AnimatedScale(
                        scale: selected || reduced ? 1 : 0.6,
                        duration: Motion.open,
                        curve: Motion.easeOut,
                        child: const Icon(
                          Icons.check,
                          color: AppColors.teal,
                          size: 22,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
