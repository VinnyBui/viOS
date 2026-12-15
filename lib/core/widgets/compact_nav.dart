import 'package:flutter/material.dart';

/// Keeps a bottom [NavigationBar]'s items close together in the middle
/// instead of spread across the whole width.
class CompactNav extends StatelessWidget {
  const CompactNav({super.key, required this.child});

  final Widget child;

  static const double maxWidth = 336;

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
