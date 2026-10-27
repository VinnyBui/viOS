import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/glow_backdrop.dart';
import '../../../core/widgets/press_scale.dart';
import '../../../core/widgets/skeleton.dart';
import '../../auth/data/supabase_auth_repository.dart';
import '../data/finance_providers.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import 'category_style.dart';

/// The month at a glance: what's left to spend, each expense category, and
/// the latest transactions.
class FinanceHomeScreen extends ConsumerStatefulWidget {
  const FinanceHomeScreen({super.key});

  @override
  ConsumerState<FinanceHomeScreen> createState() => _FinanceHomeScreenState();
}

class _FinanceHomeScreenState extends ConsumerState<FinanceHomeScreen> {
  static const _recentCount = 5;

  /// Holding the add button opens more ways to log.
  bool _moreOpen = false;

  void _openMore() {
    if (_moreOpen) return;
    HapticFeedback.mediumImpact();
    setState(() => _moreOpen = true);
  }

  void _closeMore() => setState(() => _moreOpen = false);

  /// Entries on their way out: gone from Home before the server confirms,
  /// back if it refuses.
  final _hidden = <String>{};

  Future<void> _open(Transaction t) async {
    final deleted = await context.push<Transaction>(Routes.entry, extra: t);
    if (deleted != null && mounted) _delete(deleted);
  }

  /// Deletes [t] at once and offers Undo, from a swipe or the entry's trash.
  Future<void> _delete(Transaction t) async {
    final c = ref
        .read(financeMonthProvider(_monthOf(t)))
        .value
        ?.category(t.categoryId);
    final place = t.location?.trim() ?? '';
    final name = place.isNotEmpty ? place : c?.name ?? 'No category';
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(financeRepositoryProvider);
    setState(() => _hidden.add(t.id));
    try {
      await repository.deleteTransaction(t.id);
    } catch (e) {
      // A swiped row has to leave the tree before it can come back, even
      // when the failure is instant.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      setState(() => _hidden.remove(t.id));
      _tell(
        messenger,
        e is FinanceFailure ? e.message : "Couldn't delete it. Try again.",
      );
      return;
    }
    if (!mounted) return;
    ref.invalidate(financeMonthProvider(_monthOf(t)));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted ${formatMoney(t.amountCents)} · $name'),
          duration: _undoFor,
          // Screen reader users get as long as they need to reach Undo.
          persist: MediaQuery.accessibleNavigationOf(context),
          action: SnackBarAction(label: 'Undo', onPressed: () => _restore(t)),
        ),
      );
  }

  /// Long enough to notice a slip and reach Undo; not an animation.
  static const _undoFor = Duration(seconds: 5);

  Future<void> _restore(Transaction t) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(financeRepositoryProvider).restoreTransaction(t);
    } catch (e) {
      if (!mounted) return;
      _tell(
        messenger,
        e is FinanceFailure ? e.message : "Couldn't put it back. Try again.",
      );
      return;
    }
    if (!mounted) return;
    setState(() => _hidden.remove(t.id));
    ref.invalidate(financeMonthProvider(_monthOf(t)));
  }

  static DateTime _monthOf(Transaction t) =>
      DateTime(t.date.year, t.date.month);

  void _tell(ScaffoldMessengerState messenger, String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _addEntry(String? category) {
    _closeMore();
    context.push(
      Uri(
        path: Routes.addTransaction,
        queryParameters: {'category': ?category},
      ).toString(),
    );
  }

  void _comingSoon(String what) {
    _closeMore();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what is coming soon.')));
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final month = DateTime(today.year, today.month);
    final data = ref.watch(financeMonthProvider(month));
    // A filter on a category or group that's no longer in the plan reads
    // as "All".
    final value = data.value;
    final filter = switch (ref.watch(homeFilterProvider)) {
      final CategoryFilter f when value?.category(f.categoryId) != null => f,
      final GroupFilter f when value?.inGroup(f.group).isNotEmpty ?? false => f,
      _ => null,
    };
    // The new entry starts on the category being looked at; on a group,
    // the first one still due.
    final entryCategory = switch (filter) {
      CategoryFilter(:final categoryId) => categoryId,
      GroupFilter(:final group) =>
        (value!.unpaid(group).firstOrNull ?? value.inGroup(group).first).id,
      null => null,
    };

    final canAdd = data.hasValue && data.requireValue.hasBudget;

    return PopScope(
      canPop: !_moreOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeMore();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          floatingActionButton: canAdd
              ? _AddButton(
                  open: _moreOpen,
                  onTap: _moreOpen
                      ? _closeMore
                      : () => _addEntry(entryCategory),
                  onHold: _openMore,
                )
              : null,
          // The glow stays put behind the status bar; content scrolls over it
          // and is clipped below the bar so it never runs under the clock.
          body: Stack(
            children: [
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: GlowBackdrop(),
              ),
              SafeArea(
                bottom: false,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _TopBar(month: month),
                      AnimatedSwitcher(
                        duration: Motion.fast,
                        // The skeleton clears faster than the month fades
                        // in, so blocks never sit over the real text.
                        reverseDuration: Motion.exit,
                        switchInCurve: Motion.easeOut,
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.topCenter,
                          children: [...previous, ?current],
                        ),
                        child: switch (data) {
                          AsyncValue(:final value?) => _MonthBody(
                            key: const ValueKey('month'),
                            month: value.without(_hidden),
                            today: today,
                            recentCount: _recentCount,
                            filter: filter,
                            onFilter: ref
                                .read(homeFilterProvider.notifier)
                                .choose,
                            onBudget: () => context.push(Routes.budget),
                            onAnalytics: () => _comingSoon('Analytics'),
                            onOpen: _open,
                            onDelete: _delete,
                          ),
                          // A retry shows the skeleton, so the tap visibly
                          // did something.
                          AsyncValue(:final error?, isLoading: false) =>
                            _ErrorBody(
                              key: const ValueKey('error'),
                              message: error is FinanceFailure
                                  ? error.message
                                  : "Couldn't load this month. Try again.",
                              onRetry: () =>
                                  ref.invalidate(financeMonthProvider(month)),
                            ),
                          _ => _LoadingBody(
                            key: const ValueKey('loading'),
                            onRetry: () =>
                                ref.invalidate(financeMonthProvider(month)),
                          ),
                        },
                      ),
                      // Clears the floating add button and the system bar.
                      SizedBox(
                        height: 96 + MediaQuery.paddingOf(context).bottom,
                      ),
                    ],
                  ),
                ),
              ),
              if (canAdd)
                _MoreMenu(
                  open: _moreOpen,
                  onClose: _closeMore,
                  onSplit: () => _comingSoon('Split a bill'),
                  onEntry: () => _addEntry(entryCategory),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tap to log an entry; hold for more ways to log. Holding buzzes, and
/// screen readers get the hold as a long-press action.
class _AddButton extends StatelessWidget {
  const _AddButton({
    required this.open,
    required this.onTap,
    required this.onHold,
  });

  final bool open;
  final VoidCallback onTap, onHold;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      onLongPressHint: 'More ways to log',
      onLongPress: open ? null : onHold,
      child: GestureDetector(
        onLongPress: open ? null : onHold,
        child: PressScale(
          // A tooltip would claim the long press for itself.
          child: TooltipTheme(
            data: const TooltipThemeData(
              triggerMode: TooltipTriggerMode.manual,
            ),
            child: FloatingActionButton(
              tooltip: open ? 'Close' : 'Add transaction',
              onPressed: onTap,
              child: AnimatedSwitcher(
                duration: Motion.fast,
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: Icon(
                  open ? Icons.close : Icons.add,
                  key: ValueKey(open),
                  size: open ? 24 : 28,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The ways to log behind a held add button, stacked above it over a dim
/// scrim that closes them.
class _MoreMenu extends StatelessWidget {
  const _MoreMenu({
    required this.open,
    required this.onClose,
    required this.onSplit,
    required this.onEntry,
  });

  final bool open;
  final VoidCallback onClose, onSplit, onEntry;

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    // Just above the add button: 16 from the edge, 56 tall.
    final bottom = MediaQuery.paddingOf(context).bottom + 16 + 56 + 16;

    // Only there while open, so nothing hidden lingers for taps or screen
    // readers; it still fades out on close.
    return Positioned.fill(
      child: AnimatedSwitcher(
        duration: Motion.fast,
        reverseDuration: Motion.exit,
        switchInCurve: Motion.easeOut,
        child: !open
            ? const SizedBox.shrink()
            : Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: onClose,
                      child: ColoredBox(
                        color: NightColors.ground.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 16,
                    bottom: bottom,
                    // Rises a few px as it fades in.
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: reduced ? 0 : 8, end: 0),
                      duration: Motion.fast,
                      curve: Motion.easeOut,
                      builder: (context, dy, child) => Transform.translate(
                        offset: Offset(0, dy),
                        child: child,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _MenuButton(
                            icon: Icons.call_split,
                            label: 'Split a bill',
                            onTap: onSplit,
                          ),
                          const SizedBox(height: 12),
                          _MenuButton(
                            icon: Icons.add,
                            label: 'New entry',
                            onTap: onEntry,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NightColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: AppColors.ink),
              const SizedBox(width: 10),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A slim way into one of finance's tools.
class _ToolPill extends StatelessWidget {
  const _ToolPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: Material(
        color: NightColors.card,
        shape: const StadiumBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.fromLTRB(14, 8, 18, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: AppColors.ink),
                const SizedBox(width: 8),
                // Wraps rather than overflows at very large text.
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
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

/// The module (tap to switch, or sign out) and the month.
class _TopBar extends ConsumerWidget {
  const _TopBar({required this.month});

  final DateTime month;

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 24, 0),
      // Side by side when they fit; at very large text the month drops
      // under the title instead of being cut.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Semantics(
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
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.expand_more, color: Colors.white),
                  ],
                ),
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(left: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            // A dark wash, not a light one: the pill sits on the brightest
            // part of the glow, and ink needs the contrast there.
            decoration: BoxDecoration(
              color: NightColors.ground.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Text(
              '${_months[month.month - 1]} ${month.year}',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Every module, to switch between. Only Finance exists so far; sign out
  /// waits at the bottom until there's a settings page for it.
  void _showModules(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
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

class _MonthBody extends StatelessWidget {
  const _MonthBody({
    super.key,
    required this.month,
    required this.today,
    required this.recentCount,
    required this.filter,
    required this.onFilter,
    required this.onBudget,
    required this.onAnalytics,
    required this.onOpen,
    required this.onDelete,
  });

  final FinanceMonth month;
  final DateTime today;
  final int recentCount;

  /// What Recent is narrowed to; null shows everything.
  final HomeFilter? filter;
  final ValueChanged<HomeFilter?> onFilter;
  final VoidCallback onBudget, onAnalytics;
  final ValueChanged<Transaction> onOpen, onDelete;

  @override
  Widget build(BuildContext context) {
    if (!month.hasBudget) return const _NoBudgetBody();

    final theme = Theme.of(context);
    final left = month.leftToSpendCents;
    final colors = CategoryColors(month.categories);
    final filter = this.filter;
    final picked = switch (filter) {
      CategoryFilter(:final categoryId) => month.category(categoryId),
      _ => null,
    };
    final group = switch (filter) {
      GroupFilter(:final group) => group,
      _ => null,
    };
    bool shows(Transaction t) => switch (filter) {
      null => true,
      CategoryFilter(:final categoryId) => t.categoryId == categoryId,
      GroupFilter(:final group) => month.category(t.categoryId)?.group == group,
    };
    final recent = month.newestFirst.where(shows).take(recentCount).toList();
    // Income has nothing to pay, so only money going out lists what's due.
    final due = group == null || group == BudgetGroup.income
        ? const <Category>[]
        : month.unpaid(group);
    final title =
        picked?.name ?? (group == null ? 'Recent' : _groupName(group));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                left < 0 ? 'Over budget' : 'Left to spend',
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 4),
              // Never truncate an amount: shrink it to fit instead.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatMoney(left),
                  style: theme.textTheme.displayLarge?.copyWith(
                    color: left < 0 ? AppColors.seal : Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                monthSummary(month, today),
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: NightColors.note,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _ToolPill(
                    icon: Icons.donut_large,
                    label: 'Budget',
                    onTap: onBudget,
                  ),
                  _ToolPill(
                    icon: Icons.bar_chart_rounded,
                    label: 'Analytics',
                    onTap: onAnalytics,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        _CardRow(
          month: month,
          colors: colors,
          selected: filter,
          onSelect: onFilter,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                switch ((picked, group)) {
                  (final c?, _) =>
                    '${formatMoney(month.spentCents(c.id))} spent this month',
                  (_, final g?) => groupStatus(month, g),
                  _ =>
                    'This week · '
                        '${formatMoney(-month.outThisWeekCents(today))} out',
                },
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 4),
              for (final c in due)
                _DueRow(
                  category: c,
                  paidCents: month.spentCents(c.id),
                  color: colors.of(c),
                  group: group,
                ),
              if (recent.isEmpty && due.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    filter == null
                        ? 'Nothing logged this month yet.'
                        : 'Nothing in $title this month yet.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: AppColors.inkSoft,
                    ),
                  ),
                )
              else
                for (final t in recent)
                  _TransactionRow(
                    transaction: t,
                    category: month.category(t.categoryId),
                    income: month.isIncome(t),
                    colors: colors,
                    onOpen: () => onOpen(t),
                    onDelete: () => onDelete(t),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "7 days to go. Eat Out is $18.40 over, the rest is on track."
@visibleForTesting
String monthSummary(FinanceMonth month, DateTime today) {
  final days = month.daysLeft(today);
  final when = switch (days) {
    0 => 'Last day of the month.',
    1 => '1 day to go.',
    _ => '$days days to go.',
  };
  final over = month.overBudget;
  final status = switch (over.length) {
    0 => 'Everything is on track.',
    1 =>
      '${over.single.name} is '
          '${formatMoney(month.spentCents(over.single.id) - over.single.budgetCents)}'
          ' over, the rest is on track.',
    2 => '${over[0].name} and ${over[1].name} are over budget.',
    _ => '${over.length} categories are over budget.',
  };
  return '$when $status';
}

/// The groups that get a card after the expense cards, in that order.
const _cardGroups = [
  BudgetGroup.bills,
  BudgetGroup.savings,
  BudgetGroup.debt,
  BudgetGroup.income,
];

String _groupName(BudgetGroup group) => switch (group) {
  BudgetGroup.income => 'Income',
  BudgetGroup.savings => 'Savings',
  BudgetGroup.bills => 'Bills',
  BudgetGroup.expenses => 'Expenses',
  BudgetGroup.debt => 'Debt',
};

IconData _groupIcon(BudgetGroup group) => categoryIcon(switch (group) {
  BudgetGroup.income => CategoryIcon.pay,
  BudgetGroup.savings => CategoryIcon.savings,
  BudgetGroup.bills => CategoryIcon.bill,
  BudgetGroup.expenses => CategoryIcon.shopping,
  BudgetGroup.debt => CategoryIcon.loan,
});

/// "paid", "saved" or "in": what reaching the plan is called for [group].
String _groupVerb(BudgetGroup group) => switch (group) {
  BudgetGroup.income => 'in',
  BudgetGroup.savings => 'saved',
  _ => 'paid',
};

/// The line under a group's title: "$1,240.00 paid this month · 2 still
/// due", or for income "$3,200.00 in this month · $800.00 still expected".
@visibleForTesting
String groupStatus(FinanceMonth month, BudgetGroup group) {
  final logged = month.loggedCents(group);
  final head = '${formatMoney(logged)} ${_groupVerb(group)} this month';
  if (group == BudgetGroup.income) {
    final expected = month.plannedCents(group) - logged;
    return expected > 0
        ? '$head · ${formatMoney(expected)} still expected'
        : head;
  }
  final due = month.unpaid(group).length;
  return '$head · ${due == 0 ? 'all done' : '$due still due'}';
}

/// The "All transactions" card, one card per expense category, then a
/// divider and one card per group checked monthly (bills, savings, debt,
/// income). The cards filter Recent: one is always selected.
class _CardRow extends StatelessWidget {
  const _CardRow({
    required this.month,
    required this.colors,
    required this.selected,
    required this.onSelect,
  });

  final FinanceMonth month;
  final CategoryColors colors;
  final HomeFilter? selected;
  final ValueChanged<HomeFilter?> onSelect;

  @override
  Widget build(BuildContext context) {
    final count = month.transactions.length;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      // Cards in a row share the tallest card's height.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Card(
              background: NightColors.rule,
              tile: AppColors.ink,
              icon: Icons.format_list_bulleted,
              iconColor: NightColors.ground,
              name: 'All transactions',
              lines: [
                (count == 1 ? '1 this month' : '$count this month', null),
                ('${formatMoney(-month.outCents)} out', AppColors.ink),
              ],
              selected: selected == null,
              onTap: () => onSelect(null),
            ),
            for (final c in month.expenses) ...[
              const SizedBox(width: 10),
              _expenseCard(c),
            ],
            if (groups.isNotEmpty)
              // Sets the monthly cards apart from the daily ones.
              Container(
                width: 1,
                margin: const EdgeInsets.fromLTRB(17, 8, 7, 8),
                color: NightColors.rule,
              ),
            for (final g in groups) ...[
              const SizedBox(width: 10),
              _groupCard(g),
            ],
          ],
        ),
      ),
    );
  }

  List<BudgetGroup> get groups => [
    for (final g in _cardGroups)
      if (month.inGroup(g).isNotEmpty) g,
  ];

  Widget _expenseCard(Category c) {
    final spent = month.spentCents(c.id);
    final left = c.budgetCents - spent;
    final over = left < 0;
    final filter = CategoryFilter(c.id);
    return _Card(
      background: NightColors.card,
      tile: colors.of(c),
      icon: categoryIcon(c.icon),
      iconColor: Colors.white,
      name: c.name,
      lines: [
        if (over)
          ('${formatMoney(-left)} over', AppColors.seal)
        else
          ('${formatMoney(left)} left of ${formatMoney(c.budgetCents)}', null),
      ],
      selected: selected == filter,
      onTap: () => onSelect(filter),
      progress: _share(spent, c.budgetCents),
      barColor: over ? AppColors.seal : AppColors.inkSoft,
    );
  }

  /// Progress toward the plan. Going past it means overspending on bills,
  /// but good news on savings, debt and income.
  Widget _groupCard(BudgetGroup g) {
    final planned = month.plannedCents(g);
    final logged = month.loggedCents(g);
    final past = logged - planned;
    final income = g == BudgetGroup.income;
    final overspent = past > 0 && g == BudgetGroup.bills;
    final filter = GroupFilter(g);
    return _Card(
      background: NightColors.card,
      tile: groupColor(g),
      icon: _groupIcon(g),
      iconColor: Colors.white,
      name: _groupName(g),
      lines: [
        (
          '${formatMoney(logged)} of ${formatMoney(planned)} ${_groupVerb(g)}',
          income ? AppColors.teal : null,
        ),
        if (overspent)
          ('${formatMoney(past)} over', AppColors.seal)
        else if (past > 0)
          ('${formatMoney(past)} extra', AppColors.teal),
      ],
      selected: selected == filter,
      onTap: () => onSelect(filter),
      progress: _share(logged, planned),
      barColor: overspent
          ? AppColors.seal
          : income || past > 0
          ? AppColors.teal
          : AppColors.inkSoft,
    );
  }

  static double _share(int part, int whole) =>
      whole == 0 ? (part > 0 ? 1 : 0) : (part / whole).clamp(0, 1).toDouble();
}

class _Card extends StatelessWidget {
  const _Card({
    required this.background,
    required this.tile,
    required this.icon,
    required this.iconColor,
    required this.name,
    required this.lines,
    required this.selected,
    required this.onTap,
    this.progress,
    this.barColor = AppColors.inkSoft,
  });

  final bool selected;
  final VoidCallback onTap;

  final Color background, tile, iconColor;
  final IconData icon;
  final String name;

  /// Each line's text, and the colour that emphasises it; null is the
  /// plain soft line.
  final List<(String, Color?)> lines;

  /// Share of the budget spent, 0 to 1; null for no bar.
  final double? progress;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = progress;
    return Semantics(
      button: true,
      selected: selected,
      child: MergeSemantics(
        child: PressScale(
          child: GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: Motion.fast,
              curve: Motion.easeOut,
              width: 148,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(14),
              ),
              // Drawn over the card so selecting never shifts its content.
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  width: 2,
                  color: selected ? AppColors.ink : Colors.transparent,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconTile(
                    color: tile,
                    icon: icon,
                    iconColor: iconColor,
                    size: 40,
                  ),
                  const SizedBox(height: 16),
                  Text(name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  for (final (text, color) in lines)
                    Text(
                      text,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: color ?? AppColors.inkSoft,
                        fontWeight: color == null ? null : FontWeight.w600,
                      ),
                    ),
                  if (p != null) ...[
                    const Spacer(),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: p,
                        minHeight: 3,
                        backgroundColor: NightColors.rule,
                        color: barColor,
                        semanticsLabel: '$name budget used',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({
    required this.transaction,
    required this.category,
    required this.income,
    required this.colors,
    required this.onOpen,
    required this.onDelete,
  });

  final Transaction transaction;
  final Category? category;
  final bool income;
  final CategoryColors colors;

  final VoidCallback onOpen, onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = category;
    final name = c?.name ?? 'No category';
    final location = transaction.location?.trim() ?? '';
    final title = location.isEmpty ? name : location;
    final cents = income ? transaction.amountCents : -transaction.amountCents;

    final amountText = formatMoney(cents, signed: true);
    final amountStyle = theme.textTheme.titleMedium?.copyWith(
      color: income ? AppColors.teal : AppColors.ink,
    );
    final amount = Text(amountText, style: amountStyle);

    // Swiping left uncovers the delete tile; swiping right opens the entry
    // and the row springs back. Screen readers get Delete as an action,
    // since they can't swipe the row.
    return Dismissible(
      key: ValueKey(transaction.id),
      direction: DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          onOpen();
          return false;
        }
        return true;
      },
      // A buzz as the drag passes the point where letting go deletes.
      onUpdate: (details) {
        if (details.reached && !details.previousReached) {
          HapticFeedback.mediumImpact();
        }
      },
      onDismissed: (_) => onDelete(),
      background: const _EditTile(),
      secondaryBackground: const _DeleteTile(),
      child: Semantics(
        // Screen readers already double-tap to activate, so for them it's
        // the usual activation.
        onTap: onOpen,
        onTapHint: 'Change',
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Delete'): onDelete,
        },
        // Opaque, so the delete tile only shows once the row moves.
        child: Material(
          color: NightColors.ground,
          child: _PressIn(
            onTap: onOpen,
            child: MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // A big amount at large text would squeeze the note to nothing,
                    // so it moves under the note instead of being cut.
                    final width = (TextPainter(
                      text: TextSpan(text: amountText, style: amountStyle),
                      textDirection: TextDirection.ltr,
                      textScaler: MediaQuery.textScalerOf(context),
                      maxLines: 1,
                    )..layout()).width;
                    final stacked = width > constraints.maxWidth * 0.45;

                    return Row(
                      crossAxisAlignment: stacked
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        IconTile(
                          color: c == null ? NightColors.rule : colors.of(c),
                          icon: c == null
                              ? Icons.help_outline
                              : categoryIcon(c.icon),
                          iconColor: Colors.white,
                          size: 40,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: theme.textTheme.bodyLarge),
                              if (location.isNotEmpty)
                                Text(name, style: theme.textTheme.bodySmall),
                              if (stacked) ...[
                                const SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: amount,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!stacked) ...[const SizedBox(width: 12), amount],
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PressIn extends StatefulWidget {
  const _PressIn({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_PressIn> createState() => _PressInState();
}

class _PressInState extends State<_PressIn> {
  bool _down = false;
  Offset? _start;

  void _set(bool down) {
    if (mounted && _down != down) setState(() => _down = down);
  }

  void _release() => Future.delayed(Motion.fast, () => _set(false));

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    return Listener(
      onPointerDown: (e) {
        _start = e.position;
        _set(true);
      },
      onPointerMove: (e) {
        final start = _start;
        if (start != null && (e.position - start).distance > kTouchSlop) {
          _start = null;
          _set(false);
        }
      },
      onPointerUp: (_) {
        if (_start != null) _release();
        _start = null;
      },
      onPointerCancel: (_) {
        _start = null;
        _set(false);
      },
      child: InkWell(
        onTap: widget.onTap,
        highlightColor: Colors.transparent,
        splashColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        child: AnimatedOpacity(
          opacity: reduced && _down ? 0.7 : 1,
          duration: Motion.press,
          curve: Motion.easeOut,
          child: AnimatedScale(
            scale: !reduced && _down ? 0.97 : 1,
            duration: Motion.press,
            curve: Motion.easeOut,
            child: AnimatedContainer(
              duration: Motion.press,
              curve: Motion.easeOut,
              decoration: BoxDecoration(
                color: _down ? NightColors.pressed : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// What a row uncovers as it's swiped away.
class _EditTile extends StatelessWidget {
  const _EditTile();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: NightColors.rule,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.only(left: 36),
      child: const Icon(Icons.edit_outlined, color: NightColors.note),
    );
  }
}

class _DeleteTile extends StatelessWidget {
  const _DeleteTile();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.seal,
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 36),
      child: const Icon(Icons.delete_outline, color: NightColors.ground),
    );
  }
}

/// A bill, saving or payment planned this month that hasn't been fully
/// logged yet. Listed above what's been paid, with an outlined tile.
class _DueRow extends StatelessWidget {
  const _DueRow({
    required this.category,
    required this.paidCents,
    required this.color,
    this.group,
  });

  final Category category;
  final int paidCents;
  final Color color;
  final BudgetGroup? group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = category;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            IconTile(
              color: color,
              icon: categoryIcon(c.icon),
              iconColor: Colors.white,
              size: 40,
              outlined: true,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name, style: theme.textTheme.bodyLarge),
                  Text(
                    paidCents == 0
                        ? (group == BudgetGroup.savings
                              ? 'Not contribute yet'
                              : 'Not paid yet')
                        : '${formatMoney(paidCents)} of '
                              '${formatMoney(c.budgetCents)} paid',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Never cut short: shrinks to fit at large text instead, so the
            // name keeps at least half the row.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.4,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  '${formatMoney(c.budgetCents - paidCents)} due',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Before the budget exists there's nothing to spend against.
class _NoBudgetBody extends StatelessWidget {
  const _NoBudgetBody();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('No budget yet', style: theme.textTheme.headlineMedium),
          const SizedBox(height: 12),
          Text(
            "Once your budget is set up, you'll see what's left to spend "
            'this month and how each category is doing.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => context.push(Routes.budget),
            child: const Text('Set up budget'),
          ),
        ],
      ),
    );
  }
}

/// The month's shape while it loads: the total, the note, the pills, the
/// cards and Recent, as blocks where each will land.
class _LoadingBody extends StatelessWidget {
  const _LoadingBody({super.key, required this.onRetry});

  final VoidCallback onRetry;

  /// Title, subtitle and amount widths for each Recent row, varied so they
  /// read as text rather than a grid.
  static const _rows = [
    (124.0, 86.0, 64.0),
    (94.0, 111.0, 56.0),
    (141.0, 77.0, 72.0),
    (107.0, 98.0, 60.0),
    (81.0, 64.0, 68.0),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Skeleton(
      label: 'Loading this month',
      onRetry: onRetry,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonText(style: text.bodyLarge, width: 96),
                const SizedBox(height: 4),
                SkeletonText(style: text.displayLarge, width: 208),
                const SizedBox(height: 8),
                SkeletonText(style: text.bodyLarge, width: 300),
                SkeletonText(style: text.bodyLarge, width: 180),
                const SizedBox(height: 20),
                const Row(
                  children: [
                    SkeletonBox(width: 104, height: 48, radius: 9999),
                    SizedBox(width: 8),
                    SkeletonBox(width: 116, height: 48, radius: 9999),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          const SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: NeverScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CardSkeleton(name: 96, line: 64),
                SizedBox(width: 10),
                _CardSkeleton(name: 78, line: 104),
                SizedBox(width: 10),
                _CardSkeleton(name: 88, line: 96),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SkeletonText(style: text.headlineMedium, width: 112),
                const SizedBox(height: 4),
                SkeletonText(style: text.bodyMedium, width: 168),
                const SizedBox(height: 4),
                for (final (title, meta, amount) in _rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        const SkeletonBox(width: 40, height: 40, radius: 12),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SkeletonText(style: text.bodyLarge, width: title),
                              SkeletonText(style: text.bodySmall, width: meta),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        SkeletonText(style: text.titleMedium, width: amount),
                      ],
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

/// A [_Card] while loading: the tile, the name, a line and the bar.
class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton({required this.name, required this.line});

  final double name, line;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const inner = NightColors.rule;
    return Container(
      width: 148,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: NightColors.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 40, height: 40, radius: 12, color: inner),
          const SizedBox(height: 16),
          SkeletonText(style: text.titleMedium, width: name, color: inner),
          const SizedBox(height: 4),
          SkeletonText(style: text.bodySmall, width: line, color: inner),
          const SizedBox(height: 12),
          SkeletonBox(
            width: double.infinity,
            height: 3,
            radius: 2,
            color: inner,
          ),
        ],
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, color: theme.colorScheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}
