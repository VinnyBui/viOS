import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/press_in.dart';
import '../domain/analytics.dart';
import '../domain/money.dart';
import 'month_switcher.dart';

/// Spending by month: six places with this month last, so a short history
/// leaves the earlier ones empty. Tapping a bar opens its month.
class SpendingChart extends StatelessWidget {
  const SpendingChart({super.key, required this.months, required this.onTap});

  /// Oldest first, ending with the current month.
  final List<MonthSpend> months;
  final ValueChanged<DateTime> onTap;

  static const _plot = 136.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final label = text.labelSmall!;
    final step = axisStep(months.fold(0, (m, s) => math.max(m, s.cents)));
    double widthOf(String s) {
      final painter = TextPainter(
        text: TextSpan(text: s, style: label),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final gutter = [for (var i = 1; i <= 3; i++) widthOf(axisLabel(step * i))]
        .reduce(math.max);
    final line = scaler.scale(label.fontSize!) * 1.35;
    final top = line / 2;
    final height = top + _plot + line * 2 + 4;
    final current = months.last;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${monthLong(current.month).substring(0, 3)} so far '
          '${formatMoney(current.cents)}',
          textAlign: TextAlign.end,
          style: text.labelMedium?.copyWith(
            color: AppColors.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final left = math.min(gutter + 8, constraints.maxWidth / 4);
              final slot = (constraints.maxWidth - left) / historyMonths;
              final first = historyMonths - months.length;
              return Stack(
                children: [
                  // Under the drawing, so the pressed fill sits behind it.
                  for (final (i, m) in months.indexed)
                    Positioned(
                      left: left + slot * (first + i),
                      width: slot,
                      top: 0,
                      bottom: 0,
                      child: Semantics(
                        button: true,
                        label:
                            '${monthLong(m.month)}${m.soFar ? ' so far' : ''}, '
                            '${formatMoney(m.cents)}',
                        child: Material(
                          type: MaterialType.transparency,
                          child: PressFill(
                            onTap: () => onTap(m.month),
                            radius: BorderRadius.circular(8),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: CustomPaint(
                          painter: _ChartPainter(
                            months: months,
                            step: step,
                            left: left,
                            top: top,
                            label: label,
                            scaler: scaler,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The gap between the three gridlines: a round number that fits [maxCents].
@visibleForTesting
int axisStep(int maxCents) {
  if (maxCents <= 0) return 10000;
  var unit = 100;
  while (true) {
    for (final tenths in const [10, 20, 25, 50]) {
      final step = unit * tenths ~/ 10;
      if (step * 3 >= maxCents) return step;
    }
    unit *= 10;
  }
}

/// "$2,000", "$200k" or "$1.5M".
@visibleForTesting
String axisLabel(int cents) {
  String short(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
  if (cents >= 100000000) return '\$${short(cents / 100000000)}M';
  if (cents >= 1000000) return '\$${short(cents / 100000)}k';
  final full = formatMoney(cents);
  return full.endsWith('.00') ? full.substring(0, full.length - 3) : full;
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.months,
    required this.step,
    required this.left,
    required this.top,
    required this.label,
    required this.scaler,
  });

  final List<MonthSpend> months;
  final int step;
  final double left, top;
  final TextStyle label;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final base = top + SpendingChart._plot;
    final rule = Paint()..color = NightColors.rule;
    for (var i = 1; i <= 3; i++) {
      final y = base - SpendingChart._plot * i / 3;
      canvas.drawRect(Rect.fromLTRB(left, y, size.width, y + 1), rule);
      _text(canvas, axisLabel(step * i), Offset(0, y), left - 4, label);
    }

    final slot = (size.width - left) / historyMonths;
    final width = math.min(30.0, slot * 0.64);
    final first = historyMonths - months.length;
    for (final (i, m) in months.indexed) {
      final x = left + slot * (first + i) + slot / 2;
      var height = SpendingChart._plot * m.cents / (step * 3);
      // A month with a little spending still shows.
      if (m.cents > 0) height = math.max(height, 2);
      if (height > 0) {
        final bar = RRect.fromRectAndCorners(
          Rect.fromLTWH(x - width / 2, base - height, width, height),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        );
        if (m.soFar) {
          // Faded and dashed: the month isn't over.
          canvas.drawRRect(
            bar,
            Paint()..color = NightColors.azure.withValues(alpha: 0.25),
          );
          final stroke = Paint()
            ..color = NightColors.azure
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5;
          for (final metric in (Path()..addRRect(bar)).computeMetrics()) {
            for (var d = 0.0; d < metric.length; d += 7) {
              canvas.drawPath(metric.extractPath(d, d + 4), stroke);
            }
          }
        } else {
          canvas.drawRRect(bar, Paint()..color = NightColors.azure);
        }
      }
      final name = m.soFar
          ? label.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700)
          : label.copyWith(color: AppColors.inkSoft);
      final line = scaler.scale(label.fontSize!) * 1.35;
      _text(
        canvas,
        monthLong(m.month).substring(0, 3),
        Offset(x, base + 4 + line / 2),
        slot - 2,
        name,
        centred: true,
      );
      if (m.soFar) {
        _text(
          canvas,
          'so far',
          Offset(x, base + 4 + line * 1.5),
          slot - 2,
          label,
          centred: true,
        );
      }
    }
    canvas.drawRect(
      Rect.fromLTRB(left, base, size.width, base + 1),
      Paint()..color = AppColors.inkMuted,
    );
  }

  /// Draws [s] centred on [at]'s height, shrunk to [maxWidth] if wider.
  void _text(
    Canvas canvas,
    String s,
    Offset at,
    double maxWidth,
    TextStyle style, {
    bool centred = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final scale = math.min(1.0, maxWidth / painter.width);
    canvas
      ..save()
      ..translate(
        at.dx - (centred ? painter.width * scale / 2 : 0),
        at.dy - painter.height * scale / 2,
      )
      ..scale(scale);
    painter
      ..paint(canvas, Offset.zero)
      ..dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.months != months ||
      old.step != step ||
      old.left != left ||
      old.scaler != scaler;
}
