import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';

/// Two tabs over a hairline, the lit cobalt bar under the picked one.
class LitTabs extends StatefulWidget {
  const LitTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    required this.style,
    this.ruled = true,
  }) : assert(labels.length == 2);

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;
  final TextStyle style;

  /// False where the caller draws the hairline across more than the tabs.
  final bool ruled;

  @override
  State<LitTabs> createState() => _LitTabsState();
}

class _LitTabsState extends State<LitTabs> with SingleTickerProviderStateMixin {
  static const _gap = 24.0;

  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.medium + Motion.stretchLag,
    value: widget.selected.toDouble(),
  );

  // Flipped in reverse so the leading edge eases out both ways.
  late final _left = _edge(_lag, 1);
  late final _right = _edge(0, 1 - _lag);

  static double get _lag =>
      Motion.stretchLag.inMicroseconds /
      (Motion.medium + Motion.stretchLag).inMicroseconds;

  CurvedAnimation _edge(double begin, double end) => CurvedAnimation(
    parent: _controller,
    curve: Interval(begin, end, curve: Motion.easeOut),
    reverseCurve: Interval(begin, end, curve: Motion.easeOut.flipped),
  );

  @override
  void didUpdateWidget(LitTabs old) {
    super.didUpdateWidget(old);
    if (widget.selected == old.selected) return;
    if (Motion.reduced(context)) {
      _controller.value = widget.selected.toDouble();
    } else if (widget.selected == 1) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _left.dispose();
    _right.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final scaler = MediaQuery.textScalerOf(context);
    final widths = [
      for (final label in widget.labels)
        math.max(
          48.0,
          (TextPainter(
            text: TextSpan(text: label, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
          )..layout()).width,
        ),
    ];
    final starts = [0.0, widths[0] + _gap];
    final ends = [widths[0], widths[0] + _gap + widths[1]];

    Widget tab(int i) {
      final on = widget.selected == i;
      return Semantics(
        button: true,
        selected: on,
        inMutuallyExclusiveGroup: true,
        excludeSemantics: true,
        label: widget.labels[i],
        onTap: () {
          if (!on) widget.onChanged(i);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (on) return;
            HapticFeedback.selectionClick();
            widget.onChanged(i);
          },
          child: Container(
            width: widths[i],
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: AnimatedDefaultTextStyle(
              duration: Motion.fast,
              curve: Motion.easeOut,
              style: style.copyWith(
                color: on ? AppColors.ink : AppColors.inkSoft,
              ),
              child: Text(widget.labels[i], maxLines: 1, softWrap: false),
            ),
          ),
        ),
      );
    }

    final tabs = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Stack(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              tab(0),
              const SizedBox(width: _gap),
              tab(1),
            ],
          ),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final left = lerpDouble(starts[0], starts[1], _left.value)!;
              final right = lerpDouble(ends[0], ends[1], _right.value)!;
              return Positioned(
                left: left,
                width: right - left,
                bottom: 0,
                height: 4,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(Radius.circular(2)),
                      gradient: LinearGradient(
                        colors: [
                          NightColors.lightBright,
                          NightColors.lightDeep,
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
    if (!widget.ruled) return tabs;
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: tabs,
    );
  }
}
