import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/skeleton.dart';
import '../../fitness/domain/fitness.dart' show newId;
import '../data/finance_providers.dart';
import '../domain/budget_plan.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import 'add_transaction_screen.dart' show groupName;
import 'amount_input.dart';
import 'category_style.dart';
import 'every_month_row.dart';
import 'month_switcher.dart';

/// Sets up the monthly plan: what comes in, and the job each dollar has.
///
/// The overview shows income by group in a donut; tapping a group opens it
/// to edit its categories. Edits stay in a draft until Save, and apply from
/// the chosen month on.
class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  /// The plan as loaded, and the owner's edits on top of it.
  BudgetPlan? _saved, _draft;

  /// Null is the overview.
  BudgetGroup? _group;
  bool _reordering = false;
  bool _saving = false;
  String? _saveError;

  int get _changes => switch ((_saved, _draft)) {
    (final saved?, final draft?) => planEdits(saved, draft).length,
    _ => 0,
  };

  void _edit(List<PlanCategory> Function(List<PlanCategory>) change) {
    final draft = _draft!;
    setState(() {
      _draft = BudgetPlan(
        month: draft.month,
        categories: change(draft.categories),
      );
      _saveError = null;
    });
    _reportChanges();
  }

  void _reportChanges() => ref
      .read(budgetChangesProvider.notifier)
      .report(_changes, saving: _saving);

  Future<bool> _discardOk() async {
    final n = _changes;
    if (n == 0) return true;
    return confirmDiscard(context, n);
  }

  Future<void> _back() async {
    if (_reordering) return setState(() => _reordering = false);
    if (_group != null) return setState(() => _group = null);
    if (_saving || !await _discardOk() || !mounted) return;
    // Nothing left to keep, so the guard no longer applies. Budget is a
    // tab, so back from the overview goes Home.
    setState(() => _draft = _saved);
    _reportChanges();
    if (GoRouter.maybeOf(context) case final router?) {
      router.go(Routes.finance);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _save() async {
    final saved = _saved, draft = _draft;
    if (_saving || saved == null || draft == null) return;
    final edits = planEdits(saved, draft);
    if (edits.isEmpty) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    _reportChanges();
    try {
      await ref
          .read(financeRepositoryProvider)
          .savePlan(ref.read(viewedMonthProvider), edits);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = e is FinanceFailure
            ? e.message
            : "Couldn't save the budget. Try again.";
      });
      _reportChanges();
      return;
    }
    if (!mounted) return;
    ref
      ..invalidate(budgetPlanProvider)
      ..invalidate(financeMonthProvider);
    setState(() {
      _saving = false;
      _draft = _saved = null;
    });
    _reportChanges();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Budget saved.')));
  }

  Future<void> _openCategory(BudgetGroup group, PlanCategory? category) async {
    final result = await showModalBottomSheet<_SheetResult>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (_) => _CategorySheet(
        group: group,
        category: category,
        month: ref.read(viewedMonthProvider),
        past: ref
            .read(viewedMonthProvider)
            .isBefore(ref.read(thisMonthProvider)),
        others: [
          for (final c in _draft!.inGroup(group))
            if (!identical(c, category)) c.name,
        ],
      ),
    );
    if (result == null || !mounted) return;
    _edit((list) {
      final at = category == null ? -1 : list.indexOf(category);
      return switch (result) {
        // Adding back one removed in this edit just undoes the removal; the
        // save does the same for one removed in an earlier month.
        _Updated(:final value) when at < 0 => switch (list.indexWhere(
          (c) => c.removed && c.group == group && sameName(c.name, value.name),
        )) {
          -1 => [...list, value],
          final r =>
            [...list]
              ..[r] = list[r].copyWith(
                removed: false,
                amountCents: value.amountCents,
                dueDay: () => value.dueDay,
              ),
        },
        _Updated(:final value) => [...list]..[at] = value,
        // A category never saved just goes; a saved one is marked removed
        // so the save can take it out of the plan from this month.
        _Removed() when category?.id == null => [...list]..removeAt(at),
        _Removed() => [...list]..[at] = category!.copyWith(removed: true),
      };
    });
  }

  void _reorder(BudgetGroup group, int from, int to) {
    _edit((list) {
      final visible = list
          .where((c) => c.group == group && !c.removed)
          .toList();
      final moved = visible.removeAt(from);
      visible.insert(to, moved);
      return [
        ...list.where((c) => c.group != group),
        ...visible,
        ...list.where((c) => c.group == group && c.removed),
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(viewedMonthProvider);
    // Another month, picked here or on Home, starts a fresh draft.
    ref.listen(viewedMonthProvider, (_, _) {
      setState(() {
        _saved = _draft = null;
        _reordering = false;
        _saveError = null;
      });
      _reportChanges();
    });
    // Keeps the count alive for as long as this screen is.
    ref.watch(budgetChangesProvider);
    final data = ref.watch(budgetPlanProvider(month));
    if (data.value case final loaded? when !identical(loaded, _saved)) {
      _saved = _draft = loaded;
    }
    final draft = _draft;
    final changes = _changes;
    final group = _group;

    return PopScope(
      canPop: group == null && !_reordering && changes == 0 && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          body: Stack(
            children: [
              SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TopBar(
                      // The overview is a tab, so only a group has a back.
                      onBack: group == null ? null : _back,
                      enabled: !_saving,
                    ),
                    PastMonthRow(enabled: !_saving),
                    Expanded(
                      child: MonthTurn(
                        month: month,
                        ready: draft != null || data.hasError,
                        child: AnimatedSwitcher(
                          duration: Motion.fast,
                          // The skeleton clears faster than the plan fades in.
                          reverseDuration: Motion.exit,
                          switchInCurve: Motion.easeOut,
                          child: switch (data) {
                            _ when draft != null => SingleChildScrollView(
                              key: const ValueKey('plan'),
                              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                              child: _Switch(
                                child: group == null
                                    ? _Overview(
                                        key: const ValueKey('overview'),
                                        plan: draft,
                                        onGroup: (g) =>
                                            setState(() => _group = g),
                                      )
                                    : _GroupView(
                                        key: ValueKey(group),
                                        plan: draft,
                                        group: group,
                                        reordering: _reordering,
                                        onToggleReorder: () => setState(
                                          () => _reordering = !_reordering,
                                        ),
                                        onOpen: (c) => _openCategory(group, c),
                                        onReorder: (from, to) =>
                                            _reorder(group, from, to),
                                      ),
                              ),
                            ),
                            // A retry shows the skeleton, so the tap visibly
                            // did something.
                            AsyncValue(:final error?, isLoading: false) =>
                              _LoadError(
                                key: const ValueKey('error'),
                                message: error is FinanceFailure
                                    ? error.message
                                    : "Couldn't load the budget. Try again.",
                                onRetry: () =>
                                    ref.invalidate(budgetPlanProvider(month)),
                              ),
                            _ => SingleChildScrollView(
                              key: const ValueKey('loading'),
                              physics: const NeverScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                              child: _OverviewSkeleton(
                                onRetry: () =>
                                    ref.invalidate(budgetPlanProvider(month)),
                              ),
                            ),
                          },
                        ),
                      ),
                    ),
                    // Save only shows while there is something to save (a
                    // failed save keeps its edits); Done always shows in a group.
                    AnimatedSwitcher(
                      duration: Motion.fast,
                      switchInCurve: Motion.easeOut,
                      switchOutCurve: Motion.easeOut,
                      transitionBuilder: (child, animation) {
                        final fade = FadeTransition(
                          opacity: animation,
                          child: child,
                        );
                        if (Motion.reduced(context)) return fade;
                        return SizeTransition(
                          sizeFactor: animation,
                          axisAlignment: 1,
                          child: fade,
                        );
                      },
                      child: switch (draft) {
                        null => const SizedBox.shrink(key: ValueKey('none')),
                        _ when group != null => _Footer(
                          key: const ValueKey('done'),
                          error: null,
                          label: 'Done',
                          saving: _saving,
                          onPressed: _back,
                        ),
                        _ when changes > 0 => _Footer(
                          key: const ValueKey('save'),
                          error: _saveError,
                          label: 'Save ${_count(changes, 'change')}',
                          saving: _saving,
                          onPressed: _save,
                        ),
                        _ => const SizedBox.shrink(key: ValueKey('none')),
                      },
                    ),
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

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onBack, required this.enabled});

  /// Null on the overview.
  final VoidCallback? onBack;

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          if (onBack case final back?)
            IconButton(
              tooltip: 'Back to budget',
              color: AppColors.ink,
              icon: const Icon(Icons.arrow_back),
              onPressed: back,
            )
          else
            const SizedBox(width: 48),
          Expanded(
            child: Center(child: MonthPill(enabled: enabled)),
          ),
          // Balances the back button so the pill sits centred.
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    return AnimatedSwitcher(
      duration: Motion.medium,
      reverseDuration: Motion.fast,
      switchInCurve: Motion.easeOut,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: reduced
            ? child
            : SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.02),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
      ),
      child: child,
    );
  }
}

class _Overview extends ConsumerWidget {
  const _Overview({super.key, required this.plan, required this.onGroup});

  final BudgetPlan plan;
  final ValueChanged<BudgetGroup> onGroup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final income = plan.incomeCents;
    final left = plan.leftToAssignCents;
    // Someone who chose to set their own plan has nothing out yet.
    final showHint =
        !ref.watch(budgetHintDismissedProvider) &&
        BudgetPlan.outGroups.every((g) => plan.inGroup(g).isEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        _SpinIn(
          builder: (intro) => _Donut(
            intro: intro,
            label: 'Income by group',
            slices: [
              for (final g in BudgetPlan.outGroups)
                _Slice(
                  name: groupName(g),
                  cents: plan.groupCents(g),
                  color: groupColor(g),
                  onTap: () => onGroup(g),
                ),
              if (left > 0)
                _Slice(
                  name: 'Not assigned',
                  cents: left,
                  color: ChartColors.unassigned,
                ),
            ],
            title: left < 0 ? 'Over-planned' : 'Left to assign',
            value: formatMoney(left),
            valueColor: left < 0 ? AppColors.seal : AppColors.ink,
            caption: income > 0
                ? 'of ${formatMoney(income)}'
                : 'Add income to start',
          ),
        ),
        const SizedBox(height: 8),
        _GroupHint(
          show: showHint,
          onClose: ref.read(budgetHintDismissedProvider.notifier).dismiss,
        ),
        const SizedBox(height: 12),
        for (final g in [BudgetGroup.income, ...BudgetPlan.outGroups])
          _Row(
            color: groupColor(g),
            name: groupName(g),
            detail: plan.inGroup(g).isEmpty
                ? 'Nothing yet'
                : g == BudgetGroup.income
                ? 'Coming in'
                : shareOfIncome(plan.groupCents(g), income),
            amount: formatMoney(plan.groupCents(g)),
            onTap: () => onGroup(g),
          ),
      ],
    );
  }
}

class _GroupHint extends StatelessWidget {
  const _GroupHint({required this.show, required this.onClose});

  final bool show;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduced = Motion.reduced(context);
    return AnimatedSwitcher(
      duration: Motion.fast,
      switchInCurve: Motion.easeOut,
      switchOutCurve: Motion.easeOut,
      transitionBuilder: (child, animation) {
        final fade = FadeTransition(opacity: animation, child: child);
        return reduced
            ? fade
            : SizeTransition(sizeFactor: animation, child: fade);
      },
      child: !show
          ? const SizedBox(key: ValueKey('no-hint'), width: double.infinity)
          : Container(
              key: const ValueKey('hint'),
              padding: const EdgeInsets.only(left: 16),
              decoration: BoxDecoration(
                color: NightColors.card,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Tap a group to add what you pay or spend on.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.inkSoft,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hide hint',
                    color: AppColors.inkSoft,
                    constraints: const BoxConstraints.tightFor(
                      width: 48,
                      height: 48,
                    ),
                    icon: const Icon(Icons.close),
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
    );
  }
}

class _OverviewSkeleton extends StatelessWidget {
  const _OverviewSkeleton({required this.onRetry});

  final VoidCallback onRetry;

  static const _rows = [
    (64.0, 84.0),
    (80.0, 72.0),
    (56.0, 80.0),
    (72.0, 68.0),
    (48.0, 76.0),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Skeleton(
      label: 'Loading the budget',
      onRetry: onRetry,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          // Sized like _Donut, so the ring stays put when the plan arrives.
          LayoutBuilder(
            builder: (context, constraints) {
              final size = math.min(280.0, constraints.maxWidth);
              final stroke = size * 22 / 240;
              final radius = size * 80 / 240;
              final hole = size - 2 * (radius + stroke / 2);
              return Center(
                child: SizedBox.square(
                  dimension: size,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: Size.square(size),
                        painter: _DonutPainter(
                          values: const [],
                          colors: const [],
                          radius: radius,
                          stroke: stroke,
                        ),
                      ),
                      SizedBox(
                        width: hole * 0.86,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SkeletonText(
                              style: text.bodyMedium,
                              width: 84,
                              alignment: Alignment.center,
                            ),
                            SkeletonText(
                              style: text.headlineSmall,
                              width: 120,
                              alignment: Alignment.center,
                            ),
                            SkeletonText(
                              style: text.bodySmall,
                              width: 72,
                              alignment: Alignment.center,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          for (final (name, amount) in _rows)
            Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: NightColors.rule)),
              ),
              child: Row(
                children: [
                  const SkeletonBox(width: 12, height: 12, radius: 3),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonText(style: text.bodyLarge, width: name),
                        SkeletonText(style: text.bodySmall, width: 60),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SkeletonText(style: text.titleMedium, width: amount),
                  // Where the chevron will be.
                  const SizedBox(width: 28),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _GroupView extends StatelessWidget {
  const _GroupView({
    super.key,
    required this.plan,
    required this.group,
    required this.reordering,
    required this.onToggleReorder,
    required this.onOpen,
    required this.onReorder,
  });

  final BudgetPlan plan;
  final BudgetGroup group;
  final bool reordering;
  final VoidCallback onToggleReorder;

  /// Null adds a new category.
  final ValueChanged<PlanCategory?> onOpen;
  final void Function(int from, int to) onReorder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = plan.inGroup(group);
    final total = plan.groupCents(group);
    final name = groupName(group);
    final colors = [
      for (final i in Iterable<int>.generate(items.length))
        categoryShade(group, i),
    ];

    Widget row(int i, {Key? key}) {
      final c = items[i];
      return _Row(
        key: key,
        color: colors[i],
        name: c.name,
        detail: c.dueDay == null ? null : 'Due the ${ordinal(c.dueDay!)}',
        amount: formatMoney(c.amountCents),
        onTap: reordering ? null : () => onOpen(c),
        trailing: reordering
            ? ReorderableDragStartListener(
                index: i,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(Icons.drag_handle, color: AppColors.inkSoft),
                ),
              )
            : null,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(name, style: theme.textTheme.headlineLarge)),
            if (items.length > 1)
              TextButton(
                onPressed: onToggleReorder,
                child: Text(reordering ? 'Done' : 'Reorder'),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          group == BudgetGroup.income
              ? 'Everything coming in each month'
              : shareOfIncome(total, plan.incomeCents),
          style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.inkSoft),
        ),
        const SizedBox(height: 16),
        _Donut(
          label: '$name by category',
          slices: [
            for (final (i, c) in items.indexed)
              _Slice(
                name: c.name,
                cents: c.amountCents,
                color: colors[i],
                onTap: reordering ? null : () => onOpen(c),
              ),
          ],
          // The group's name is already the heading: just its total here.
          value: formatMoney(total),
          valueColor: AppColors.ink,
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Nothing in $name yet.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: AppColors.inkSoft,
              ),
            ),
          )
        else if (reordering)
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: items.length,
            onReorderItem: onReorder,
            proxyDecorator: (child, _, _) =>
                Material(color: NightColors.card, child: child),
            itemBuilder: (context, i) => row(i, key: ObjectKey(items[i])),
          )
        else
          for (final i in Iterable<int>.generate(items.length)) row(i),
        if (!reordering)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => onOpen(null),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 48),
              ),
              icon: const Icon(Icons.add),
              label: Text('Add to $name'),
            ),
          ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.color,
    required this.name,
    required this.detail,
    required this.amount,
    required this.onTap,
    this.trailing,
  });

  final Color color;
  final String name;
  final String? detail;
  final String amount;
  final VoidCallback? onTap;

  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amountText = Text(amount, style: theme.textTheme.titleMedium);
    // At large text a long amount would squeeze the name to nothing, so it
    // moves under the name instead of being cut.
    final stacked = MediaQuery.textScalerOf(context).scale(16) > 24;
    final d = detail;

    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: NightColors.rule)),
          ),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (d != null) Text(d, style: theme.textTheme.bodySmall),
                    if (stacked)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: amountText,
                      ),
                  ],
                ),
              ),
              if (!stacked) ...[const SizedBox(width: 12), amountText],
              trailing ??
                  (onTap == null
                      ? const SizedBox.shrink()
                      : const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(
                            Icons.chevron_right,
                            color: AppColors.inkSoft,
                          ),
                        )),
            ],
          ),
        ),
      ),
    );
  }
}

class _Slice {
  const _Slice({
    required this.name,
    required this.cents,
    required this.color,
    this.onTap,
  });

  final String name;
  final int cents;
  final Color color;
  final VoidCallback? onTap;
}

/// Runs the overview donut's spin-in once per app launch. Coming back from a
/// group, changing month or saving never replays it.
class _SpinIn extends StatefulWidget {
  const _SpinIn({required this.builder});

  final Widget Function(Animation<double> intro) builder;

  static bool played = false;

  @override
  State<_SpinIn> createState() => _SpinInState();
}

class _SpinInState extends State<_SpinIn> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.spinIn,
  );

  @override
  void initState() {
    super.initState();
    if (_SpinIn.played) {
      _controller.value = 1;
    } else {
      _SpinIn.played = true;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_controller);
}

/// The rows below do the same as tapping a slice, for anyone who can't hit a
/// sliver.
class _Donut extends StatelessWidget {
  const _Donut({
    required this.label,
    required this.slices,
    required this.value,
    required this.valueColor,
    this.title,
    this.caption,
    this.intro,
  });

  final String label;
  final List<_Slice> slices;
  final String value;
  final String? title, caption;
  final Color valueColor;

  /// 0 to 1 over [Motion.spinIn]: the ring turns in from behind as it draws
  /// clockwise, then the figure fades in. Reduced motion only fades.
  final Animation<double>? intro;

  static const _turn = -200 * math.pi / 180;
  static const _startScale = 0.86;

  /// Words wrap onto a second line; a single word shrinks instead of breaking.
  static Widget _title(ThemeData theme, String title) {
    final oneWord = !title.contains(' ');
    final text = Text(
      title,
      textAlign: TextAlign.center,
      maxLines: oneWord ? 1 : 2,
      style: theme.textTheme.bodyMedium,
    );
    return oneWord ? FittedBox(fit: BoxFit.scaleDown, child: text) : text;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduced = Motion.reduced(context);
    final intro = this.intro;
    final ring = intro?.drive(
      CurveTween(curve: reduced ? const Interval(0, 0.3) : Motion.easeOut),
    );
    final figure = intro?.drive(
      CurveTween(
        curve: reduced
            ? const Interval(0, 0.3)
            : const Interval(0.35, 0.73, curve: Motion.easeOut),
      ),
    );
    final shown = [
      for (final s in slices)
        if (s.cents > 0) s,
    ];
    final described = [
      for (final s in shown) '${s.name} ${formatMoney(s.cents)}',
    ].join(', ');

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = math.min(280.0, constraints.maxWidth);
        final stroke = size * 22 / 240;
        final hole = size - 2 * (size * 80 / 240 + stroke / 2);
        final radius = size * 80 / 240;

        return Center(
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Semantics(
                  // The figure in the middle is read here, after the ring:
                  // an empty node of its own never reaches TalkBack.
                  label: [
                    shown.isEmpty
                        ? '$label: nothing yet'
                        : '$label: $described',
                    [title ?? 'Total', value, ?caption].join(', '),
                  ].join('. '),
                  image: true,
                  child: GestureDetector(
                    onTapUp: (details) {
                      final i = _hit(
                        details.localPosition,
                        size,
                        radius,
                        stroke,
                      );
                      if (i != null) shown[i].onTap?.call();
                    },
                    child: _intro(
                      ring,
                      reduced,
                      CustomPaint(
                        size: Size.square(size),
                        painter: _DonutPainter(
                          values: [for (final s in shown) s.cents],
                          colors: [for (final s in shown) s.color],
                          radius: radius,
                          stroke: stroke,
                          reveal: reduced ? null : ring,
                        ),
                      ),
                    ),
                  ),
                ),
                ExcludeSemantics(
                  child: _fade(
                    figure,
                    SizedBox(
                      width: hole * 0.86,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (title case final title?) _title(theme, title),
                          // Never truncate an amount: shrink it to fit.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              value,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontFamily: AppFonts.sans,
                                fontWeight: FontWeight.w700,
                                fontFeatures: AppFonts.tabular,
                                color: valueColor,
                              ),
                            ),
                          ),
                          // "of $2,000.00" never breaks inside the amount:
                          // one line, shrunk to fit at large text.
                          if (caption case final caption?)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                caption,
                                maxLines: 1,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _fade(Animation<double>? t, Widget child) =>
      t == null ? child : FadeTransition(opacity: t, child: child);

  /// Turns the ring in from [_turn] and up from [_startScale]; the painter
  /// draws it round at the same pace.
  static Widget _intro(Animation<double>? t, bool reduced, Widget ring) {
    if (t == null || reduced) return _fade(t, ring);
    return AnimatedBuilder(
      animation: t,
      builder: (context, child) => Transform.rotate(
        angle: _turn * (1 - t.value),
        child: Transform.scale(
          scale: _startScale + (1 - _startScale) * t.value,
          child: child,
        ),
      ),
      child: ring,
    );
  }

  int? _hit(Offset p, double size, double radius, double stroke) {
    final d = p - Offset(size / 2, size / 2);
    if ((d.distance - radius).abs() > stroke) return null;
    final total = slices
        .where((s) => s.cents > 0)
        .fold(0, (t, s) => t + s.cents);
    if (total == 0) return null;
    // Clockwise from 12 o'clock, 0 to 1.
    final turn = ((math.atan2(d.dy, d.dx) + math.pi / 2) / (2 * math.pi)) % 1;
    var acc = 0.0;
    final shown = [
      for (final s in slices)
        if (s.cents > 0) s,
    ];
    for (final (i, s) in shown.indexed) {
      acc += s.cents / total;
      if (turn <= acc) return i;
    }
    return null;
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.values,
    required this.colors,
    required this.radius,
    required this.stroke,
    this.reveal,
  }) : super(repaint: reveal);

  final List<int> values;
  final List<Color> colors;
  final double radius, stroke;

  /// How much of the ring is drawn, clockwise from 12 o'clock; null is all.
  final Animation<double>? reveal;

  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final limit = (reveal?.value ?? 1).clamp(0.0, 1.0) * 2 * math.pi;
    if (limit <= 0) return;
    const top = -math.pi / 2;
    if (limit >= 2 * math.pi) {
      canvas.drawCircle(center, radius, paint..color = ChartColors.track);
    } else {
      canvas.drawArc(rect, top, limit, false, paint..color = ChartColors.track);
    }

    final total = values.fold(0, (t, v) => t + v);
    if (total == 0) return;
    final gap = values.length > 1 ? _gap / radius : 0.0;
    var start = top;
    for (final (i, v) in values.indexed) {
      final sweep = v / total * 2 * math.pi;
      // A sliver too thin for the gap still shows as a hairline.
      final drawn = sweep > gap * 2
          ? sweep - gap
          : math.min(sweep, 1.5 / radius);
      final room = limit - (start - top);
      if (room <= 0) break;
      canvas.drawArc(
        rect,
        start,
        math.min(drawn, room),
        false,
        paint..color = colors[i],
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.reveal != reveal ||
      old.radius != radius ||
      old.stroke != stroke ||
      !_listEquals(old.values, values) ||
      !_listEquals(old.colors, colors);

  static bool _listEquals<T>(List<T> a, List<T> b) =>
      a.length == b.length &&
      Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);
}

class _Footer extends StatelessWidget {
  const _Footer({
    super.key,
    required this.error,
    required this.label,
    required this.saving,
    required this.onPressed,
  });

  final String label;
  final String? error;
  final bool saving;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = error;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (e != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline, color: AppColors.seal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    e,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.seal,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed: saving ? null : onPressed,
            child: AnimatedSwitcher(
              duration: Motion.fast,
              child: saving
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: NightColors.ground,
                      ),
                    )
                  : Text(label),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.seal),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}

sealed class _SheetResult {
  const _SheetResult();
}

class _Updated extends _SheetResult {
  const _Updated(this.value);

  final PlanCategory value;
}

class _Removed extends _SheetResult {
  const _Removed();
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({
    required this.group,
    required this.category,
    required this.month,
    required this.past,
    required this.others,
  });

  final BudgetGroup group;
  final PlanCategory? category;
  final DateTime month;
  final bool past;

  /// So a second one with the same name can't be added.
  final List<String> others;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  late final _name = TextEditingController(text: widget.category?.name);
  late final _amount = TextEditingController(
    text: switch (widget.category) {
      final c? => GroupThousands.group(moneyInput(c.amountCents)),
      null => '',
    },
  );
  late final _due = TextEditingController(
    text: widget.category?.dueDay?.toString(),
  );
  // Rebuilds on focus so the pencil can hide while the amount is edited.
  late final _amountCursor = EndCursor(
    _amount,
    onFocusChange: () {
      if (mounted) setState(() {});
    },
  );
  late final _nameCursor = EndCursor(_name);
  late final _dueCursor = EndCursor(_due);
  FocusNode get _amountFocus => _amountCursor.focus;
  String? _nameError, _amountError, _dueError;
  late var _icon = widget.category?.icon ?? defaultIcon(widget.group);

  bool get _hasDue =>
      widget.group == BudgetGroup.bills || widget.group == BudgetGroup.debt;

  /// A past month's edit stays in that month, so there's nothing to repeat:
  /// the day is a plain field there.
  bool get _canRepeat => _hasDue && !widget.past;
  bool get _showsDue => _canRepeat ? _everyMonth : _hasDue;
  final _dueField = GlobalKey();
  late var _everyMonth = _canRepeat && widget.category?.dueDay != null;

  void _setEveryMonth(bool on) {
    setState(() {
      _everyMonth = on;
      if (!on) _dueError = null;
    });
    if (on) _dueCursor.focus.requestFocus();
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _due.dispose();
    _amountCursor.dispose();
    _nameCursor.dispose();
    _dueCursor.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    final cents = _amount.text.trim().isEmpty ? 0 : parseMoney(_amount.text);
    final dueText = _due.text.trim();
    final due = _showsDue ? int.tryParse(dueText) : null;
    final dueNeeded = _everyMonth || (_showsDue && dueText.isNotEmpty);
    final taken = widget.others.where((o) => sameName(o, name)).firstOrNull;
    setState(() {
      _nameError = name.isEmpty
          ? 'Give it a name.'
          : taken != null
          ? 'You already have $taken. Pick another name.'
          : null;
      _amountError = cents == null
          ? r'Enter an amount like 120 or 45.50, up to $99,999.99.'
          : null;
      _dueError = dueNeeded && (due == null || due < 1 || due > 31)
          ? _everyMonth
                ? 'Pick a day from 1 to 31.'
                : 'Pick a day from 1 to 31, or leave it empty.'
          : null;
    });
    if (_nameError != null || _amountError != null || _dueError != null) {
      if (_dueError != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final field = _dueField.currentContext;
          if (field != null && field.mounted) {
            // The error line starts out behind the keyboard at large text.
            Scrollable.ensureVisible(
              field,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            );
          }
        });
      }
      return;
    }
    final c = widget.category;
    Navigator.of(context).pop(
      _Updated(
        c == null
            ? PlanCategory(
                newId: newId(),
                group: widget.group,
                name: name,
                icon: _icon,
                amountCents: cents!,
                dueDay: due,
              )
            : c.copyWith(
                name: name,
                icon: _icon,
                amountCents: cents,
                dueDay: () => due,
              ),
      ),
    );
  }

  Widget _dueDayField() {
    final field = _showsDue
        ? _SheetField(
            key: _dueField,
            label: 'Due day',
            cursor: _dueCursor,
            controller: _due,
            error: _dueError,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _done(),
          )
        : const SizedBox(width: double.infinity);
    if (Motion.reduced(context)) return field;
    return AnimatedSize(
      duration: Motion.medium,
      curve: Motion.easeOut,
      alignment: Alignment.topCenter,
      child: field,
    );
  }

  Widget _amountRow(TextStyle style, double maxWidth) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Outside the field so it shows even while the field is empty.
        Text(r'$', style: style),
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: 32, maxWidth: maxWidth),
          // The field shows only digits, so screen readers get its name.
          child: IntrinsicWidth(
            child: Semantics(
              label: 'Monthly amount in dollars',
              child: _amountField(style),
            ),
          ),
        ),
        // Only an invitation to edit: gone while the amount is being edited.
        if (!_amountFocus.hasFocus)
          IconButton(
            tooltip: 'Edit amount',
            onPressed: _amountFocus.requestFocus,
            icon: const Icon(Icons.edit_outlined),
          ),
      ],
    );
  }

  Widget _amountField(TextStyle style) {
    return TextField(
      key: const ValueKey('amount'),
      controller: _amount,
      focusNode: _amountFocus,
      onTap: _amountCursor.onTap,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        const GroupThousands(),
      ],
      textInputAction: TextInputAction.next,
      textAlign: TextAlign.center,
      style: style,
      decoration: InputDecoration(
        filled: false,
        isDense: true,
        contentPadding: EdgeInsets.zero,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        hintText: '0',
        hintStyle: style.copyWith(color: AppColors.inkMuted),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.category;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            c?.name ?? 'New in ${groupName(widget.group)}',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 20),
          // The amount is the point of the sheet: big and centred, with a
          // pencil that puts the cursor in it.
          LayoutBuilder(
            builder: (context, constraints) => ListenableBuilder(
              listenable: _amount,
              builder: (context, _) {
                // Never cut an amount short: the type shrinks until the
                // whole of it fits beside the pencil.
                final room = constraints.maxWidth - 56;
                final full = theme.textTheme.displayLarge!.copyWith(
                  color: AppColors.ink,
                );
                final width = (TextPainter(
                  text: TextSpan(
                    text: '\$${_amount.text.isEmpty ? '0' : _amount.text}',
                    style: full,
                  ),
                  textDirection: TextDirection.ltr,
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout()).width;
                final style = width <= room
                    ? full
                    : full.copyWith(fontSize: full.fontSize! * room / width);
                return _amountRow(style, room);
              },
            ),
          ),
          Text(
            widget.past
                ? '${monthLong(widget.month)} only'
                : 'Each month, from ${monthName(widget.month)}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: NightColors.note,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (_amountError case final error?) ...[
            const SizedBox(height: 8),
            Text(
              error,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.seal),
            ),
          ],
          const SizedBox(height: 24),
          _SheetField(
            label: 'Name',
            cursor: _nameCursor,
            controller: _name,
            autofocus: c == null,
            error: _nameError,
            maxLength: PlanCategory.maxNameLength,
            textCapitalization: TextCapitalization.words,
            textInputAction: _showsDue
                ? TextInputAction.next
                : TextInputAction.done,
            // "Next" alone would stop on the switch row.
            onSubmitted: (_) =>
                _showsDue ? _dueCursor.focus.requestFocus() : _done(),
          ),
          if (_hasDue) ...[
            if (_canRepeat)
              EveryMonthRow.sheet(on: _everyMonth, onChanged: _setEveryMonth),
            _dueDayField(),
          ],
          // Only expenses pick; every other group keeps its own icon.
          if (widget.group == BudgetGroup.expenses)
            _IconField(
              color: groupColor(widget.group),
              selected: _icon,
              // Tapping the chosen one again goes back to Other.
              onPick: (icon) => setState(
                () => _icon = icon == _icon ? defaultIcon(widget.group) : icon,
              ),
            ),
          // Unlike the amount, the name and icon live on the category itself,
          // so renaming one also renames it in every past month.
          if (c != null) ...[
            Padding(
              // Lines up with the field labels above.
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
              child: Text(
                widget.group == BudgetGroup.expenses
                    ? 'Name and icon change in every month.'
                    : 'The name changes in every month.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: NightColors.note,
                ),
              ),
            ),
          ],
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _done,
            child: Text(c == null ? 'Add' : 'Save'),
          ),
          if (c != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(const _Removed()),
              child: const Text('Remove from budget'),
            ),
          ],
        ],
      ),
    );
  }
}

/// "› Icon": closed it's one quiet row; open, the everyday icons sit under
/// it five to a row, the chosen one filled in the group's colour.
class _IconField extends StatefulWidget {
  const _IconField({
    required this.color,
    required this.selected,
    required this.onPick,
  });

  final Color color;
  final CategoryIcon selected;
  final ValueChanged<CategoryIcon> onPick;

  @override
  State<_IconField> createState() => _IconFieldState();
}

class _IconFieldState extends State<_IconField>
    with SingleTickerProviderStateMixin {
  var _open = false;

  // Opening: the space grows while the first row fades and scales up, and
  // the second starts a stagger later. Closing is the same, in reverse.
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduced = Motion.reduced(context);
    // Kept in the tree until it has finished closing.
    final grid = AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => _controller.isDismissed
          ? const SizedBox(width: double.infinity)
          : child!,
      child: _grid(reduced),
    );

    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            label: 'Icon, ${categoryIconLabel(widget.selected)}',
            excludeSemantics: true,
            onTap: _toggle,
            // No ripple: the chevron turning is the feedback.
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Row(
                  children: [
                    // Turns a quarter to point down; under reduced motion
                    // it just changes.
                    if (reduced)
                      Icon(
                        _open ? Icons.expand_more : Icons.chevron_right,
                        color: AppColors.inkSoft,
                      )
                    else
                      AnimatedRotation(
                        turns: _open ? 0.25 : 0,
                        duration: Motion.disclosure,
                        curve: Motion.easeOut,
                        child: const Icon(
                          Icons.chevron_right,
                          color: AppColors.inkSoft,
                        ),
                      ),
                    const SizedBox(width: 8),
                    Text(
                      'Icon',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Under reduced motion the space just opens; the icons still fade.
          if (reduced)
            grid
          else
            SizeTransition(
              sizeFactor: _rows.first,
              alignment: Alignment.topCenter,
              child: grid,
            ),
        ],
      ),
    );
  }

  Widget _grid(bool reduced) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: LayoutBuilder(
        builder: (context, box) {
          const gap = 8.0;
          final size = (box.maxWidth - gap * 4) / 5;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final (i, icon) in CategoryIcon.everyday.indexed)
                _enter(
                  _rows[math.min(i ~/ 5, 1)],
                  reduced,
                  _IconChoice(
                    icon: icon,
                    size: size,
                    color: widget.color,
                    selected: icon == widget.selected,
                    onTap: () => widget.onPick(icon),
                  ),
                ),
            ],
          );
        },
      ),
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

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.icon,
    required this.size,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final CategoryIcon icon;
  final double size;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: categoryIconLabel(icon),
      excludeSemantics: true,
      onTap: onTap,
      // No ripple: the square filling with colour is the feedback.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.fast,
          curve: Motion.easeOut,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: selected ? color : NightColors.rule,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            categoryIcon(icon),
            size: math.min(size * 0.5, 26),
            color: selected ? AppColors.ink : AppColors.inkSoft,
          ),
        ),
      ),
    );
  }
}

class _SheetField extends StatelessWidget {
  const _SheetField({
    super.key,
    required this.label,
    required this.controller,
    required this.cursor,
    this.error,
    this.autofocus = false,
    this.maxLength,
    this.textCapitalization = TextCapitalization.none,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final EndCursor cursor;
  final String? error;
  final bool autofocus;
  final int? maxLength;
  final TextCapitalization textCapitalization;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    // The label is drawn as decoration, so screen readers get it here.
    return Semantics(label: label, child: _field(Theme.of(context)));
  }

  Widget _field(ThemeData theme) {
    const line = UnderlineInputBorder(
      borderSide: BorderSide(color: NightColors.rule),
    );
    return TextField(
      controller: controller,
      focusNode: cursor.focus,
      onTap: cursor.onTap,
      autofocus: autofocus,
      maxLength: maxLength,
      textCapitalization: textCapitalization,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      textAlign: TextAlign.end,
      style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        filled: false,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
        // The label sits inside the field so tapping it edits the value.
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 4, right: 12),
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.inkSoft,
            ),
          ),
        ),
        prefixIconConstraints: const BoxConstraints(),
        border: line,
        enabledBorder: line,
        focusedBorder: const UnderlineInputBorder(
          borderSide: BorderSide(color: AppColors.ink, width: 2),
        ),
        errorText: error,
        errorMaxLines: 3,
        counterText: '',
      ),
    );
  }
}

Color categoryShade(BudgetGroup group, int index) {
  const steps = [0.0, 0.22, 0.4, 0.55, 0.66, 0.74, 0.8, 0.85];
  final t = steps[math.min(index, steps.length - 1)];
  return Color.lerp(groupColor(group), AppColors.ink, t)!;
}

CategoryIcon defaultIcon(BudgetGroup group) => switch (group) {
  BudgetGroup.income => CategoryIcon.pay,
  BudgetGroup.savings => CategoryIcon.savings,
  BudgetGroup.bills => CategoryIcon.bill,
  BudgetGroup.debt => CategoryIcon.loan,
  BudgetGroup.expenses => CategoryIcon.misc,
};

/// "39% of income"; under 1% reads "<1% of income".
@visibleForTesting
String shareOfIncome(int cents, int incomeCents) {
  if (incomeCents <= 0) return 'No income planned';
  final p = cents / incomeCents * 100;
  return '${p > 0 && p < 1 ? '<1' : p.round()}% of income';
}

/// 1st, 2nd, 3rd, 4th, 11th, 21st.
@visibleForTesting
String ordinal(int n) {
  final teen = n % 100 >= 11 && n % 100 <= 13;
  final suffix = teen
      ? 'th'
      : switch (n % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$n$suffix';
}

String _count(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';
