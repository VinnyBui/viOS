import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/press_in.dart';
import '../domain/analytics.dart';
import '../domain/money.dart';
import 'month_switcher.dart';

String _short(DateTime month) => monthLong(month).substring(0, 3);

/// "$840", "$2.6k", "$1.2M": what fits over one of six months.
@visibleForTesting
String compactDollars(int cents) {
  if (cents >= 99995000) return '\$${(cents / 100000000).toStringAsFixed(1)}M';
  if (cents >= 99950) return '\$${(cents / 100000).toStringAsFixed(1)}k';
  return formatDollars(cents);
}

final _grey = AppColors.inkMuted.withValues(alpha: 0.5);

/// What every chart draws with. Text follows the system font size, and shrinks
/// rather than cut an amount when its place is too narrow.
class _Ink {
  _Ink(BuildContext context)
    : label = Theme.of(context).textTheme.labelSmall!,
      scaler = MediaQuery.textScalerOf(context);

  final TextStyle label;
  final TextScaler scaler;

  /// The height of one line of [label].
  double get line => scaler.scale(label.fontSize!) * 1.35;

  TextPainter _painter(String s, Color color) => TextPainter(
    text: TextSpan(
      text: s,
      style: label.copyWith(color: color),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  /// Where [s] lands with its top at [top], [at] of it left of [x].
  Rect rect(String s, double x, double top, double maxWidth, [double at = .5]) {
    final painter = _painter(s, AppColors.ink);
    final scale = math.min(1.0, maxWidth / painter.width);
    final rect = Rect.fromLTWH(
      x - painter.width * scale * at,
      top,
      painter.width * scale,
      painter.height * scale,
    );
    painter.dispose();
    return rect;
  }

  void text(Canvas canvas, String s, Rect into, Color color) {
    final painter = _painter(s, color);
    canvas
      ..save()
      ..translate(into.left, into.top)
      ..scale(into.width / painter.width);
    painter
      ..paint(canvas, Offset.zero)
      ..dispose();
    canvas.restore();
  }

  void centred(
    Canvas canvas,
    String s,
    double x,
    double top,
    double maxWidth,
    Color color,
  ) => text(canvas, s, rect(s, x, top, maxWidth), color);

  bool sameAs(_Ink other) => other.label == label && other.scaler == scaler;
}

void _dashed(Canvas canvas, Path path, Paint paint, [double dash = 4]) {
  for (final metric in path.computeMetrics()) {
    for (var d = 0.0; d < metric.length; d += dash * 2) {
      canvas.drawPath(metric.extractPath(d, d + dash), paint);
    }
  }
}

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = width;

void _baseline(Canvas canvas, Size size, double y) => canvas.drawRect(
  Rect.fromLTWH(0, y, size.width, 1),
  Paint()..color = NightColors.rule,
);

RRect _bar(Rect rect) => RRect.fromRectAndCorners(
  rect,
  topLeft: const Radius.circular(4),
  topRight: const Radius.circular(4),
);

/// Equal columns under one drawing, each a target the full height of the chart.
class _Columns extends StatelessWidget {
  const _Columns({
    required this.height,
    required this.labels,
    required this.taps,
    required this.painter,
  });

  final double height;

  /// What a screen reader says for each column.
  final List<String> labels;

  /// Null for a column that opens nothing.
  final List<VoidCallback?> taps;

  final CustomPainter painter;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: height,
      child: Stack(
        children: [
          // Under the drawing, so the pressed fill sits behind it.
          Positioned.fill(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, label) in labels.indexed)
                  Expanded(
                    child: Semantics(
                      container: true,
                      button: taps[i] != null,
                      label: label,
                      child: switch (taps[i]) {
                        final onTap? => Material(
                          type: MaterialType.transparency,
                          child: PressFill(
                            onTap: onTap,
                            radius: BorderRadius.circular(8),
                            child: const SizedBox.expand(),
                          ),
                        ),
                        null => const SizedBox.expand(),
                      },
                    ),
                  ),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(child: CustomPaint(painter: painter)),
            ),
          ),
        ],
      ),
    );
  }
}

/// One month's running spend over the dashed line of the month before.
class RunningChart extends StatelessWidget {
  const RunningChart({
    super.key,
    required this.month,
    required this.current,
    required this.previous,
    required this.soFar,
  });

  final DateTime month;

  /// [SpendingHistory.running] for [month] and for the month before it.
  final List<int> current, previous;

  final bool soFar;

  @override
  Widget build(BuildContext context) {
    final ink = _Ink(context);
    final before = DateTime(month.year, month.month - 1);
    final top = math.max(14.0, ink.line);
    final spent = current.isEmpty ? 0 : current.last;
    return Semantics(
      container: true,
      image: true,
      label: [
        'Running spend, ${monthLong(month)}${soFar ? ' so far' : ''} '
            '${formatDollars(spent)}',
        if (previous.isNotEmpty)
          '${monthLong(before)} ${formatDollars(previous.last)}',
      ].join(', '),
      child: SizedBox(
        width: double.infinity,
        height: top + 85 + ink.line,
        child: CustomPaint(
          painter: _RunningPainter(
            ink: ink,
            month: month,
            current: current,
            previous: previous,
            soFar: soFar,
            top: top,
          ),
        ),
      ),
    );
  }
}

class _RunningPainter extends CustomPainter {
  const _RunningPainter({
    required this.ink,
    required this.month,
    required this.current,
    required this.previous,
    required this.soFar,
    required this.top,
  });

  final _Ink ink;
  final DateTime month;
  final List<int> current, previous;
  final bool soFar;
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    final before = DateTime(month.year, month.month - 1);
    final last = math.max(
      Span.month(month).last.day,
      Span.month(before).last.day,
    );
    final base = top + 80;
    _baseline(canvas, size, base);
    final axis = base + 5;
    final third = size.width / 3;
    for (final (s, x, at) in [
      ('1', 0.0, 0.0),
      ('15', 4 + 14 * (size.width - 10) / (last - 1), .5),
      ('$last', size.width, 1.0),
    ]) {
      ink.text(canvas, s, ink.rect(s, x, axis, third, at), AppColors.inkSoft);
    }
    if (current.isEmpty) return;

    // The scale starts at the lower first day, not zero, so rent on the 1st
    // doesn't flatten the gap between the two lines.
    var low = current.first;
    var high = current.last;
    if (previous.isNotEmpty) {
      low = math.min(low, previous.first);
      high = math.max(high, previous.last);
    }
    if (high <= low) {
      low = 0;
      high = math.max(high, 1);
    }
    double x(int i) => 4 + i * (size.width - 10) / (last - 1);
    // A scale from zero puts nothing spent on the baseline itself.
    final floor = low == 0 ? base : top + 76;
    double y(int cents) => floor - (cents - low) * (floor - top) / (high - low);
    Path line(List<int> values) {
      final path = Path()..moveTo(x(0), y(values.first));
      for (var i = 1; i < values.length; i++) {
        path.lineTo(x(i), y(values[i]));
      }
      return path;
    }

    if (previous.isNotEmpty) {
      _dashed(canvas, line(previous), _stroke(AppColors.inkMuted, 1.5));
    }
    canvas.drawPath(line(current), _stroke(NightColors.line, 2));
    final end = Offset(x(current.length - 1), y(current.last));
    canvas
      ..drawCircle(end, 4.5, Paint()..color = NightColors.line)
      ..drawCircle(end, 4.5, _stroke(NightColors.ground, 2));

    final half = size.width / 2;
    final py = previous.isEmpty ? null : y(previous.last);
    final full = !soFar;
    Rect at(String s, double right, double bottom) {
      final height = ink.rect(s, 0, 0, half).height;
      return ink.rect(s, right, math.max(0, bottom - height), half, 1);
    }

    final name = _short(month);
    var mine = at(
      name,
      full ? size.width : math.max(end.dx - 4, size.width * .15),
      full && py != null && end.dy > py ? end.dy + 5 + ink.line : end.dy - 6,
    );
    if (py != null) {
      final other = at(
        _short(before),
        size.width,
        full && end.dy <= py ? py + 5 + ink.line : py - 4,
      );
      if (mine.overlaps(other)) {
        mine = mine.shift(Offset(0, end.dy + 6 - mine.top));
      }
      ink.text(canvas, _short(before), other, AppColors.inkSoft);
    }
    ink.text(canvas, name, mine, AppColors.ink);
  }

  @override
  bool shouldRepaint(_RunningPainter old) =>
      !old.ink.sameAs(ink) ||
      old.month != month ||
      old.current != current ||
      old.previous != previous;
}

/// "15–21", or "29" alone.
String dayRange(int from, int to) => from == to ? '$from' : '$from–$to';

/// A month's spend by week, the month before in grey beside each.
class WeekChart extends StatelessWidget {
  const WeekChart({
    super.key,
    required this.month,
    required this.current,
    required this.previous,
    required this.soFarDay,
    required this.onTap,
  });

  final DateTime month;

  /// [SpendingHistory.weekly] for [month] and for the month before it, which is
  /// null when nothing was logged then.
  final List<int> current;
  final List<int>? previous;

  /// Today's day in a month still running, so weeks ahead carry no amount.
  final int? soFarDay;

  /// Null for a week with nothing to list.
  final List<VoidCallback?> onTap;

  @override
  Widget build(BuildContext context) {
    final ink = _Ink(context);
    final text = Theme.of(context).textTheme;
    final before = DateTime(month.year, month.month - 1);
    final days = Span.month(month).last.day;
    // A shorter month still gets a column for days only the month before has.
    final longest = previous == null
        ? days
        : math.max(days, Span.month(before).last.day);
    final weeks = [
      for (final (from, to) in weekDays)
        if (from <= longest)
          dayRange(from, math.min(to, from <= days ? days : longest)),
    ];
    Widget key(Color color, String name) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(name, style: text.labelSmall?.copyWith(color: AppColors.inkSoft)),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 12,
            children: [
              key(NightColors.line, _short(month)),
              if (previous != null) key(_grey, _short(before)),
            ],
          ),
        ),
        _Columns(
          height: ink.line * 2 + 66,
          labels: [
            for (final (i, range) in weeks.indexed)
              [
                if (weekDays[i].$1 <= days) ...[
                  '$range ${monthLong(month)}',
                  formatDollars(current[i]),
                  if (previous case final previous?)
                    '${monthLong(before)} ${formatDollars(previous[i])}',
                ] else
                  '$range ${monthLong(before)}, '
                      '${formatDollars(previous![i])}',
              ].join(', '),
          ],
          taps: onTap.sublist(0, weeks.length),
          painter: _WeekPainter(
            ink: ink,
            weeks: weeks,
            current: current,
            previous: previous,
            lastDay: soFarDay ?? days,
          ),
        ),
      ],
    );
  }
}

class _WeekPainter extends CustomPainter {
  const _WeekPainter({
    required this.ink,
    required this.weeks,
    required this.current,
    required this.previous,
    required this.lastDay,
  });

  final _Ink ink;
  final List<String> weeks;
  final List<int> current;
  final List<int>? previous;

  /// Weeks starting after this day carry no amount.
  final int lastDay;

  @override
  void paint(Canvas canvas, Size size) {
    final base = ink.line + 61;
    _baseline(canvas, size, base);
    final most = [...current, ...?previous].fold(1, math.max);
    final slot = size.width / weeks.length;
    final width = math.min(24.0, slot * 0.4);
    double height(int cents) => cents > 0 ? math.max(2, 58 * cents / most) : 0;
    for (final (i, days) in weeks.indexed) {
      final x = slot * i + slot / 2;
      final mine = x - width / 2 - 2;
      if (previous case final previous?) {
        canvas.drawRRect(
          _bar(
            Rect.fromLTWH(
              x + 2,
              base - height(previous[i]),
              width,
              height(previous[i]),
            ),
          ),
          Paint()..color = _grey,
        );
      }
      final tall = height(current[i]);
      canvas.drawRRect(
        _bar(Rect.fromLTWH(mine - width / 2, base - tall, width, tall)),
        Paint()..color = NightColors.line,
      );
      if (weekDays[i].$1 <= lastDay) {
        ink.centred(
          canvas,
          formatDollars(current[i]),
          mine,
          base - tall - ink.line - 1,
          slot - 4,
          AppColors.ink,
        );
      }
      ink.centred(canvas, days, x, base + 5, slot - 4, AppColors.inkSoft);
    }
  }

  @override
  bool shouldRepaint(_WeekPainter old) =>
      !old.ink.sameAs(ink) ||
      old.current != current ||
      old.previous != previous ||
      old.lastDay != lastDay;
}

List<String> _monthLabels(List<MonthSpend> months) => [
  for (final m in months)
    '${monthLong(m.month)}${m.soFar ? ' so far' : ''}, '
        '${formatDollars(m.cents)}',
];

/// One point per month, each carrying its value: the scale starts at the lowest
/// month, so height alone would overstate the differences.
class TrendChart extends StatelessWidget {
  const TrendChart({super.key, required this.months, required this.onTap});

  /// Oldest first, ending with the current month.
  final List<MonthSpend> months;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final ink = _Ink(context);
    return _Columns(
      height: ink.line * 2 + 62 + math.max(22, ink.line + 10),
      labels: _monthLabels(months),
      taps: [for (final m in months) () => onTap(m.month)],
      painter: _TrendPainter(ink: ink, months: months),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter({required this.ink, required this.months});

  final _Ink ink;
  final List<MonthSpend> months;

  @override
  void paint(Canvas canvas, Size size) {
    final low = months.map((m) => m.cents).reduce(math.min);
    final high = months.map((m) => m.cents).reduce(math.max);
    final bottom = ink.line + 57;
    final base = bottom + math.max(22, ink.line + 10);
    _baseline(canvas, size, base);
    final slot = size.width / months.length;
    final points = [
      for (final (i, m) in months.indexed)
        Offset(
          slot * i + slot / 2,
          high == 0
              ? base
              : bottom -
                    (high == low ? 0 : (m.cents - low) * 44 / (high - low)),
        ),
    ];
    for (var i = 1; i < points.length; i++) {
      final segment = Path()
        ..moveTo(points[i - 1].dx, points[i - 1].dy)
        ..lineTo(points[i].dx, points[i].dy);
      final paint = _stroke(NightColors.line, 2);
      months[i].soFar
          ? _dashed(canvas, segment, paint)
          : canvas.drawPath(segment, paint);
    }
    for (final (i, m) in months.indexed) {
      final at = points[i];
      canvas
        ..drawCircle(
          at,
          4,
          Paint()..color = m.soFar ? NightColors.ground : NightColors.line,
        )
        ..drawCircle(at, 4, _stroke(NightColors.line, 2));
      // A dip takes its value underneath, clear of both lines into it.
      final dip =
          months.length > 1 &&
          at.dy < base &&
          (i == 0 || m.cents < months[i - 1].cents) &&
          (i == months.length - 1 || m.cents < months[i + 1].cents);
      ink
        ..centred(
          canvas,
          months.length > 3 ? compactDollars(m.cents) : formatDollars(m.cents),
          at.dx,
          dip ? at.dy + 8 : at.dy - ink.line - 7,
          slot - 4,
          AppColors.ink,
        )
        ..centred(
          canvas,
          _short(m.month),
          at.dx,
          base + 5,
          slot - 4,
          AppColors.inkSoft,
        );
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      !old.ink.sameAs(ink) || old.months != months;
}

/// One bar per month, with a dashed line at the average of the finished ones.
class MonthChart extends StatelessWidget {
  const MonthChart({
    super.key,
    required this.months,
    required this.averageCents,
    required this.onTap,
  });

  /// Oldest first, ending with the current month.
  final List<MonthSpend> months;
  final int? averageCents;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final ink = _Ink(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: switch (averageCents) {
        final cents? => 'Dashed line: average ${formatDollars(cents)}',
        null => null,
      },
      child: _Columns(
        height: ink.line * 2 + 84,
        labels: _monthLabels(months),
        taps: [for (final m in months) () => onTap(m.month)],
        painter: _MonthPainter(
          ink: ink,
          months: months,
          averageCents: averageCents,
        ),
      ),
    );
  }
}

class _MonthPainter extends CustomPainter {
  const _MonthPainter({
    required this.ink,
    required this.months,
    required this.averageCents,
  });

  final _Ink ink;
  final List<MonthSpend> months;
  final int? averageCents;

  @override
  void paint(Canvas canvas, Size size) {
    final base = ink.line + 79;
    _baseline(canvas, size, base);
    final most = months.map((m) => m.cents).fold(1, math.max);
    double y(int cents) => base - 76 * cents / most;
    final average = switch (averageCents) {
      final cents? => y(cents),
      null => null,
    };
    final slot = size.width / months.length;
    final width = math.min(months.length > 3 ? 34.0 : 56.0, slot * 0.7);
    for (final (i, m) in months.indexed) {
      final x = slot * i + slot / 2;
      // A month with a little spending still shows.
      final top = m.cents > 0 ? math.min(y(m.cents), base - 2) : base;
      final bar = _bar(Rect.fromLTRB(x - width / 2, top, x + width / 2, base));
      if (m.soFar) {
        canvas.drawRRect(
          bar,
          Paint()..color = NightColors.azure.withValues(alpha: 0.2),
        );
        _dashed(canvas, Path()..addRRect(bar), _stroke(NightColors.azure, 1.5));
      } else {
        canvas.drawRRect(bar, Paint()..color = NightColors.azure);
      }
      // The value moves above the average line when the line would cross it.
      final crossed =
          average != null && top - average > -2 && top - average < ink.line + 3;
      ink
        ..centred(
          canvas,
          months.length > 3 ? compactDollars(m.cents) : formatDollars(m.cents),
          x,
          (crossed ? average : top) - ink.line - 1,
          slot - 4,
          AppColors.ink,
        )
        ..centred(
          canvas,
          _short(m.month),
          x,
          base + 5,
          slot - 4,
          AppColors.inkSoft,
        );
    }
    if (average != null) {
      final path = Path()
        ..moveTo(0, average)
        ..lineTo(size.width, average);
      _dashed(canvas, path, _stroke(AppColors.ink.withValues(alpha: 0.7), 1));
    }
  }

  @override
  bool shouldRepaint(_MonthPainter old) =>
      !old.ink.sameAs(ink) ||
      old.months != months ||
      old.averageCents != averageCents;
}
