import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/skeleton.dart';
import '../data/finance_providers.dart';
import '../domain/analytics.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';
import 'analytics_widgets.dart';
import 'delete_entry.dart';

/// Which number was tapped, and what it was called.
class AnalyticsDrill {
  const AnalyticsDrill(this.filter, this.name);

  final DrillIn filter;
  final String name;
}

/// The entries behind a month, a category or a place, newest first.
class AnalyticsEntriesScreen extends ConsumerStatefulWidget {
  const AnalyticsEntriesScreen({super.key, required this.drill});

  final AnalyticsDrill drill;

  @override
  ConsumerState<AnalyticsEntriesScreen> createState() =>
      _AnalyticsEntriesScreenState();
}

class _AnalyticsEntriesScreenState
    extends ConsumerState<AnalyticsEntriesScreen> {
  /// Deleted entries, gone before the history is read again.
  final _hidden = <String>{};

  Future<void> _open(Transaction t, SpendingHistory history) async {
    final deleted = await context.push<Transaction>(Routes.entry, extra: t);
    if (deleted == null || !mounted) return;
    await deleteEntry(
      context,
      deleted,
      categoryName: history.categories[deleted.categoryId]?.name,
      hide: () => setState(() => _hidden.add(deleted.id)),
      unhide: () {
        if (mounted) setState(() => _hidden.remove(deleted.id));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(spendingHistoryProvider);
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: 'Back',
                    color: AppColors.ink,
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ),
              Expanded(
                child: switch (history) {
                  AsyncValue(:final value?) => _list(context, value),
                  AsyncValue(:final error?, isLoading: false) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          error is FinanceFailure
                              ? error.message
                              : "Couldn't load these entries. Try again.",
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                        const SizedBox(height: 20),
                        OutlinedButton(
                          onPressed: () =>
                              ref.invalidate(spendingHistoryProvider),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                  _ => Skeleton(
                    label: 'Loading entries',
                    onRetry: () => ref.invalidate(spendingHistoryProvider),
                    child: const Padding(
                      padding: EdgeInsets.fromLTRB(24, 0, 24, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBox(width: 160, height: 28),
                          SizedBox(height: 12),
                          SkeletonBox(width: 200, height: 36),
                          SizedBox(height: 24),
                          SkeletonBox(width: double.infinity, height: 48),
                          SizedBox(height: 12),
                          SkeletonBox(width: double.infinity, height: 48),
                        ],
                      ),
                    ),
                  ),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, SpendingHistory history) {
    final theme = Theme.of(context);
    final filter = widget.drill.filter;
    final entries = [
      for (final t in history.drillIn(filter))
        if (!_hidden.contains(t.id)) t,
    ];
    final total = entries.fold(0, (s, t) => s + t.amountCents);
    final count = entries.length;
    final counted = count == 1 ? '1 entry' : '$count entries';
    final summary = switch (filter) {
      _ when count == 0 => 'No entries here.',
      DrillCategory() => '$counted · ${monthSoFar(history.today)}',
      DrillPlace() =>
        '${count == 1 ? '1 visit' : '$count visits'} · last 6 months',
      DrillMonth() || DrillOther() => counted,
    };

    // A category's budget, while the month is still loading too.
    int? budget;
    if (filter case DrillCategory(:final categoryId)) {
      final month = ref.watch(financeMonthProvider(history.thisMonth)).value;
      final category = history.categories[categoryId];
      if (month != null && category != null) {
        budget = CategorySpend(
          category: category,
          cents: total,
        ).budgetCents(month);
      }
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      itemCount: count + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    widget.drill.name,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatMoney(total),
                    style: theme.textTheme.displaySmall,
                  ),
                ),
                if (budget != null)
                  BudgetLine(
                    name: widget.drill.name,
                    spentCents: total,
                    budgetCents: budget,
                  ),
                const SizedBox(height: 8),
                Text(
                  summary,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          );
        }
        final t = entries[i - 1];
        final category = history.categories[t.categoryId]?.name;
        final place = t.location?.trim() ?? '';
        final note = t.note.trim();
        return AmountRow(
          key: ValueKey(t.id),
          title: place.isNotEmpty ? place : category ?? 'No category',
          titleWeight: FontWeight.w500,
          subtitle: [
            shortDay(t.date),
            // Not where it would only repeat the title.
            if (filter is! DrillCategory && place.isNotEmpty) ?category,
            if (place.isEmpty && note.isNotEmpty) note,
          ].join(' · '),
          cents: t.amountCents,
          minHeight: 64,
          onTap: () => _open(t, history),
        );
      },
    );
  }
}
