import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/module_title.dart';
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
import 'month_switcher.dart';
import 'spending_chart.dart';

/// How this month compares: the total, six months, the biggest categories
/// and the top places. It covers now, whatever month Home is viewing.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  final _question = TextEditingController();
  final _focus = FocusNode();

  bool _folded = false;

  @override
  void dispose() {
    _question.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send(String question) async {
    _focus.unfocus();
    _question.clear();
    final error = await ref.read(askChatProvider.notifier).send(question);
    final keep = switch (error) {
      AskError.offline || AskError.failed || AskError.signedOut => true,
      _ => false,
    };
    if (keep && mounted && _question.text.isEmpty) _question.text = question;
  }

  bool _onScroll(UserScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final folded = switch (n.direction) {
      ScrollDirection.reverse => !_focus.hasFocus,
      ScrollDirection.forward => false,
      ScrollDirection.idle => _folded,
    };
    if (folded != _folded) setState(() => _folded = folded);
    return false;
  }

  void _unfold() {
    setState(() => _folded = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(askAccessProvider, (_, next) {
      if (!next.isLoading && !next.hasError && next.value?.enabled == true) {
        unawaited(ref.read(askRepositoryProvider).refreshSearch());
      }
    });
    final access = ref.watch(askAccessProvider);
    // A reload keeps the last answer, so the box doesn't blink on each visit.
    final canAsk = !access.hasError && access.value?.enabled == true;
    final chat = ref.watch(askChatProvider);
    final chatOpen = canAsk && chat.open;
    final thisMonth = ref.watch(thisMonthProvider);
    final history = ref.watch(spendingHistoryProvider);
    // For this month's budgets.
    final month = ref.watch(financeMonthProvider(thisMonth));
    final failed = [
      history,
      month,
    ].where((v) => !v.hasValue && v.hasError && !v.isLoading).firstOrNull;
    void retry() {
      ref.invalidate(spendingHistoryProvider);
      ref.invalidate(financeMonthProvider(thisMonth));
    }

    final loaded = history.value;
    final box = canAsk && loaded != null && month.hasValue && !loaded.isEmpty;

    final charts = LayoutBuilder(
      builder: (context, available) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(alignment: Alignment.centerLeft, child: ModuleTitle()),
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: NotificationListener<UserScrollNotification>(
                    onNotification: _onScroll,
                    child: AnimatedSwitcher(
                      duration: Motion.fast,
                      reverseDuration: Motion.exit,
                      switchInCurve: Motion.easeOut,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...previous, ?current],
                      ),
                      child: switch ((history.value, month.value)) {
                        (final history?, final month?) => SingleChildScrollView(
                          key: const PageStorageKey('page'),
                          padding: EdgeInsets.only(bottom: box ? 56 : 0),
                          child: history.isEmpty
                              ? const _Empty()
                              : _Page(history: history, month: month),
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
                ),
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: _AskButton(show: box && _folded, onTap: _unfold),
                ),
              ],
            ),
          ),
          _Fold(
            child: box && !_folded
                ? ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: math.min(
                        MediaQuery.sizeOf(context).height * 0.45,
                        available.maxHeight * 0.55,
                      ),
                    ),
                    child: AskDock(
                      controller: _question,
                      focus: _focus,
                      questions: sampleQuestions(
                        loaded.topPlaces().places.firstOrNull?.name,
                      ),
                      onSend: chat.sending ? null : _send,
                      onBackToChat: chat.turns.isEmpty
                          ? null
                          : ref.read(askChatProvider.notifier).show,
                    ),
                  )
                : null,
          ),
        ],
      ),
    );

    return PopScope(
      canPop: !chatOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(askChatProvider.notifier).close();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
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

class _Fold extends StatelessWidget {
  const _Fold({required this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final content = child ?? const SizedBox(width: double.infinity);
    // AnimatedSize throws on a zero duration, so under reduced motion it's
    // left out and the child only fades in.
    if (Motion.reduced(context)) {
      return TweenAnimationBuilder(
        key: ValueKey(child != null),
        tween: Tween(begin: 0.0, end: 1.0),
        duration: Motion.fast,
        curve: Motion.easeOut,
        builder: (context, opacity, child) =>
            Opacity(opacity: opacity, child: child),
        child: content,
      );
    }
    return AnimatedSize(
      duration: Motion.medium,
      curve: Motion.easeOut,
      alignment: Alignment.topCenter,
      child: content,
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

class _Page extends StatelessWidget {
  const _Page({required this.history, required this.month});

  final SpendingHistory history;
  final FinanceMonth month;

  void _open(BuildContext context, DrillIn filter, String name) => context.push(
    Routes.analyticsEntries,
    extra: AnalyticsDrill(filter, name),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = history.biggestCategories();
    final places = history.topPlaces();
    final unplaced = places.unplacedCount;
    final nothing = theme.textTheme.bodyLarge?.copyWith(
      color: AppColors.inkSoft,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Totals(history: history),
        const _Heading('6 months'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: SpendingChart(
            months: history.monthly,
            onTap: (m) => _open(context, DrillMonth(m), monthLong(m)),
          ),
        ),
        const _Heading('Biggest categories', 'This month'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (categories.top.isEmpty)
                Text('Nothing spent this month yet.', style: nothing),
              for (final c in categories.top)
                AmountRow(
                  title: c.category.name,
                  cents: c.cents,
                  below: switch (c.budgetCents(month)) {
                    final budget? => BudgetLine(
                      name: c.category.name,
                      spentCents: c.cents,
                      budgetCents: budget,
                    ),
                    null => null,
                  },
                  onTap: () => _open(
                    context,
                    DrillCategory(c.category.id),
                    c.category.name,
                  ),
                ),
            ],
          ),
        ),
        const _Heading('Top places', 'Last 6 months'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (places.places.isEmpty)
                Text(
                  'No places yet. Add one to an entry and it shows up here.',
                  style: nothing,
                ),
              for (final p in places.places)
                AmountRow(
                  title: p.name,
                  titleWeight: FontWeight.w500,
                  subtitle: p.visits == 1 ? '1 visit' : '${p.visits} visits',
                  cents: p.cents,
                  onTap: () => _open(context, DrillPlace(p.key), p.name),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          child: unplaced == 0 || places.places.isEmpty
              ? null
              : Text(
                  unplaced == 1
                      ? "1 entry has no place and isn't counted."
                      : "$unplaced entries have no place and aren't counted.",
                  style: theme.textTheme.bodySmall,
                ),
        ),
      ],
    );
  }
}

/// This month so far, against last month, in its three parts, and what was
/// saved.
class _Totals extends StatelessWidget {
  const _Totals({required this.history});

  final SpendingHistory history;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spending = history.spending;
    final comparison = history.comparison;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Spent, ${monthSoFar(history.today)}',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 4),
          // Never truncate an amount: shrink it to fit instead.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatMoney(spending.totalCents),
              style: theme.textTheme.displayLarge,
            ),
          ),
          if (comparison != null) ...[
            const SizedBox(height: 8),
            Text(
              comparisonLine(comparison),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: NightColors.note,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'All of ${monthLong(comparison.lastFrom)}: '
              '${formatMoney(comparison.lastFullCents)}',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: const BoxDecoration(
              border: Border.symmetric(
                horizontal: BorderSide(color: NightColors.rule),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  for (final (label, cents) in [
                    ('Expenses', spending.expensesCents),
                    ('Bills', spending.billsCents),
                    ('Debt', spending.debtCents),
                  ])
                    // Thirds, until an amount needs more and they wrap.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: (constraints.maxWidth - 24) / 3,
                      ),
                      child: MergeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: theme.textTheme.labelMedium),
                            Text(
                              formatMoney(cents),
                              style: theme.textTheme.titleMedium,
                            ),
                          ],
                        ),
                      ),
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

/// "$135.15 more than 1–21 November, $2,087.30."
@visibleForTesting
String comparisonLine(Comparison c) {
  final last = '${monthSoFar(c.lastTo)}, ${formatMoney(c.lastCents)}.';
  final difference = c.differenceCents;
  if (difference == 0) return 'The same as $last';
  return '${formatMoney(difference.abs())} '
      '${difference > 0 ? 'more' : 'less'} than $last';
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, [this.note]);

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.headlineSmall),
          ),
          if (note case final note?)
            Text(note, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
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
            SkeletonText(style: text.bodyLarge, width: 150),
            gap(4),
            SkeletonText(style: text.displayLarge, width: 250),
            gap(8),
            SkeletonText(style: text.bodyLarge, width: 300),
            SkeletonText(style: text.bodySmall, width: 180),
            gap(16),
            const SkeletonBox(width: double.infinity, height: 56),
            gap(12),
            const SkeletonBox(width: double.infinity, height: 48, radius: 14),
            gap(32),
            SkeletonText(style: text.headlineSmall, width: 120),
            gap(12),
            const SkeletonBox(width: double.infinity, height: 180, radius: 14),
            gap(32),
            SkeletonText(style: text.headlineSmall, width: 200),
            gap(12),
            const SkeletonBox(width: double.infinity, height: 44),
            gap(12),
            const SkeletonBox(width: double.infinity, height: 44),
          ],
        ),
      ),
    );
  }
}
