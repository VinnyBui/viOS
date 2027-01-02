import 'package:flutter/material.dart';

import 'app_theme.dart';

/// The module sidebar's edge on a bottom sheet: 24px top corners and a 1px
/// rim of ink over card on the left, top and right.
class SheetEdge extends ShapeBorder {
  const SheetEdge();

  static const _radius = 24.0;

  RRect _outline(Rect rect) => RRect.fromRectAndCorners(
    rect,
    topLeft: const Radius.circular(_radius),
    topRight: const Radius.circular(_radius),
  );

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_outline(rect));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    // The inner shape runs to the bottom edge, so no rim is left there.
    final inner = RRect.fromRectAndCorners(
      Rect.fromLTRB(rect.left + 1, rect.top + 1, rect.right - 1, rect.bottom),
      topLeft: const Radius.circular(_radius - 1),
      topRight: const Radius.circular(_radius - 1),
    );
    canvas.drawDRRect(
      _outline(rect),
      inner,
      Paint()
        ..color = Color.alphaBlend(
          AppColors.ink.withValues(alpha: 0.16),
          NightColors.card,
        ),
    );
  }

  @override
  ShapeBorder scale(double t) => this;
}
