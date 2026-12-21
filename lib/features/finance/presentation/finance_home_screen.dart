import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/press_in.dart';
import '../../../core/widgets/press_scale.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/finance_providers.dart';
import '../data/wallet_sync.dart';
import '../domain/wallet_payment.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import '../../onboarding/data/onboarding_providers.dart' show TourTargets;
import 'category_style.dart';
import 'due_sheet.dart';
import 'month_switcher.dart';
import 'titled_message.dart';
import '../../../core/widgets/date_pill.dart';
import '../../../core/widgets/module_title.dart';

/// The month at a glance: what's left to spend, each expense category, and
/// the latest transactions.
class FinanceHomeScreen extends ConsumerStatefulWidget {
  const FinanceHomeScreen({super.key});

  @override
  ConsumerState<FinanceHomeScreen> createState() => _FinanceHomeScreenState();
}

class _FinanceHomeScreenState extends ConsumerState<FinanceHomeScreen> {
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
          content: TitledMessage(
            'Deleted ${formatMoney(t.amountCents)} · $name',
            title: name,
          ),
          duration: Motion.undo,
          // Screen reader users get as long as they need to reach Undo.
          persist: MediaQuery.accessibleNavigationOf(context),
          action: SnackBarAction(label: 'Undo', onPressed: () => _restore(t)),
        ),
      );
  }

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
    context.push(
      Uri(
        path: Routes.addTransaction,
        queryParameters: {'category': ?category},
      ).toString(),
    );
  }

  /// Tells what the wallet listener just did: entries added, or access gone.
  void _onNotice(WalletNotice? notice) {
    if (notice == null) return;
    ref.read(walletNoticeProvider.notifier).clear();
    final messenger = ScaffoldMessenger.of(context);
    final persist = MediaQuery.accessibleNavigationOf(context);
    switch (notice) {
      case WalletAdded(:final result):
        final wallets = result.byWallet.keys.toList();
        final n = result.added;
        final text = wallets.length == 1
            ? 'Added $n from ${wallets.single.label}'
            : 'Added $n wallet payments';
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(text),
              duration: Motion.undo,
              persist: persist,
              action: SnackBarAction(
                label: 'Show',
                onPressed: () => ref
                    .read(homeFilterProvider.notifier)
                    .choose(const WalletFilter()),
              ),
            ),
          );
      case WalletTurnedOff():
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text('Wallet payments are off.'),
              duration: Motion.undo,
              persist: persist,
              action: SnackBarAction(
                label: 'Turn on',
                onPressed: () async {
                  try {
                    await ref
                        .read(walletAccessChannelProvider)
                        .openAccessSettings();
                  } on PlatformException {
                    // Nothing to open on this build.
                  } on MissingPluginException {
                    // Same.
                  }
                },
              ),
            ),
          );
    }
  }

  void _comingSoon(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what is coming soon.')));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(walletNoticeProvider, (_, notice) => _onNotice(notice));
    final today = ref.watch(todayProvider);
    final month = ref.watch(viewedMonthProvider);
    final data = ref.watch(financeMonthProvider(month));
    // A filter on a category or group that's no longer in the plan reads
    // as "All".
    final value = data.value;
    final filter = switch (ref.watch(homeFilterProvider)) {
      final CategoryFilter f when value?.category(f.categoryId) != null => f,
      final GroupFilter f when value?.inGroup(f.group).isNotEmpty ?? false => f,
      final WalletFilter f => f,
      _ => null,
    };
    // The new entry starts on the category being looked at; on a group,
    // the first one still due.
    final entryCategory = switch (filter) {
      CategoryFilter(:final categoryId) => categoryId,
      GroupFilter(:final group) =>
        (value!.unpaid(group).firstOrNull ?? value.inGroup(group).first).id,
      WalletFilter() || null => null,
    };

    final canAdd = data.hasValue && data.requireValue.hasBudget;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        floatingActionButton: canAdd
            ? KeyedSubtree(
                key: TourTargets.maybeOf(context)?.add,
                child: _AddButton(onTap: () => _addEntry(entryCategory)),
              )
            : null,
        // Content is clipped below the status bar so it never runs under
        // the clock.
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _TopBar(),
                const PastMonthRow(),
                MonthTurn(
                  month: month,
                  ready: data.hasValue || data.hasError,
                  child: AnimatedSwitcher(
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
                      AsyncValue(:final value?) => HomeSettle(
                        key: const ValueKey('month'),
                        child: _MonthBody(
                          month: value.without(_hidden),
                          viewed: month,
                          today: today,
                          filter: filter,
                          onFilter: ref
                              .read(homeFilterProvider.notifier)
                              .choose,
                          onAnalytics: () => _comingSoon('Analytics'),
                          onOpen: _open,
                          onDelete: _delete,
                        ),
                      ),
                      // A retry shows the skeleton, so the tap visibly
                      // did something.
                      AsyncValue(:final error?, isLoading: false) => _ErrorBody(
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
                ),
                // Clears the floating add button.
                const SizedBox(height: 96),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Logs an entry.
class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      child: FloatingActionButton(
        tooltip: 'Add transaction',
        onPressed: onTap,
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }
}

/// A slim way into one of finance's tools.
class _ToolPill extends StatelessWidget {
  const _ToolPill({
    this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData? icon;
  final String label;
  final VoidCallback onTap;

  /// A small mark after the label, like the ✕ on a filter that's on.
  final IconData? trailing;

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
            padding: EdgeInsets.fromLTRB(icon == null ? 16 : 14, 8, 18, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: AppColors.ink),
                  const SizedBox(width: 8),
                ],
                // Wraps rather than overflows at very large text.
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Icon(trailing, size: 16, color: AppColors.ink),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The module and the month being viewed.
class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: DateHeader(
        title: const ModuleTitle(),
        // Shrinks before it overflows, at very large text.
        pill: const FittedBox(fit: BoxFit.scaleDown, child: MonthPill()),
      ),
    );
  }
}

/// Plays once per app launch, never on tab, month or filter changes.
class HomeSettle extends StatefulWidget {
  const HomeSettle({super.key, required this.child});

  final Widget child;

  @visibleForTesting
  static bool played = false;

  @override
  State<HomeSettle> createState() => _HomeSettleState();
}

class _HomeSettleState extends State<HomeSettle>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.settle,
  );

  @override
  void initState() {
    super.initState();
    if (HomeSettle.played) {
      _controller.value = 1;
    } else {
      HomeSettle.played = true;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _SettleScope(
    animation: _controller,
    reduced: Motion.reduced(context),
    child: widget.child,
  );
}

class _SettleScope extends InheritedWidget {
  const _SettleScope({
    required this.animation,
    required this.reduced,
    required super.child,
  });

  final Animation<double> animation;

  final bool reduced;

  static _SettleScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SettleScope>();

  static const timeline = Motion.settleTimeline;

  Animation<double> span(
    Duration from,
    Duration to, [
    Curve curve = Motion.easeOut,
  ]) {
    final total = timeline.inMicroseconds;
    return animation.drive(
      CurveTween(
        curve: Interval(
          from.inMicroseconds / total,
          to.inMicroseconds / total,
          curve: curve,
        ),
      ),
    );
  }

  @override
  bool updateShouldNotify(_SettleScope oldWidget) =>
      animation != oldWidget.animation || reduced != oldWidget.reduced;
}

class _Rise extends StatelessWidget {
  const _Rise({super.key, required this.delay, required this.child});

  final Duration delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = _SettleScope.of(context);
    if (scope == null) return child;
    final t = scope.span(delay, delay + Motion.enter);
    final faded = FadeTransition(opacity: t, child: child);
    if (scope.reduced) return faded;
    return AnimatedBuilder(
      animation: t,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, 8 * (1 - t.value)),
        child: child,
      ),
      child: faded,
    );
  }
}

class _CountUp extends StatelessWidget {
  const _CountUp({required this.cents, required this.style});

  final int cents;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final scope = _SettleScope.of(context);
    final text = formatMoney(cents);
    if (scope == null || scope.reduced) return Text(text, style: style);
    final start = Motion.stagger * 3;
    final t = scope.span(start, start + Motion.countUp);
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: t,
          builder: (context, _) =>
              Text(formatMoney((cents * t.value).round()), style: style),
        ),
      ),
    );
  }
}

/// Capped so a long list still finishes inside [Motion.settle].
Duration _rowDelay(int i) => Motion.stagger * (6 + (i < 6 ? i : 6));

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "Today", "Yesterday", then "Tue, Nov 3".
String _dayLabel(DateTime date, DateTime today) {
  final days = DateTime(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime(date.year, date.month, date.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  final month = monthLong(date).substring(0, 3);
  return '${_SpendLineState._weekdays[date.weekday - 1]}, $month ${date.day}';
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 4),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: AppColors.inkSoft, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Recent scrolls inside its own box, so the page doesn't move while you
/// read back through the month. The box grows with the text size, but never
/// past 60% of the screen.
class _RecentList extends StatelessWidget {
  const _RecentList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.textScalerOf(context).scale(360);
    final max = MediaQuery.sizeOf(context).height * 0.6;
    return SizedBox(
      height: height < max ? height : max,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        scrollCacheExtent: const ScrollCacheExtent.pixels(10000),
        children: children,
      ),
    );
  }
}

class _MonthBody extends StatelessWidget {
  const _MonthBody({
    required this.month,
    required this.viewed,
    required this.today,
    required this.filter,
    required this.onFilter,
    required this.onAnalytics,
    required this.onOpen,
    required this.onDelete,
  });

  final FinanceMonth month;

  /// The 1st of the month shown.
  final DateTime viewed;
  final DateTime today;

  /// What Recent is narrowed to; null shows everything.
  final HomeFilter? filter;
  final ValueChanged<HomeFilter?> onFilter;
  final VoidCallback onAnalytics;
  final ValueChanged<Transaction> onOpen, onDelete;

  @override
  Widget build(BuildContext context) {
    final past = viewed.isBefore(DateTime(today.year, today.month));
    // The month's name once it's over, where "this month" would be wrong.
    final closed = past ? monthLong(viewed) : null;
    final period = closed == null ? 'this month' : 'in $closed';

    if (!month.hasBudget) return _NoBudgetBody(closed: closed);

    final theme = Theme.of(context);
    final tour = TourTargets.maybeOf(context);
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
      WalletFilter() => t.wallet != null,
    };
    final recent = month.newestFirst.where(shows).toList();
    // Income has nothing to pay, so only money going out lists what's due.
    final due = group == null || group == BudgetGroup.income
        ? const <Category>[]
        : month.unpaid(group);
    final title =
        picked?.name ?? (group == null ? 'Recent' : _groupName(group));
    // The whole month's, whatever Recent is filtered to.
    final repeats = month.dueRepeats(today);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: _Rise(
            delay: Duration.zero,
            child: Column(
              key: tour?.leftToSpend,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  left < 0
                      ? 'Over budget'
                      : past
                      ? 'Unspent'
                      : 'Left to spend',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: AppColors.inkSoft,
                  ),
                ),
                const SizedBox(height: 4),
                // Never truncate an amount: shrink it to fit instead.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: _CountUp(
                    cents: left,
                    style: theme.textTheme.displayLarge?.copyWith(
                      color: left < 0 ? AppColors.seal : AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  past ? closedSummary(month) : monthSummary(month, today),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: NightColors.note,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (repeats.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: _Rise(
              delay: Motion.stagger,
              child: _DueCard(
                month: month,
                due: repeats,
                past: past,
                onTap: () => showDueSheet(context, viewed),
              ),
            ),
          ),
        const SizedBox(height: 20),
        _SpendLine(
          key: tour?.spendLine,
          byDay: month.expensesByDay(today),
          days: month.length,
          planCents: month.expenseBudgetCents,
          month: viewed,
          closed: closed,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Rise(
                delay: Motion.stagger * 3,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ToolPill(
                      icon: Icons.bar_chart_rounded,
                      label: 'Analytics',
                      onTap: onAnalytics,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        _Rise(
          delay: Motion.stagger * 4,
          child: _CardRow(
            month: month,
            colors: colors,
            selected: filter,
            onSelect: onFilter,
            closed: closed,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Rise(
                delay: Motion.stagger * 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: theme.textTheme.headlineMedium),
                    const SizedBox(height: 4),
                    Text(
                      switch ((picked, group)) {
                        (final c?, _) =>
                          '${formatMoney(month.spentCents(c.id))} spent $period',
                        (_, final g?) => groupStatus(month, g, closed: closed),
                        _ when past =>
                          '${formatMoney(-month.outCents)} out $period',
                        _ =>
                          'This week · '
                              '${formatMoney(-month.outThisWeekCents(today))} out',
                      },
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              if (filter is WalletFilter)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      label: 'From wallet filter. Clear',
                      excludeSemantics: true,
                      button: true,
                      onTap: () => onFilter(null),
                      child: _ToolPill(
                        label: 'From wallet',
                        trailing: Icons.close,
                        onTap: () => onFilter(null),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              if (recent.isEmpty && due.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    filter is WalletFilter
                        ? (past
                              ? 'No wallet payments in $closed.'
                              : 'No wallet payments this month yet.')
                        : filter == null
                        ? (past
                              ? 'Nothing logged in $closed.'
                              : 'Nothing logged this month yet.')
                        : (past
                              ? 'Nothing in $title in $closed.'
                              : 'Nothing in $title this month yet.'),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: AppColors.inkSoft,
                    ),
                  ),
                )
              else
                _RecentList(
                  children: [
                    for (final (i, c) in due.indexed)
                      _Rise(
                        key: ValueKey('due ${c.id}'),
                        delay: _rowDelay(i),
                        child: _DueRow(
                          category: c,
                          paidCents: month.spentCents(c.id),
                          color: colors.of(c),
                          group: group,
                          past: past,
                        ),
                      ),
                    for (final (i, t) in recent.indexed) ...[
                      if (i == 0 || !_sameDay(recent[i - 1].date, t.date))
                        _DayHeader(label: _dayLabel(t.date, today)),
                      _Rise(
                        key: ValueKey(t.id),
                        delay: _rowDelay(due.length + i),
                        child: _TransactionRow(
                          key: i == 0 ? tour?.recent : null,
                          transaction: t,
                          category: month.category(t.categoryId),
                          income: month.isIncome(t),
                          colors: colors,
                          onOpen: () => onOpen(t),
                          onDelete: () => onDelete(t),
                        ),
                      ),
                    ],
                  ],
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

/// A finished month: "Eat Out ended $64.10 over. Everything else stayed on
/// plan."
@visibleForTesting
String closedSummary(FinanceMonth month) {
  final over = month.overBudget;
  return switch (over.length) {
    0 => 'Everything stayed on plan.',
    1 =>
      '${over.single.name} ended '
          '${formatMoney(month.spentCents(over.single.id) - over.single.budgetCents)}'
          ' over. Everything else stayed on plan.',
    2 => '${over[0].name} and ${over[1].name} ended over budget.',
    _ => '${over.length} categories ended over budget.',
  };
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
String groupStatus(FinanceMonth month, BudgetGroup group, {String? closed}) {
  final logged = month.loggedCents(group);
  final period = closed == null ? 'this month' : 'in $closed';
  // "in in October" reads wrong, so a closed month's income is "received".
  final verb = group == BudgetGroup.income && closed != null
      ? 'received'
      : _groupVerb(group);
  final head = '${formatMoney(logged)} $verb $period';
  if (group == BudgetGroup.income) {
    final expected = month.plannedCents(group) - logged;
    if (expected <= 0) return head;
    final short = closed == null ? 'still expected' : 'short of plan';
    return '$head · ${formatMoney(expected)} $short';
  }
  final due = month.unpaid(group).length;
  final left = closed == null ? 'still due' : 'unpaid';
  return '$head · ${due == 0 ? 'all done' : '$due $left'}';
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
    this.closed,
  });

  /// The month's name once it's over.
  final String? closed;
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
              tile: AppColors.ink,
              icon: Icons.format_list_bulleted,
              iconColor: NightColors.ground,
              name: 'All transactions',
              lines: [
                (
                  closed == null ? '$count this month' : '$count in $closed',
                  null,
                ),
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
      tile: colors.of(c),
      icon: categoryIcon(c.icon),
      iconColor: AppColors.ink,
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
      barColor: _spendColor(spent, c.budgetCents),
    );
  }

  /// Grey until half the budget is gone, then a warning step at 50% and 75%,
  /// and seal red once it's over.
  static Color _spendColor(int spent, int budget) {
    if (spent > budget) return AppColors.seal;
    if (budget == 0) return AppColors.inkSoft;
    final share = spent / budget;
    if (share >= 0.75) return ChartColors.bills;
    if (share >= 0.5) return AppColors.caution;
    return AppColors.inkSoft;
  }

  /// Progress toward the plan. The bar stays teal; going past the plan on
  /// bills says so in seal-red text instead.
  Widget _groupCard(BudgetGroup g) {
    final planned = month.plannedCents(g);
    final logged = month.loggedCents(g);
    final past = logged - planned;
    final income = g == BudgetGroup.income;
    final overspent = past > 0 && g == BudgetGroup.bills;
    final filter = GroupFilter(g);
    return _Card(
      tile: groupColor(g),
      icon: _groupIcon(g),
      iconColor: AppColors.ink,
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
      barColor: AppColors.teal,
    );
  }

  static double _share(int part, int whole) =>
      whole == 0 ? (part > 0 ? 1 : 0) : (part / whole).clamp(0, 1).toDouble();
}

class _Card extends StatelessWidget {
  const _Card({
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

  final Color tile, iconColor;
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
                color: selected ? NightColors.rule : NightColors.card,
                borderRadius: BorderRadius.circular(14),
              ),
              // Drawn over the card so selecting never shifts its content.
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  width: 2,
                  color: selected ? AppColors.outline : Colors.transparent,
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
    super.key,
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
      background: const EditTile(),
      secondaryBackground: const DeleteTile(),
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
          child: PressIn(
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
                          iconColor: AppColors.ink,
                          size: 40,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: theme.textTheme.bodyLarge),
                              if (location.isNotEmpty ||
                                  transaction.wallet != null ||
                                  transaction.categoryGuessed)
                                _Meta(
                                  name: location.isNotEmpty ? name : null,
                                  wallet: transaction.wallet,
                                  guessed: transaction.categoryGuessed,
                                ),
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

/// The line under a row's title: the wallet mark, "Guessed ·" when the
/// category was a fallback, and the category's name.
class _Meta extends StatelessWidget {
  const _Meta({this.name, this.wallet, this.guessed = false});

  final String? name;
  final Wallet? wallet;
  final bool guessed;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          if (wallet != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Semantics(
                label: 'From ${wallet!.label}',
                child: const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: ExcludeSemantics(
                    child: Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 13,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ),
              ),
            ),
          if (guessed)
            TextSpan(
              text: 'Guessed',
              style: style?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w500,
              ),
            ),
          if (guessed && name != null) const TextSpan(text: ' · '),
          if (name != null) TextSpan(text: name),
        ],
      ),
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
    this.past = false,
  });

  final Category category;
  final int paidCents;
  final Color color;
  final BudgetGroup? group;
  final bool past;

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
              iconColor: AppColors.ink,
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
                        ? switch ((group == BudgetGroup.savings, past)) {
                            (true, false) => 'Not contribute yet',
                            (true, true) => 'Nothing contributed',
                            (false, false) => 'Not paid yet',
                            (false, true) => 'Not paid',
                          }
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
                  '${formatMoney(c.budgetCents - paidCents)} '
                  '${past ? 'unpaid' : 'due'}',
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

/// How many repeats are waiting and what they add up to; opens the sheet
/// that logs them.
class _DueCard extends StatelessWidget {
  const _DueCard({
    required this.month,
    required this.due,
    required this.past,
    required this.onTap,
  });

  final FinanceMonth month;
  final List<RepeatingEntry> due;
  final bool past;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    bool income(RepeatingEntry r) =>
        month.category(r.categoryId)?.group == BudgetGroup.income;
    final out = due.where((r) => !income(r)).toList();
    final expected = due.length - out.length;
    // Money going out, unless income is all there is.
    final total = (out.isEmpty ? due : out).fold(
      0,
      (sum, r) => sum + r.amountCents,
    );
    final label = past
        ? '${due.length} not logged'
        : [
            if (out.isNotEmpty) '${out.length} due',
            if (expected > 0) '$expected expected',
          ].join(' · ');

    // The button flag, the words and the tap on one node.
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          color: NightColors.card,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: PressIn(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: NightColors.rule,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.repeat,
                      size: 20,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: theme.textTheme.titleMedium),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatMoney(total),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: AppColors.inkSoft,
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

/// Before the budget exists there's nothing to spend against.
class _NoBudgetBody extends StatelessWidget {
  const _NoBudgetBody({this.closed});

  /// The month's name once it's over.
  final String? closed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            closed == null ? 'No budget yet' : 'No budget for $closed',
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          Text(
            closed == null
                ? "Once your budget is set up, you'll see what's left to "
                      'spend this month and how each category is doing.'
                : "Set up $closed's budget to see how the month went.",
            style: theme.textTheme.bodyLarge?.copyWith(
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => context.go(Routes.budget),
            child: const Text('Set up budget'),
          ),
        ],
      ),
    );
  }
}

/// The month's shape while it loads: the total, the note, the spend line,
/// the pill, the cards and Recent, as blocks where each will land.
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
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonText(style: text.bodyLarge, width: 96),
                const SizedBox(height: 4),
                SkeletonText(style: text.displayLarge, width: 208),
                const SizedBox(height: 8),
                SkeletonText(style: text.bodyLarge, width: 300),
                SkeletonText(style: text.bodyLarge, width: 180),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Where the spend line will be drawn.
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: SkeletonBox(height: 160, radius: 14),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 20, 24, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: SkeletonBox(width: 124, height: 48, radius: 9999),
            ),
          ),
          const SizedBox(height: 28),
          const SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: NeverScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: 24),
            // Same height for every card, as in [_CardRow].
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CardSkeleton(name: 112, lines: [72, 64], bar: false),
                  SizedBox(width: 10),
                  _CardSkeleton(name: 78, lines: [104]),
                  SizedBox(width: 10),
                  _CardSkeleton(name: 88, lines: [96]),
                ],
              ),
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
                // The first day's header.
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 16, 0, 4),
                  child: SkeletonText(style: text.labelLarge, width: 48),
                ),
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

/// A [_Card] while loading: the tile, the name, its lines and the bar.
class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton({
    required this.name,
    required this.lines,
    this.bar = true,
  });

  final double name;
  final List<double> lines;

  /// "All transactions" has no budget, so no bar.
  final bool bar;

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
          for (final line in lines)
            SkeletonText(style: text.bodySmall, width: line, color: inner),
          if (bar) ...[
            const Spacer(),
            const SizedBox(height: 12),
            SkeletonBox(
              width: double.infinity,
              height: 3,
              radius: 2,
              color: inner,
            ),
          ],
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

/// What went to expenses on each day so far, as a jagged line over a dotted
/// fill. Holding it puts a line on a day and says what went out that day.
/// Days still to come are left empty on the right.
class _SpendLine extends StatefulWidget {
  const _SpendLine({
    super.key,
    required this.byDay,
    required this.days,
    required this.planCents,
    required this.month,
    this.closed,
  });

  /// The month's name once it's over.
  final String? closed;

  final List<int> byDay;
  final int days;
  final int planCents;

  /// The 1st of the month shown.
  final DateTime month;

  @override
  State<_SpendLine> createState() => _SpendLineState();
}

class _SpendLineState extends State<_SpendLine> {
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  int? _picked;

  void _pick(double x, double width, int count) {
    final span = widget.days > 1 ? widget.days - 1 : 1;
    final inset = _SpendLinePainter.inset;
    final i = ((x - inset) / (width - inset * 2) * span).round().clamp(
      0,
      count - 1,
    );
    if (i == _picked) return;
    HapticFeedback.selectionClick();
    setState(() => _picked = i);
  }

  @override
  Widget build(BuildContext context) {
    final byDay = widget.byDay;
    final days = widget.days;
    final daily = [
      for (var i = 0; i < byDay.length; i++)
        byDay[i] - (i == 0 ? 0 : byDay[i - 1]),
    ];
    // Today isn't over, so nothing logged yet isn't a $0 day.
    if (widget.closed == null && daily.length > 1 && daily.last == 0) {
      daily.removeLast();
    }
    final picked = _picked != null && _picked! < daily.length ? _picked : null;
    final scope = _SettleScope.of(context);
    final draw = scope == null || scope.reduced
        ? null
        : scope.span(Motion.stagger * 5, _SettleScope.timeline);
    return Semantics(
      label:
          '${formatMoney(byDay.isEmpty ? 0 : byDay.last)} spent '
          '${widget.closed == null ? 'this month' : 'in ${widget.closed}'}, '
          'against ${formatMoney(days == 0 ? 0 : widget.planCents ~/ days)} '
          'a day',
      child: SizedBox(
        height: 160,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final span = days > 1 ? days - 1 : 1;
            final inset = _SpendLinePainter.inset;
            void pick(Offset at) => _pick(at.dx, width, daily.length);
            void drop() {
              if (_picked != null) setState(() => _picked = null);
            }

            // Shows from the moment a finger lands, follows it, and goes
            // when it lifts.
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: daily.isEmpty ? null : (d) => pick(d.localPosition),
              onTapUp: (_) => drop(),
              onTapCancel: drop,
              onHorizontalDragStart: daily.isEmpty
                  ? null
                  : (d) => pick(d.localPosition),
              onHorizontalDragUpdate: daily.isEmpty
                  ? null
                  : (d) => pick(d.localPosition),
              onHorizontalDragEnd: (_) => drop(),
              onHorizontalDragCancel: drop,
              onLongPressStart: daily.isEmpty
                  ? null
                  : (d) => pick(d.localPosition),
              onLongPressMoveUpdate: daily.isEmpty
                  ? null
                  : (d) => pick(d.localPosition),
              onLongPressEnd: (_) => drop(),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: _SpendLinePainter(
                      daily: daily,
                      days: days,
                      perDay: days == 0 ? 0 : widget.planCents ~/ days,
                      picked: picked,
                      draw: draw,
                    ),
                  ),
                  if (picked != null)
                    Align(
                      alignment: FractionalOffset(
                        (inset + (width - inset * 2) * picked / span) / width,
                        0,
                      ),
                      child: Text(
                        _label(picked, daily[picked]),
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: NightColors.note,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  String _label(int i, int cents) {
    final date = DateTime(widget.month.year, widget.month.month, i + 1);
    final month = monthLong(date).substring(0, 3);
    return '${_weekdays[date.weekday - 1]}, $month ${date.day} · '
        '${formatMoney(cents)}';
  }
}

class _SpendLinePainter extends CustomPainter {
  _SpendLinePainter({
    required this.daily,
    required this.days,
    required this.perDay,
    this.picked,
    this.draw,
  }) : super(repaint: draw);

  final List<int> daily;
  final int days;

  /// The expense plan spread evenly over the month. The chart is scaled so
  /// this sits halfway up, and only a day over it reaches higher.
  final int perDay;

  /// The day being held, which gets a line down through it.
  final int? picked;

  final Animation<double>? draw;

  static const _dotGap = 5.0;

  /// The page margin, so the line lines up with the content around it.
  static const inset = 24.0;

  /// Room above the line for the held day's label.
  static const _labelRoom = 28.0;

  @override
  void paint(Canvas canvas, Size size) {
    final top = daily.fold(perDay * 2, (m, v) => v > m ? v : m);
    if (daily.isEmpty || top <= 0) return;
    const pad = 6.0;
    double yOf(int cents) =>
        _labelRoom + (size.height - _labelRoom - pad) * (1 - cents / top);
    if (perDay > 0) {
      final y = yOf(perDay);
      final dash = Paint()
        ..color = AppColors.inkMuted.withValues(alpha: 0.5)
        ..strokeWidth = 1;
      for (var x = 0.0; x < size.width; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(x + 4, y), dash);
      }
    }
    final span = days > 1 ? days - 1 : 1;
    Offset at(int i) =>
        Offset(inset + (size.width - inset * 2) * i / span, yOf(daily[i]));
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < daily.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final last = at(daily.length - 1);
    final area = Path.from(line)
      ..lineTo(last.dx, size.height)
      ..lineTo(inset, size.height)
      ..close();
    var shown = line;
    var tip = last;
    final d = draw?.value ?? 1;
    if (d < 1) {
      final metric = line.computeMetrics().firstOrNull;
      if (metric == null) return;
      final length = metric.length * d;
      shown = metric.extractPath(0, length);
      tip = metric.getTangentForOffset(length)?.position ?? Offset.zero;
    }
    const dotColor = NightColors.lightBright;
    const lineColor = NightColors.line;

    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, tip.dx, size.height))
      ..clipPath(area);
    canvas.drawPoints(
      ui.PointMode.points,
      [
        for (var x = _dotGap / 2; x < tip.dx; x += _dotGap)
          for (var y = _dotGap / 2; y < size.height; y += _dotGap) Offset(x, y),
      ],
      Paint()
        ..color = dotColor.withValues(alpha: 0.7)
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );
    canvas
      ..restore()
      ..drawPath(
        shown,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      )
      ..drawCircle(tip, 4, Paint()..color = lineColor);
    final p = picked;
    if (p == null) return;
    final held = at(p);
    canvas
      ..drawLine(
        Offset(held.dx, _labelRoom - 4),
        Offset(held.dx, size.height),
        Paint()
          ..color = AppColors.inkSoft
          ..strokeWidth = 1,
      )
      ..drawCircle(held, 5, Paint()..color = AppColors.ink);
  }

  @override
  bool shouldRepaint(_SpendLinePainter oldDelegate) =>
      oldDelegate.daily != daily ||
      oldDelegate.days != days ||
      oldDelegate.perDay != perDay ||
      oldDelegate.picked != picked ||
      oldDelegate.draw != draw;
}
