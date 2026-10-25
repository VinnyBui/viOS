import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/glow_backdrop.dart';
import '../data/finance_providers.dart';
import '../domain/budget_plan.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import 'add_transaction_screen.dart' show groupName;

/// Sets up the monthly plan: what comes in, and the job each dollar has.
///
/// The overview shows income by group in a donut; tapping a group opens it
/// to edit its categories. Edits stay in a draft until Save, and apply from
/// the chosen month on.
class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  /// The first month the owner budgets in the app; earlier months can't
  /// be picked. Later months can't either, past the current one.
  static final firstMonth = DateTime(2026, 11);

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  late DateTime _month;

  /// The latest month that can be picked: this month, or the first budget
  /// month while that's still ahead.
  late final DateTime _lastMonth;

  /// The plan as loaded, and the owner's edits on top of it.
  BudgetPlan? _saved, _draft;

  /// The group being edited; null is the overview.
  BudgetGroup? _group;
  bool _reordering = false;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    final today = ref.read(todayProvider);
    final current = DateTime(today.year, today.month);
    _month = _lastMonth = current.isBefore(BudgetScreen.firstMonth)
        ? BudgetScreen.firstMonth
        : current;
  }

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
  }

  Future<bool> _discardOk() async {
    final n = _changes;
    if (n == 0) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Discard ${_count(n, 'change')}?'),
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

  Future<void> _back() async {
    if (_reordering) return setState(() => _reordering = false);
    if (_group != null) return setState(() => _group = null);
    if (_saving || !await _discardOk() || !mounted) return;
    // Nothing left to keep, so the guard no longer applies.
    setState(() => _draft = _saved);
    Navigator.of(context).pop();
  }

  Future<void> _changeMonth(int delta) async {
    if (_saving || !await _discardOk() || !mounted) return;
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      _saved = _draft = null;
      _reordering = false;
      _saveError = null;
    });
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
    try {
      await ref.read(financeRepositoryProvider).savePlan(_month, edits);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = e is FinanceFailure
            ? e.message
            : "Couldn't save the budget. Try again.";
      });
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
    Navigator.of(context).maybePop();
  }

  Future<void> _openCategory(BudgetGroup group, PlanCategory? category) async {
    final result = await showModalBottomSheet<_SheetResult>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) =>
          _CategorySheet(group: group, category: category, month: _month),
    );
    if (result == null || !mounted) return;
    _edit((list) {
      final at = category == null ? -1 : list.indexOf(category);
      return switch (result) {
        _Updated(:final value) when at < 0 => [...list, value],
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
    final data = ref.watch(budgetPlanProvider(_month));
    // A fresh load (another month, or after saving) starts a new draft.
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
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: GlowBackdrop(),
              ),
              SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TopBar(
                      month: _month,
                      backLabel: group == null ? 'Back' : 'Back to budget',
                      onBack: _back,
                      onMonth: _saving ? null : _changeMonth,
                      canGoBack: _month.isAfter(BudgetScreen.firstMonth),
                      canGoForward: _month.isBefore(_lastMonth),
                    ),
                    Expanded(
                      child: switch (data) {
                        _ when draft != null => SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                          child: _Switch(
                            child: group == null
                                ? _Overview(
                                    key: const ValueKey('overview'),
                                    plan: draft,
                                    onGroup: (g) => setState(() => _group = g),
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
                        AsyncValue(:final error?) => _LoadError(
                          message: error is FinanceFailure
                              ? error.message
                              : "Couldn't load the budget. Try again.",
                          onRetry: () =>
                              ref.invalidate(budgetPlanProvider(_month)),
                        ),
                        _ => const Center(
                          child: SizedBox.square(
                            dimension: 28,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                        ),
                      },
                    ),
                    if (draft != null)
                      _Footer(
                        note: group != null
                            ? changes == 0
                                  ? 'Tap a category to change it.'
                                  : '${_count(changes, 'change')} waiting. '
                                        'Save them from the budget.'
                            : 'Saves from ${monthName(_month)} on. '
                                  'Earlier months keep theirs.',
                        error: group == null ? _saveError : null,
                        label: group != null
                            ? 'Done'
                            : changes == 0
                            ? 'Save budget'
                            : 'Save ${_count(changes, 'change')}',
                        saving: _saving,
                        onPressed: group != null
                            ? _back
                            : changes == 0
                            ? null
                            : _save,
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

/// Back, and the month the plan applies from.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.month,
    required this.backLabel,
    required this.onBack,
    required this.onMonth,
    required this.canGoBack,
    required this.canGoForward,
  });

  final DateTime month;
  final String backLabel;
  final VoidCallback onBack;

  /// Moves the month by -1 or +1; null while saving.
  final ValueChanged<int>? onMonth;

  /// False on the first month the budget can have.
  final bool canGoBack;

  /// False on the current month: future months aren't planned here.
  final bool canGoForward;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final move = onMonth;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: backLabel,
            color: AppColors.ink,
            icon: const Icon(Icons.arrow_back),
            onPressed: onBack,
          ),
          Expanded(
            child: Center(
              child: Container(
                // The same dark wash as Home's month pill, for contrast on
                // the glow.
                decoration: BoxDecoration(
                  color: NightColors.ground.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      color: AppColors.ink,
                      icon: const Icon(Icons.chevron_left),
                      onPressed: move == null || !canGoBack
                          ? null
                          : () => move(-1),
                    ),
                    Flexible(
                      child: Text(
                        monthName(month),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      color: AppColors.ink,
                      icon: const Icon(Icons.chevron_right),
                      onPressed: move == null || !canGoForward
                          ? null
                          : () => move(1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Balances the back button so the pill sits centred.
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

/// Fades between the overview and a group; the group also rises a little.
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

class _Overview extends StatelessWidget {
  const _Overview({super.key, required this.plan, required this.onGroup});

  final BudgetPlan plan;
  final ValueChanged<BudgetGroup> onGroup;

  @override
  Widget build(BuildContext context) {
    final income = plan.incomeCents;
    final left = plan.leftToAssignCents;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        _Donut(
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
          valueColor: left < 0 ? AppColors.seal : Colors.white,
          caption: income > 0
              ? 'of ${formatMoney(income)}'
              : 'Add income to start',
        ),
        const SizedBox(height: 20),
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

  /// Opens a category to edit; null adds a new one.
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
          title: name,
          value: formatMoney(total),
          valueColor: Colors.white,
          caption: _count(items.length, 'category', 'categories'),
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

/// A ledger row: colour key, name and detail, amount, and a way in.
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

  /// Replaces the chevron, e.g. with a drag handle.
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

/// A ring of slices with a figure in the middle. Tapping a slice runs its
/// [onTap]; the rows below do the same for anyone who can't hit a sliver.
class _Donut extends StatelessWidget {
  const _Donut({
    required this.label,
    required this.slices,
    required this.title,
    required this.value,
    required this.valueColor,
    required this.caption,
  });

  final String label;
  final List<_Slice> slices;
  final String title, value, caption;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
        // The ring sits inside the box with the same margin as the mock.
        final radius = size * 80 / 240;

        return Center(
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Semantics(
                  label: shown.isEmpty
                      ? '$label: nothing yet'
                      : '$label: $described',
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
                    child: CustomPaint(
                      size: Size.square(size),
                      painter: _DonutPainter(
                        values: [for (final s in shown) s.cents],
                        colors: [for (final s in shown) s.color],
                        radius: radius,
                        stroke: stroke,
                      ),
                    ),
                  ),
                ),
                ExcludeSemantics(
                  child: SizedBox(
                    width: hole * 0.86,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: theme.textTheme.bodyMedium,
                        ),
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
                        Text(
                          caption,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                // The figure in the middle, read once, after the ring.
                Semantics(label: '$title $value, $caption'),
              ],
            ),
          ),
        );
      },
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
  const _DonutPainter({
    required this.values,
    required this.colors,
    required this.radius,
    required this.stroke,
  });

  final List<int> values;
  final List<Color> colors;
  final double radius, stroke;

  /// Ground showing between neighbouring slices, in logical px.
  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, radius, paint..color = ChartColors.track);

    final total = values.fold(0, (t, v) => t + v);
    if (total == 0) return;
    final gap = values.length > 1 ? _gap / radius : 0.0;
    var start = -math.pi / 2;
    for (final (i, v) in values.indexed) {
      final sweep = v / total * 2 * math.pi;
      // A sliver too thin for the gap still shows as a hairline.
      final drawn = sweep > gap * 2
          ? sweep - gap
          : math.min(sweep, 1.5 / radius);
      canvas.drawArc(rect, start, drawn, false, paint..color = colors[i]);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.radius != radius ||
      old.stroke != stroke ||
      !_listEquals(old.values, values) ||
      !_listEquals(old.colors, colors);

  static bool _listEquals<T>(List<T> a, List<T> b) =>
      a.length == b.length &&
      Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);
}

/// The note on what saving does, any save error, and the one action.
class _Footer extends StatelessWidget {
  const _Footer({
    required this.note,
    required this.error,
    required this.label,
    required this.saving,
    required this.onPressed,
  });

  final String note, label;
  final String? error;
  final bool saving;
  final VoidCallback? onPressed;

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
          Text(
            note,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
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
  const _LoadError({required this.message, required this.onRetry});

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

/// Edits one category, or adds one when [category] is null.
class _CategorySheet extends StatefulWidget {
  const _CategorySheet({
    required this.group,
    required this.category,
    required this.month,
  });

  final BudgetGroup group;
  final PlanCategory? category;
  final DateTime month;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  late final _name = TextEditingController(text: widget.category?.name);
  late final _amount = TextEditingController(
    text: switch (widget.category) {
      final c? => moneyInput(c.amountCents),
      null => '',
    },
  );
  late final _due = TextEditingController(
    text: widget.category?.dueDay?.toString(),
  );
  String? _nameError, _amountError, _dueError;

  bool get _hasDue =>
      widget.group == BudgetGroup.bills || widget.group == BudgetGroup.debt;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _due.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    final cents = _amount.text.trim().isEmpty ? 0 : parseMoney(_amount.text);
    final dueText = _due.text.trim();
    final due = dueText.isEmpty ? null : int.tryParse(dueText);
    setState(() {
      _nameError = name.isEmpty ? 'Give it a name.' : null;
      _amountError = cents == null
          ? r'Enter an amount like 120 or 45.50, up to $99,999.99.'
          : null;
      _dueError = dueText.isNotEmpty && (due == null || due < 1 || due > 31)
          ? 'Pick a day from 1 to 31, or leave it empty.'
          : null;
    });
    if (_nameError != null || _amountError != null || _dueError != null) {
      return;
    }
    final c = widget.category;
    Navigator.of(context).pop(
      _Updated(
        c == null
            ? PlanCategory(
                group: widget.group,
                name: name,
                icon: defaultIcon(widget.group),
                amountCents: cents!,
                dueDay: _hasDue ? due : null,
              )
            : c.copyWith(
                name: name,
                amountCents: cents,
                dueDay: () => _hasDue ? due : null,
              ),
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
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            autofocus: c == null,
            maxLength: PlanCategory.maxNameLength,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Name',
              errorText: _nameError,
              errorMaxLines: 3,
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  textInputAction: _hasDue
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onSubmitted: _hasDue ? null : (_) => _done(),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppFonts.tabular,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Each month',
                    prefixText: r'$ ',
                    errorText: _amountError,
                    errorMaxLines: 3,
                  ),
                ),
              ),
              if (_hasDue) ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: 112,
                  child: TextField(
                    controller: _due,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(2),
                    ],
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _done(),
                    decoration: InputDecoration(
                      labelText: 'Due day',
                      errorText: _dueError,
                      errorMaxLines: 3,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (c != null) ...[
            const SizedBox(height: 12),
            Text(
              'Removing takes it out of the plan from '
              '${monthName(widget.month)}. Its past entries stay.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 20),
          // Stacked, not side by side: a third of the row is too narrow for
          // "Remove" at large text.
          FilledButton(
            onPressed: _done,
            child: Text(c == null ? 'Add' : 'Done'),
          ),
          if (c != null) ...[
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).pop(const _Removed()),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.inkSoft,
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('Remove'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Each group's colour in the donut and its rows.
Color groupColor(BudgetGroup group) => switch (group) {
  BudgetGroup.income => NightColors.incomeTile,
  BudgetGroup.savings => ChartColors.savings,
  BudgetGroup.bills => ChartColors.bills,
  BudgetGroup.expenses => ChartColors.expenses,
  BudgetGroup.debt => ChartColors.debt,
};

/// A group's categories are lighter shades of its colour, in order.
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

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// "October 2026".
String monthName(DateTime month) =>
    '${_monthNames[month.month - 1]} ${month.year}';

String _count(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';
