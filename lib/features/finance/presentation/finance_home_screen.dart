import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glow_backdrop.dart';
import '../../../core/widgets/press_scale.dart';
import '../../auth/data/supabase_auth_repository.dart';
import '../data/finance_providers.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import '../domain/money.dart';

/// The month at a glance: what's left to spend, each expense category, and
/// the latest transactions.
class FinanceHomeScreen extends ConsumerWidget {
  const FinanceHomeScreen({super.key});

  static const _recentCount = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final month = DateTime(today.year, today.month);
    final data = ref.watch(financeMonthProvider(month));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        floatingActionButton: data.hasValue && data.requireValue.hasBudget
            ? PressScale(
                child: FloatingActionButton(
                  tooltip: 'Add transaction',
                  onPressed: () => ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text('Adding transactions is coming next.'),
                      ),
                    ),
                  child: const Icon(Icons.add, size: 28),
                ),
              )
            : null,
        // The glow stays put behind the status bar; content scrolls over it
        // and is clipped below the bar so it never runs under the clock.
        body: Stack(
          children: [
            const Positioned(top: 0, left: 0, right: 0, child: GlowBackdrop()),
            SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TopBar(month: month),
                    switch (data) {
                      AsyncValue(:final value?) => _MonthBody(
                        month: value,
                        today: today,
                        recentCount: _recentCount,
                      ),
                      AsyncValue(:final error?) => _ErrorBody(
                        message: error is FinanceFailure
                            ? error.message
                            : "Couldn't load this month. Try again.",
                        onRetry: () =>
                            ref.invalidate(financeMonthProvider(month)),
                      ),
                      _ => const _LoadingBody(),
                    },
                    // Clears the floating add button and the system bar.
                    SizedBox(height: 96 + MediaQuery.paddingOf(context).bottom),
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

/// The month in a pill, and sign out.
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
      padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
      child: Row(
        children: [
          Flexible(
            child: Container(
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
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Sign out',
            color: AppColors.ink,
            icon: const Icon(Icons.logout),
            // The router redirect sends us to login once the session clears.
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
          ),
        ],
      ),
    );
  }
}

class _MonthBody extends StatelessWidget {
  const _MonthBody({
    required this.month,
    required this.today,
    required this.recentCount,
  });

  final FinanceMonth month;
  final DateTime today;
  final int recentCount;

  @override
  Widget build(BuildContext context) {
    if (!month.hasBudget) return const _NoBudgetBody();

    final theme = Theme.of(context);
    final left = month.leftToSpendCents;
    final colors = _CategoryColors(month);
    final recent = month.newestFirst.take(recentCount).toList();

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
            ],
          ),
        ),
        const SizedBox(height: 28),
        _CardRow(month: month, colors: colors),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Recent', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                'This week · ${formatMoney(-month.outThisWeekCents(today))} out',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 4),
              if (recent.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Nothing logged this month yet.',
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
                    today: today,
                    colors: colors,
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

/// The "All transactions" card, then one card per expense category.
class _CardRow extends StatelessWidget {
  const _CardRow({required this.month, required this.colors});

  final FinanceMonth month;
  final _CategoryColors colors;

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
                (count == 1 ? '1 this month' : '$count this month', false),
                ('${formatMoney(-month.outCents)} out', true),
              ],
            ),
            for (final c in month.expenses) ...[
              const SizedBox(width: 10),
              _expenseCard(c),
            ],
          ],
        ),
      ),
    );
  }

  Widget _expenseCard(Category c) {
    final spent = month.spentCents(c.id);
    final left = c.budgetCents - spent;
    final over = left < 0;
    return _Card(
      background: NightColors.card,
      tile: colors.of(c),
      icon: categoryIcon(c.icon),
      iconColor: Colors.white,
      name: c.name,
      lines: [
        if (over)
          ('${formatMoney(-left)} over', true)
        else
          ('${formatMoney(left)} left of ${formatMoney(c.budgetCents)}', false),
      ],
      over: over,
      progress: c.budgetCents == 0
          ? (spent > 0 ? 1 : 0)
          : (spent / c.budgetCents).clamp(0, 1).toDouble(),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.background,
    required this.tile,
    required this.icon,
    required this.iconColor,
    required this.name,
    required this.lines,
    this.progress,
    this.over = false,
  });

  final Color background, tile, iconColor;
  final IconData icon;
  final String name;

  /// Each line's text, and whether it's emphasised.
  final List<(String, bool)> lines;

  /// Share of the budget spent, 0 to 1; null for no bar.
  final double? progress;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = progress;
    return MergeSemantics(
      child: Container(
        width: 148,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _IconTile(color: tile, icon: icon, iconColor: iconColor, size: 40),
            const SizedBox(height: 16),
            Text(name, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            for (final (text, strong) in lines)
              Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: over
                      ? AppColors.seal
                      : strong
                      ? AppColors.ink
                      : AppColors.inkSoft,
                  fontWeight: strong ? FontWeight.w600 : null,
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
                  color: over ? AppColors.seal : AppColors.inkSoft,
                  semanticsLabel: '$name budget used',
                ),
              ),
            ],
          ],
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
    required this.today,
    required this.colors,
  });

  final Transaction transaction;
  final Category? category;
  final bool income;
  final DateTime today;
  final _CategoryColors colors;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  String get _day {
    final d = transaction.date;
    if (d.year == today.year && d.month == today.month && d.day == today.day) {
      return 'Today';
    }
    return '${_weekdays[d.weekday - 1]} ${d.day}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = category;
    final name = c?.name ?? 'No category';
    final title = transaction.note.trim().isEmpty ? name : transaction.note;
    final cents = income ? transaction.amountCents : -transaction.amountCents;

    final amountText = formatMoney(cents, signed: true);
    final amountStyle = theme.textTheme.titleMedium?.copyWith(
      color: income ? AppColors.teal : AppColors.ink,
    );
    final amount = Text(amountText, style: amountStyle);

    return MergeSemantics(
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
                _IconTile(
                  color: c == null ? NightColors.rule : colors.of(c),
                  icon: c == null ? Icons.help_outline : categoryIcon(c.icon),
                  iconColor: Colors.white,
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.bodyLarge),
                      Text('$name · $_day', style: theme.textTheme.bodySmall),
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
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.color,
    required this.icon,
    required this.iconColor,
    required this.size,
  });

  final Color color, iconColor;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: size * 0.55, color: iconColor),
      ),
    );
  }
}

/// Each category keeps one tile colour everywhere on the screen. Expenses
/// take the glow colours in order; income is teal; everything else that
/// goes out (bills, savings, debt) shares the quiet lavender.
class _CategoryColors {
  _CategoryColors(FinanceMonth month)
    : _byId = {
        for (final (i, c) in month.expenses.indexed)
          c.id: NightColors.tiles[i % NightColors.tiles.length],
        for (final c in month.categories)
          if (c.group == BudgetGroup.income)
            c.id: NightColors.incomeTile
          else if (c.group != BudgetGroup.expenses)
            c.id: AppColors.outline,
      };

  final Map<String, Color> _byId;

  Color of(Category c) => _byId[c.id] ?? NightColors.rule;
}

IconData categoryIcon(CategoryIcon icon) => switch (icon) {
  CategoryIcon.charging => Icons.bolt,
  CategoryIcon.food => Icons.ramen_dining_outlined,
  CategoryIcon.care => Icons.water_drop_outlined,
  CategoryIcon.shopping => Icons.shopping_bag_outlined,
  CategoryIcon.misc => Icons.more_horiz,
  CategoryIcon.pay => Icons.arrow_upward,
  CategoryIcon.savings => Icons.savings_outlined,
  CategoryIcon.bill => Icons.receipt_long_outlined,
  CategoryIcon.loan => Icons.credit_card_outlined,
};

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
        ],
      ),
    );
  }
}

class _LoadingBody extends StatelessWidget {
  const _LoadingBody();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: 120),
      child: Center(
        child: SizedBox.square(
          dimension: 28,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      ),
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message, required this.onRetry});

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
