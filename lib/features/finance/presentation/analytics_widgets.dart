import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/press_in.dart';
import '../domain/money.dart';
import 'category_style.dart';
import 'month_switcher.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Mon 30 Nov".
String shortDay(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} '
    '${monthLong(d).substring(0, 3)}';

/// "1–21 December", or "1 December" on the 1st.
String monthSoFar(DateTime to) =>
    '${to.day == 1 ? '1' : '1–${to.day}'} ${monthLong(to)}';

/// Spent against the month's budget: a bar, then what's left or over.
class BudgetLine extends StatelessWidget {
  const BudgetLine({
    super.key,
    required this.name,
    required this.spentCents,
    required this.budgetCents,
  });

  final String name;
  final int spentCents, budgetCents;

  @override
  Widget build(BuildContext context) {
    final left = budgetCents - spentCents;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: (spentCents / budgetCents).clamp(0, 1).toDouble(),
            minHeight: 6,
            backgroundColor: NightColors.rule,
            color: spendColor(spentCents, budgetCents),
            semanticsLabel: '$name budget used',
          ),
        ),
        const SizedBox(height: 6),
        Text(
          left < 0
              ? '${formatMoney(-left)} over · budget ${formatMoney(budgetCents)}'
              : '${formatMoney(left)} left of ${formatMoney(budgetCents)}',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: left < 0 ? AppColors.seal : AppColors.inkSoft),
        ),
      ],
    );
  }
}

/// A ruled row with a name, an amount and, when it opens something, a
/// chevron. The amount moves under the name rather than squeeze it.
class AmountRow extends StatelessWidget {
  const AmountRow({
    super.key,
    required this.title,
    required this.cents,
    this.subtitle,
    this.below,
    this.onTap,
    this.titleWeight,
    this.minHeight = 48,
  });

  final String title;
  final int cents;
  final String? subtitle;

  /// Runs the row's full width under the name and amount.
  final Widget? below;
  final VoidCallback? onTap;
  final FontWeight? titleWeight;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final amountText = formatMoney(cents);
    final amountStyle = text.titleMedium?.copyWith(fontWeight: FontWeight.w700);
    final onTap = this.onTap;

    final row = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final painter = TextPainter(
                text: TextSpan(text: amountText, style: amountStyle),
                textDirection: TextDirection.ltr,
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout();
              final stacked = painter.width > constraints.maxWidth * 0.45;
              painter.dispose();
              final amount = Text(amountText, style: amountStyle);
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: text.bodyLarge?.copyWith(
                            fontWeight: titleWeight,
                          ),
                        ),
                        if (subtitle case final subtitle?)
                          Text(subtitle, style: text.bodySmall),
                        if (stacked)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: amount,
                          ),
                      ],
                    ),
                  ),
                  if (!stacked) ...[const SizedBox(width: 12), amount],
                  const SizedBox(width: 12),
                  // Kept empty on a row that opens nothing, so amounts line up.
                  SizedBox(
                    width: 18,
                    child: onTap == null
                        ? null
                        : const Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: AppColors.inkSoft,
                          ),
                  ),
                ],
              );
            },
          ),
          ?below,
        ],
      ),
    );

    if (onTap == null) return MergeSemantics(child: row);
    return Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: PressIn(
          onTap: onTap,
          child: MergeSemantics(child: row),
        ),
      ),
    );
  }
}
