import 'package:flutter/widgets.dart';

/// Shared curves and durations. Use these instead of ad-hoc values.
abstract final class Motion {
  /// Strong ease-out for things entering or responding to a press.
  static const easeOut = Cubic(0.23, 1, 0.32, 1);

  /// Strong ease-in-out for things moving while already on screen.
  static const easeInOut = Cubic(0.77, 0, 0.175, 1);

  static const exit = Duration(milliseconds: 120);
  static const press = Duration(milliseconds: 140);
  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 250);
  static const shake = Duration(milliseconds: 280);
  static const enter = Duration(milliseconds: 300);
  static const stagger = Duration(milliseconds: 50);

  /// True when the OS asks for reduced motion: keep fades, drop movement.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
