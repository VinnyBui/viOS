import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/press_in.dart';
import '../domain/money.dart';
import 'category_style.dart';
import 'month_switcher.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String shortDay(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} '
    '${monthLong(d).substring(0, 3)}';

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

/// The amount moves under the name rather than squeeze it.
class AmountRow extends StatelessWidget {
  const AmountRow({
    super.key,
    required this.title,
    required this.cents,
    this.figure,
    this.subtitle,
    this.below,
    this.onTap,
    this.titleWeight,
    this.minHeight = 48,
  });

  final String title;
  final int cents;

  /// Shown on the right in place of [cents].
  final String? figure;
  final String? subtitle;

  final Widget? below;
  final VoidCallback? onTap;
  final FontWeight? titleWeight;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final amountText = figure ?? formatMoney(cents);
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

/// A category or place: its name, a small graphic, a whole figure. The graphic
/// and the figure drop under the name when they would squeeze it.
class SpendRow extends StatelessWidget {
  const SpendRow({
    super.key,
    required this.name,
    required this.value,
    required this.onTap,
    this.over,
    this.graphic,
    this.graphicWidth = 0,
  });

  final String name, value;
  final VoidCallback onTap;

  /// "$86 over", under the name.
  final String? over;

  final Widget? graphic;
  final double graphicWidth;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final valueStyle = text.titleMedium?.copyWith(fontWeight: FontWeight.w700);
    double widthOf(String s, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: text.bodyLarge),
        if (over case final over?)
          Text(over, style: text.labelMedium?.copyWith(color: AppColors.seal)),
      ],
    );
    final figure = Text(value, style: valueStyle);
    const chevron = Icon(
      Icons.chevron_right,
      size: 18,
      color: AppColors.inkSoft,
    );

    final row = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      alignment: Alignment.center,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final longestWord = name
              .split(' ')
              .map((w) => widthOf(w, text.bodyLarge))
              .fold(0.0, math.max);
          final nameNeeds = math.max(
            longestWord,
            math.min(widthOf(name, text.bodyLarge), scaler.scale(88)),
          );
          final figureWidth = math.max(52.0, widthOf(value, valueStyle));
          final stacked =
              nameNeeds +
                  (graphic == null ? 0 : graphicWidth + 12) +
                  figureWidth +
                  26 >
              constraints.maxWidth;
          if (stacked) {
            return Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title,
                      Wrap(
                        spacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ?graphic,
                          FittedBox(fit: BoxFit.scaleDown, child: figure),
                        ],
                      ),
                    ],
                  ),
                ),
                chevron,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: title),
              const SizedBox(width: 12),
              if (graphic case final graphic?) ...[
                graphic,
                const SizedBox(width: 12),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 52),
                child: Text(value, textAlign: TextAlign.end, style: valueStyle),
              ),
              const SizedBox(width: 8),
              chevron,
            ],
          );
        },
      ),
    );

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
