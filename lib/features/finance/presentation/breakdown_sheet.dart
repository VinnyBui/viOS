import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../data/finance_providers.dart';
import '../domain/money.dart';
import 'category_style.dart';

/// Every expense category of [month], the ones in trouble first.
void showBreakdownSheet(BuildContext context, DateTime month) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: NightColors.card,
    builder: (_) => _BreakdownSheet(month: month),
  );
}

class _BreakdownSheet extends ConsumerWidget {
  const _BreakdownSheet({required this.month});

  final DateTime month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(financeMonthProvider(month)).value;
    if (data == null) return const SizedBox.shrink();
    // Clear of the system's gesture bar.
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Expense categories',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: 8),
            for (final (i, c) in data.expensesByTrouble.indexed) ...[
              if (i > 0) const Divider(height: 1, color: NightColors.rule),
              _Row(
                name: c.name,
                spentCents: data.spentCents(c.id),
                budgetCents: c.budgetCents,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.name,
    required this.spentCents,
    required this.budgetCents,
  });

  final String name;
  final int spentCents, budgetCents;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final left = budgetCents - spentCents;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The amount drops under a name too long to share the line.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                Text(name, style: text.bodyLarge),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    left < 0
                        ? '${formatMoney(-left)} over'
                        : '${formatMoney(left)} left',
                    style: text.titleMedium?.copyWith(
                      color: left < 0 ? AppColors.seal : AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: budgetCents == 0
                    ? (spentCents > 0 ? 1 : 0)
                    : (spentCents / budgetCents).clamp(0, 1).toDouble(),
                minHeight: 6,
                backgroundColor: NightColors.rule,
                color: spendColor(spentCents, budgetCents),
                semanticsLabel: '$name budget used',
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${formatMoney(spentCents)} of ${formatMoney(budgetCents)}',
              style: text.bodySmall?.copyWith(color: AppColors.inkSoft),
            ),
          ],
        ),
      ),
    );
  }
}
