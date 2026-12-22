import 'package:flutter/widgets.dart';

abstract final class Motion {
  static const easeOut = Cubic(0.23, 1, 0.32, 1);

  static const easeInOut = Cubic(0.77, 0, 0.175, 1);

  static const exit = Duration(milliseconds: 120);
  static const press = Duration(milliseconds: 140);
  static const fast = Duration(milliseconds: 180);
  static const open = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 250);
  static const shake = Duration(milliseconds: 280);

  /// How long a picked row stays on show before its sheet closes: long enough
  /// to see which one took.
  static const picked = Duration(milliseconds: 220);

  /// Slower than UI usually gets, by the owner's choice.
  static const monthTurn = Duration(milliseconds: 450);
  static const enter = Duration(milliseconds: 300);
  static const stagger = Duration(milliseconds: 50);

  /// How far a tab bar's back edge trails its front.
  static const stretchLag = Duration(milliseconds: 100);

  /// Slower than UI usually gets, by the owner's choice, and the same both ways.
  static const disclosure = Duration(milliseconds: 350);

  /// How far behind the row above each row of a disclosure starts.
  static const disclosureStagger = Duration(milliseconds: 100);

  static const shimmer = Duration(milliseconds: 1800);

  static const pulse = Duration(milliseconds: 1200);

  static const scanLine = Duration(milliseconds: 1600);

  /// One sweep of the lights drifting across cobalt, out and back. Slow
  /// enough to read as ambient, never as something to look at.
  static const drift = Duration(seconds: 16);

  /// One full turn of a Repeat card's body: front, to back, and round again.
  static const bodyTurn = Duration(seconds: 8);

  /// Home settling in once per app launch.
  static const settle = Duration(milliseconds: 1600);

  /// The timeline Home's settle is written on; [settle] stretches it.
  static const settleTimeline = Duration(milliseconds: 1150);

  static const countUp = Duration(milliseconds: 800);

  /// Budget's donut turning in as it draws, once per app launch.
  static const spinIn = Duration(milliseconds: 1100);

  /// About how long a receipt takes to read. The waiting bar fills toward
  /// nine tenths over this, so it never claims to be done before it is.
  static const scanEstimate = Duration(seconds: 10);

  /// How long a skeleton shows before it says it's still loading.
  static const stillLoading = Duration(seconds: 5);

  /// How long an Undo snackbar stays: long enough to notice a slip and reach
  /// Undo. Not an animation.
  static const undo = Duration(seconds: 5);

  /// How long a row stays highlighted after jumping to it: long enough to
  /// find it. Not an animation.
  static const flash = Duration(milliseconds: 1200);

  /// Whether ambient loops (the drifting light) run at all. They never
  /// finish, so tests turn this off to let screens settle.
  static bool ambient = true;

  /// True when the OS asks for reduced motion: keep fades, drop movement.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
