import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The coloured glow across the top of a night screen: soft violet, blue and
/// pink light that fades into the ground before the content starts.
///
/// Radial gradients rather than blurred shapes, so it costs one paint and
/// no offscreen layers. Decorative, so it's hidden from screen readers.
class GlowBackdrop extends StatelessWidget {
  const GlowBackdrop({super.key, this.height = 300});

  final double height;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: const CustomPaint(painter: _GlowPainter()),
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter();

  // (x, y) as fractions of the width, radius in px, colour, strength.
  static const _blobs = [
    (0.10, -0.10, 230.0, NightColors.violet, 0.95),
    (0.55, -0.16, 210.0, NightColors.blue, 0.85),
    (0.95, -0.08, 220.0, NightColors.pink, 0.80),
    (0.40, 0.05, 160.0, NightColors.deep, 0.70),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = NightColors.ground);
    for (final (x, y, r, color, strength) in _blobs) {
      final center = Offset(size.width * x, size.height * y);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: strength),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: r)),
      );
    }
    // Melt the bottom edge into the ground so there's no visible box.
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.3, 0.85],
          colors: [NightColors.ground.withValues(alpha: 0), NightColors.ground],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter oldDelegate) => false;
}
