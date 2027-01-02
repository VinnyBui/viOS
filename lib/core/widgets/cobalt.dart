import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';

/// A cobalt card with the same drifting light and grain, and a hairline of
/// light along its top edge. The one colourful surface on its screen.
class CobaltCard extends StatelessWidget {
  const CobaltCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 14,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: shape,
      child: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: _DriftingLight(painter: (t) => _CardPainter(t)),
            ),
          ),
          Padding(padding: padding, child: child),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: shape,
                  border: Border(
                    top: BorderSide(
                      color: AppColors.ink.withValues(alpha: 0.2),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Runs the drift out and back for as long as it's on screen, and holds
/// still under reduced motion. The grain sits on its own layer so it's
/// painted once, not every frame.
class _DriftingLight extends StatefulWidget {
  const _DriftingLight({required this.painter});

  final CustomPainter Function(Animation<double> t) painter;

  @override
  State<_DriftingLight> createState() => _DriftingLightState();
}

class _DriftingLightState extends State<_DriftingLight>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.drift,
  );
  late final _t = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.ambient && !Motion.reduced(context)) {
      if (!_controller.isAnimating) _controller.repeat(reverse: true);
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: CustomPaint(painter: widget.painter(_t))),
        const RepaintBoundary(child: CustomPaint(painter: _GrainPainter())),
      ],
    );
  }
}

const _travel = Offset(46, 18);
const _grow = 0.18;

void _light(
  Canvas canvas,
  Offset center,
  double radius,
  Color color,
  double strength,
) {
  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: strength),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius)),
  );
}

class _CardPainter extends CustomPainter {
  _CardPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.cobalt);
    final r = size.width * 0.55;
    _light(
      canvas,
      Offset(size.width * 0.12, size.height * 0.05) + _travel * v,
      r * (1 + _grow * v),
      NightColors.lightBright,
      0.55,
    );
    _light(
      canvas,
      Offset(size.width * 0.9, size.height * 0.95) - _travel * (1 - v),
      r * (1 + _grow * (1 - v)),
      NightColors.lightDeep,
      0.9,
    );
  }

  @override
  bool shouldRepaint(_CardPainter oldDelegate) => oldDelegate.t != t;
}

/// A faint, fixed scatter of light and dark specks, so cobalt reads as a
/// material rather than a flat fill.
class _GrainPainter extends CustomPainter {
  const _GrainPainter();

  static const _density = 0.06;
  static const _strength = 0.07;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7);
    final count = (size.width * size.height * _density).round();
    final light = <Offset>[], dark = <Offset>[];
    for (var i = 0; i < count; i++) {
      final p = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      );
      (i.isEven ? light : dark).add(p);
    }
    final paint = Paint()..strokeWidth = 1;
    canvas
      ..drawPoints(
        ui.PointMode.points,
        light,
        paint..color = AppColors.ink.withValues(alpha: _strength),
      )
      ..drawPoints(
        ui.PointMode.points,
        dark,
        paint..color = NightColors.ground.withValues(alpha: _strength),
      );
  }

  @override
  bool shouldRepaint(_GrainPainter oldDelegate) => false;
}
