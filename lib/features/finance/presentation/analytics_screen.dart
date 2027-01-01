import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/lit_tabs.dart';
import '../../../core/widgets/module_title.dart';
import '../../../core/widgets/press_scale.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/ask_providers.dart';
import '../data/finance_providers.dart';
import '../domain/analytics.dart';
import '../domain/ask.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import 'analytics_entries_screen.dart';
import 'analytics_widgets.dart';
import 'ask_box.dart';
import 'ask_chat.dart';
import 'ask_chat_view.dart';
import 'category_style.dart';
import 'month_switcher.dart';
import 'spending_chart.dart';

/// One month, or the last three or six: the total, a chart, and the categories
/// or places behind it.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  final _question = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _question.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send(String question) async {
    _focus.unfocus();
    // A sample question leaves a typed draft alone.
    if (_question.text.trim() == question) _question.clear();
    final error = await ref.read(askChatProvider.notifier).send(question);
    final keep = switch (error) {
      AskError.offline || AskError.failed || AskError.signedOut => true,
      _ => false,
    };
    if (keep && mounted && _question.text.isEmpty) _question.text = question;
  }

  Future<void> _openAsk() async {
    final question = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: NightColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (_) => _AskSheet(controller: _question),
    );
    if (question == null || !mounted) return;
    if (question.isEmpty) {
      ref.read(askChatProvider.notifier).show();
    } else {
      await _send(question);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(askAccessProvider, (_, next) {
      if (!next.isLoading && !next.hasError && next.value?.enabled == true) {
        unawaited(ref.read(askRepositoryProvider).refreshSearch());
      }
    });
    final access = ref.watch(askAccessProvider);
    final canAsk = !access.hasError && access.value?.enabled == true;
    final chat = ref.watch(askChatProvider);
    final chatOpen = canAsk && chat.open;
    final view = ref.watch(analyticsViewProvider);
    final thisMonth = ref.watch(thisMonthProvider);
    final picked = ref.watch(analyticsMonthProvider);
    final shown = view.months == 1 ? picked : thisMonth;
    final start = ref.watch(analyticsStartProvider);
    final history = ref.watch(spendingHistoryProvider);
    final month = ref.watch(financeMonthProvider(shown));
    // Reaching back to an older month keeps the shorter history until the
    // longer one lands, which would add up to less than was spent.
    final loaded = switch (history.value) {
      final value? when !value.start.isAfter(start) => value,
      _ => null,
    };
    // Only one month's rows have budget bars.
    final unbudgeted =
        view.months == 1 &&
        !(loaded?.isEmpty ?? false) &&
        !month.hasValue &&
        month.hasError;
    final AsyncValue<Object?>? failed =
        loaded == null && history.hasError && !history.isLoading
        ? history
        : unbudgeted && !month.isLoading
        ? month
        : null;
    void retry() {
      ref.invalidate(spendingHistoryProvider);
      ref.invalidate(financeMonthProvider(shown));
    }

    final box = canAsk && loaded != null && !loaded.isEmpty && !unbudgeted;

    final charts = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(alignment: Alignment.centerLeft, child: ModuleTitle()),
        ),
        if (!(loaded?.isEmpty ?? false))
          _PeriodSwitch(
            months: view.months,
            picked: picked,
            thisMonth: thisMonth,
            stuck: loaded == null || unbudgeted,
            onChanged: (months) {
              ref.read(analyticsMonthProvider.notifier).show(thisMonth);
              ref.read(analyticsViewProvider.notifier).period(months);
            },
          ),
        Expanded(
          child: AnimatedSwitcher(
            duration: Motion.fast,
            reverseDuration: Motion.exit,
            switchInCurve: Motion.easeOut,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: switch (loaded) {
              final history? when !unbudgeted => SingleChildScrollView(
                key: const PageStorageKey('page'),
                // Room under the last row for the Ask button.
                padding: EdgeInsets.only(bottom: box ? 88 : 24),
                child: history.isEmpty
                    ? const _Empty()
                    : _Page(history: history, budgets: month.value),
              ),
              _ when failed != null => SingleChildScrollView(
                key: const ValueKey('error'),
                child: _Error(
                  message: switch (failed.error) {
                    final FinanceFailure e => e.message,
                    _ => "Couldn't load your spending. Try again.",
                  },
                  onRetry: retry,
                ),
              ),
              _ => SingleChildScrollView(
                key: const ValueKey('loading'),
                child: _Loading(onRetry: retry),
              ),
            },
          ),
        ),
      ],
    );

    return PopScope(
      canPop: !chatOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(askChatProvider.notifier).close();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          floatingActionButton: _AskButton(
            show: box && !chatOpen,
            onTap: _openAsk,
          ),
          body: SafeArea(
            bottom: false,
            child: AnimatedSwitcher(
              duration: Motion.fast,
              reverseDuration: Motion.exit,
              switchInCurve: Motion.easeOut,
              child: chatOpen
                  ? AskChatView(
                      key: const ValueKey('chat'),
                      controller: _question,
                      focus: _focus,
                      onSend: _send,
                    )
                  : KeyedSubtree(key: const ValueKey('charts'), child: charts),
            ),
          ),
        ),
      ),
    );
  }
}

class _AskButton extends StatelessWidget {
  const _AskButton({required this.show, required this.onTap});

  final bool show;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Motion.fast,
      reverseDuration: Motion.exit,
      switchInCurve: Motion.easeOut,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: Motion.reduced(context)
            ? child
            : ScaleTransition(
                scale: Tween(begin: 0.95, end: 1.0).animate(animation),
                child: child,
              ),
      ),
      child: show
          ? FloatingActionButton.extended(
              heroTag: null,
              elevation: 0,
              highlightElevation: 0,
              onPressed: onTap,
              label: const Text('Ask'),
            )
          : const SizedBox.shrink(),
    );
  }
}

class _AskSheet extends ConsumerStatefulWidget {
  const _AskSheet({required this.controller});

  final TextEditingController controller;

  @override
  ConsumerState<_AskSheet> createState() => _AskSheetState();
}

/// Pops the question to send, or an empty string for the chat as it is.
class _AskSheetState extends ConsumerState<_AskSheet> {
  // Its own, as the chat's field takes over the page's while this one leaves.
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(askChatProvider);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: AskDock(
          controller: widget.controller,
          focus: _focus,
          questions: sampleQuestions,
          onSend: chat.sending
              ? null
              : (question) => Navigator.of(context).pop(question),
          onBackToChat: chat.turns.isEmpty
              ? null
              : () => Navigator.of(context).pop(''),
        ),
      ),
    );
  }
}

class _PeriodSwitch extends StatelessWidget {
  const _PeriodSwitch({
    required this.months,
    required this.picked,
    required this.thisMonth,
    required this.stuck,
    required this.onChanged,
  });

  final int months;
  final DateTime picked, thisMonth;

  /// Nothing to show for the picked month, loading or failed, so its segment
  /// is the way back.
  final bool stuck;

  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelLarge!;
    final scaler = MediaQuery.textScalerOf(context);
    final labels = [
      (
        1,
        months == 1 && picked != thisMonth
            ? _monthTitle(picked, thisMonth)
            : 'This month',
      ),
      (3, '3 months'),
      (6, '6 months'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: Container(
        decoration: BoxDecoration(
          color: NightColors.card,
          borderRadius: BorderRadius.circular(14),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Labels wrap between words; a label only shrinks when one of its
            // words is wider than its segment.
            final room = constraints.maxWidth / labels.length - 8;
            final size = style.fontSize!;
            TextScaler fitted(String label) {
              var widest = 0.0;
              for (final word in label.split(' ')) {
                final painter = TextPainter(
                  text: TextSpan(
                    text: word,
                    style: style.copyWith(fontWeight: FontWeight.w600),
                  ),
                  textDirection: TextDirection.ltr,
                  textScaler: scaler,
                )..layout();
                widest = math.max(widest, painter.width);
                painter.dispose();
              }
              return widest > room
                  ? TextScaler.linear(scaler.scale(size) / size * room / widest)
                  : scaler;
            }

            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (value, label) in labels)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: value == months,
                        inMutuallyExclusiveGroup: true,
                        child: PressScale(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              final back =
                                  value == 1 && stuck && picked != thisMonth;
                              if (value == months && !back) return;
                              HapticFeedback.selectionClick();
                              onChanged(value);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: AnimatedContainer(
                                duration: Motion.fast,
                                curve: Motion.easeOut,
                                constraints: const BoxConstraints(
                                  minHeight: 40,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: value == months
                                      ? NightColors.rule
                                      : NightColors.card,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  label,
                                  textAlign: TextAlign.center,
                                  textScaler: fitted(label),
                                  style: style.copyWith(
                                    color: value == months
                                        ? AppColors.ink
                                        : AppColors.inkSoft,
                                    fontWeight: value == months
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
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
}

class _ChartToggle extends StatelessWidget {
  const _ChartToggle({required this.bars, required this.onChanged});

  final bool bars;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget button(bool value, IconData icon, String label) {
      final on = bars == value;
      return Semantics(
        button: true,
        selected: on,
        inMutuallyExclusiveGroup: true,
        label: label,
        child: PressScale(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (on) return;
              HapticFeedback.selectionClick();
              onChanged(value);
            },
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: AnimatedContainer(
                  duration: Motion.fast,
                  curve: Motion.easeOut,
                  width: 44,
                  height: 32,
                  decoration: BoxDecoration(
                    color: on ? NightColors.rule : NightColors.card,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: on ? AppColors.ink : AppColors.inkMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          top: 4,
          bottom: 4,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: NightColors.card,
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button(false, Icons.show_chart, 'Line chart'),
            button(true, Icons.bar_chart, 'Bar chart'),
          ],
        ),
      ],
    );
  }
}

const _rows = 4;

class _Page extends ConsumerStatefulWidget {
  const _Page({required this.history, required this.budgets});

  final SpendingHistory history;

  /// The shown month's, for the budget bars; null until it has loaded.
  final FinanceMonth? budgets;

  @override
  ConsumerState<_Page> createState() => _PageState();
}

class _PageState extends ConsumerState<_Page> {
  bool _all = false;

  Future<void> _pickMonth(DateTime shown) async {
    final picked = await showMonthSheet(context, shown);
    if (picked != null && mounted) {
      ref.read(analyticsMonthProvider.notifier).show(picked);
    }
  }

  void _openMonth(DateTime month) {
    ref.read(analyticsMonthProvider.notifier).show(month);
    ref.read(analyticsViewProvider.notifier).period(1);
  }

  void _open(DrillIn filter, String name, String period) => context.push(
    Routes.analyticsEntries,
    extra: AnalyticsDrill(filter, name, period),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final history = widget.history;
    final view = ref.watch(analyticsViewProvider);
    final one = view.months == 1;
    final shown = one ? ref.watch(analyticsMonthProvider) : history.thisMonth;
    final months = one ? const <MonthSpend>[] : history.monthly(view.months);
    final span = one
        ? Span.month(shown)
        : Span(months.first.month, Span.month(history.thisMonth).last);
    final period = switch (months) {
      [] => _monthTitle(shown, history.thisMonth),
      [final only] => _short(only.month),
      _ => '${_short(months.first.month)} to ${_short(months.last.month)}',
    };
    final average = one ? null : history.average(view.months);
    final note = one
        ? comparisonLine(history.comparison(shown))
        : averageLine(average);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          // At large text the chart buttons drop under the month.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              if (one)
                Semantics(
                  button: true,
                  label: '$period. Choose a month',
                  excludeSemantics: true,
                  onTap: () => _pickMonth(shown),
                  child: InkWell(
                    onTap: () => _pickMonth(shown),
                    borderRadius: BorderRadius.circular(8),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(child: _PeriodName(period)),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.expand_more,
                            size: 18,
                            color: AppColors.inkSoft,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                _PeriodName(period),
              _ChartToggle(
                bars: view.bars,
                onChanged: (bars) =>
                    ref.read(analyticsViewProvider.notifier).chart(bars: bars),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Never truncate an amount: shrink it to fit instead.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatDollars(history.total(span)),
              style: theme.textTheme.displayLarge,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            note,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: NightColors.note,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          // A past month with nothing spent has nothing to draw.
          if (!one ||
              shown == history.thisMonth ||
              history.total(span) > 0) ...[
            AnimatedSwitcher(
              duration: Motion.fast,
              reverseDuration: Motion.exit,
              switchInCurve: Motion.easeOut,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: KeyedSubtree(
                key: ValueKey((view.months, view.bars, shown)),
                child: _chart(shown, months, average),
              ),
            ),
            const SizedBox(height: 8),
          ],
          ..._list(shown, span, period),
        ],
      ),
    );
  }

  Widget _chart(
    DateTime shown,
    List<MonthSpend> months,
    MonthAverage? average,
  ) {
    final history = widget.history;
    final view = ref.read(analyticsViewProvider);
    if (view.months > 1) {
      return view.bars
          ? MonthChart(
              months: months,
              // One finished month is no average to draw.
              averageCents: (average?.months ?? 0) > 1 ? average!.cents : null,
              onTap: _openMonth,
            )
          : TrendChart(months: months, onTap: _openMonth);
    }
    final before = DateTime(shown.year, shown.month - 1);
    final soFar = shown == history.thisMonth;
    if (!view.bars) {
      return RunningChart(
        month: shown,
        current: history.running(shown),
        previous: history.running(before),
        soFar: soFar,
      );
    }
    return WeekChart(
      month: shown,
      current: history.weekly(shown),
      previous: history.running(before).isEmpty ? null : history.weekly(before),
      soFarDay: soFar ? history.today.day : null,
      onTap: [
        for (var i = 0; i < weekDays.length; i++)
          switch (weekOf(shown, i)) {
            final week? when history.drillIn(DrillDays(week)).isNotEmpty =>
              () => _open(
                DrillDays(week),
                '${dayRange(week.first.day, week.last.day)} '
                '${monthLong(shown)}',
                _monthTitle(shown, history.thisMonth),
              ),
            _ => null,
          },
      ],
    );
  }

  List<Widget> _list(DateTime shown, Span span, String period) {
    final theme = Theme.of(context);
    final history = widget.history;
    final view = ref.watch(analyticsViewProvider);
    final one = view.months == 1;
    final categories = view.places ? null : history.categorySpend(span);
    final places = view.places ? history.places(span) : null;
    final count = categories?.length ?? places!.places.length;
    final take = _all ? count : math.min(count, _rows);
    final nothing = theme.textTheme.bodyLarge?.copyWith(
      color: AppColors.inkSoft,
    );
    final months = one ? const <MonthSpend>[] : history.monthly(view.months);

    return [
      Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: NightColors.rule)),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            LitTabs(
              labels: const ['Categories', 'Places'],
              selected: view.places ? 1 : 0,
              ruled: false,
              style: theme.textTheme.bodyLarge!.copyWith(
                fontWeight: FontWeight.w600,
              ),
              onChanged: (i) {
                setState(() => _all = false);
                ref.read(analyticsViewProvider.notifier).tab(places: i == 1);
              },
            ),
            if (count > _rows)
              TextButton(
                onPressed: () => setState(() => _all = !_all),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.only(left: 16),
                ),
                child: Text(_all ? 'Show less' : 'See all'),
              ),
          ],
        ),
      ),
      if (categories != null) ...[
        if (categories.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              !one
                  ? 'Nothing spent in these months.'
                  : shown == history.thisMonth
                  ? 'Nothing spent this month yet.'
                  : 'Nothing spent in '
                        '${_monthTitle(shown, history.thisMonth)}.',
              style: nothing,
            ),
          ),
        for (final c in categories.take(take))
          _categoryRow(
            c,
            switch (widget.budgets) {
              final budgets? when one => c.budgetCents(budgets),
              _ => null,
            },
            months,
            () {
              _open(
                DrillCategory(c.category.id, span),
                c.category.name,
                period,
              );
            },
          ),
      ],
      if (places != null) ...[
        if (places.places.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              places.anyPlaced
                  ? 'No repeat visits yet. A place shows up here once '
                        "you've been twice."
                  : 'No places yet. Add one to an entry and it shows up here.',
              style: nothing,
            ),
          ),
        for (final p in places.places.take(take))
          SpendRow(
            key: ValueKey(('place', p.key)),
            name: p.name,
            value: '${p.visits} visits',
            onTap: () => _open(DrillPlace(p.key, span), p.name, period),
          ),
      ],
    ];
  }

  Widget _categoryRow(
    CategorySpend c,
    int? budget,
    List<MonthSpend> months,
    VoidCallback onTap,
  ) {
    final over = budget == null ? 0 : c.cents - budget;
    final Widget? graphic;
    final double width;
    if (months.isNotEmpty) {
      width = 58;
      graphic = _MiniBars(
        months: months,
        cents: [
          for (final m in months)
            widget.history.categoryTotal(c.category.id, Span.month(m.month)),
        ],
      );
    } else if (budget != null) {
      width = 96;
      graphic = SizedBox(
        width: width,
        child: LinearProgressIndicator(
          value: (c.cents / budget).clamp(0, 1).toDouble(),
          minHeight: 4,
          borderRadius: BorderRadius.circular(2),
          backgroundColor: NightColors.rule,
          color: spendColor(c.cents, budget),
          semanticsLabel: '${c.category.name} budget used',
        ),
      );
    } else {
      width = 0;
      graphic = null;
    }
    return SpendRow(
      key: ValueKey(('category', c.category.id)),
      name: c.category.name,
      value: formatDollars(c.cents),
      // Under a dollar over would round to "$0 over".
      over: over <= 0
          ? null
          : '${over < 100 ? formatMoney(over) : formatDollars(over)} over',
      graphic: graphic,
      graphicWidth: width,
      onTap: onTap,
    );
  }
}

/// A category's months side by side, this one outlined while it runs.
class _MiniBars extends StatelessWidget {
  const _MiniBars({required this.months, required this.cents});

  final List<MonthSpend> months;
  final List<int> cents;

  @override
  Widget build(BuildContext context) {
    final most = cents.fold(1, math.max);
    final few = months.length <= 3;
    return ExcludeSemantics(
      child: SizedBox(
        width: 58,
        height: 22,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: few ? 3 : 2,
          children: [
            for (final (i, m) in months.indexed)
              Container(
                width: few ? 10 : 8,
                height: cents[i] == 0 ? 0 : math.max(3, 21 * cents[i] / most),
                decoration: BoxDecoration(
                  color: m.soFar ? null : NightColors.azure,
                  border: m.soFar
                      ? Border.all(color: NightColors.azure, width: 1.5)
                      : null,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PeriodName extends StatelessWidget {
  const _PeriodName(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Text(
    name,
    style: Theme.of(context).textTheme.bodyLarge
        ?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600),
  );
}

String _short(DateTime month) => monthLong(month).substring(0, 3);

/// The year joins in once the month's name alone could mean this one.
String _monthTitle(DateTime month, DateTime thisMonth) {
  final back =
      (thisMonth.year - month.year) * 12 + thisMonth.month - month.month;
  return back > 11 ? monthName(month) : monthLong(month);
}

/// The line under one month's total; empty with nothing before it.
@visibleForTesting
String comparisonLine(Comparison? c) {
  if (c == null) return '';
  final before = monthLong(c.before);
  final difference = c.differenceCents;
  if (difference == null) {
    return '${formatDollars(c.beforeCents)} in $before';
  }
  final than = c.sameDays ? 'this time last month' : before;
  if (difference.abs() < 50) return 'The same as $than';
  return '${formatDollars(difference.abs())} '
      '${difference > 0 ? 'more' : 'less'} than $than';
}

/// The line under several months' total; empty before one has finished.
@visibleForTesting
String averageLine(MonthAverage? a) {
  if (a == null) return '';
  if (a.months == 1) {
    return '${formatDollars(a.cents)} in ${monthLong(a.latest)}';
  }
  return '${formatDollars(a.cents)} a month on average';
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      child: Text(
        'Nothing to chart yet. Log an entry and it shows up here.',
        style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(color: AppColors.inkSoft),
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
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

class _Loading extends StatelessWidget {
  const _Loading({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget gap(double height) => SizedBox(height: height);
    return Skeleton(
      label: 'Loading your spending',
      onRetry: onRetry,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: Alignment.centerLeft,
                heightFactor: 1,
                child: SkeletonText(style: text.bodyLarge, width: 100),
              ),
            ),
            gap(4),
            SkeletonText(style: text.displayLarge, width: 180),
            gap(4),
            SkeletonText(style: text.bodyLarge, width: 260),
            gap(8),
            const SkeletonBox(width: double.infinity, height: 112, radius: 14),
            gap(8),
            SkeletonText(style: text.bodyLarge, width: 180),
            for (var i = 0; i < _rows; i++) ...[
              gap(12),
              const SkeletonBox(width: double.infinity, height: 40),
            ],
          ],
        ),
      ),
    );
  }
}
