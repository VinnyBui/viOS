import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';

/// Cobalt behind the top of a night screen, with two lights drifting slowly
/// across it and a faint grain, fading into the ground before the content
/// starts. Decorative, so it's hidden from screen readers.
class CobaltField extends StatelessWidget {
  const CobaltField({
    super.key,
    this.height = 400,
    this.drift = true,
    this.fade = true,
  });

  /// Null fills the space it is given.
  final double? height;

  /// Melts the bottom edge into the ground. False for a screen that is
  /// cobalt all the way down.
  final bool fade;

  /// False for pictures drawn off screen, which only ever show one frame.
  final bool drift;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: _DriftingLight(
          drift: drift,
          fades: fade,
          painter: (t) => _FieldPainter(t, fade: fade),
        ),
      ),
    );
  }
}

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
  const _DriftingLight({
    required this.painter,
    this.drift = true,
    this.fades = false,
  });

  final CustomPainter Function(Animation<double> t) painter;
  final bool drift;

  /// Fades the grain out with the field, so none of it lands on the ground.
  final bool fades;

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
    if (widget.drift && Motion.ambient && !Motion.reduced(context)) {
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
        RepaintBoundary(
          child: widget.fades
              ? ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.55, 1],
                    colors: [Color(0xFF000000), Color(0x00000000)],
                  ).createShader(bounds),
                  child: const CustomPaint(painter: _GrainPainter()),
                )
              : const CustomPaint(painter: _GrainPainter()),
        ),
      ],
    );
  }
}

/// How far the lights travel at the end of a sweep, and how much they grow.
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

class _FieldPainter extends CustomPainter {
  _FieldPainter(this.t, {required this.fade}) : super(repaint: t);

  final Animation<double> t;
  final bool fade;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = AppColors.cobalt);
    final r = size.width * 0.62;
    _light(
      canvas,
      Offset(size.width * 0.2, size.height * 0.08) + _travel * v,
      r * (1 + _grow * v),
      NightColors.lightBright,
      0.5,
    );
    _light(
      canvas,
      Offset(size.width * 0.85, size.height * 0.45) - _travel * (1 - v),
      r * (1 + _grow * (1 - v)),
      NightColors.lightDeep,
      0.9,
    );
    if (!fade) return;
    // Melt the bottom edge into the ground so there's no visible box.
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.55, 1],
          colors: [NightColors.ground.withValues(alpha: 0), NightColors.ground],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_FieldPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.fade != fade;
}

/// A faint, fixed scatter of light and dark specks, so cobalt reads as a
/// material rather than a flat fill.
class _GrainPainter extends CustomPainter {
  const _GrainPainter();

  /// Specks per square pixel, and how strong each one is.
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
