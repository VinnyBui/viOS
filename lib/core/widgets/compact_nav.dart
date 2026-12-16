import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Keeps a bottom [NavigationBar]'s items close together in the middle
/// instead of spread across the whole width.
class CompactNav extends StatelessWidget {
  const CompactNav({super.key, required this.child});

  final Widget child;

  static const double maxWidth = 240;

  /// The selected item's pill.
  static const Color indicatorColor = NightColors.rule;
  static const ShapeBorder indicatorShape = StadiumBorder();

  @override
  Widget build(BuildContext context) {
    return Align(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
