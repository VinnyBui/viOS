import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The ledger's red seal, stamped on a row that is past its limit.
///
/// A slightly rotated ring with a short label, like a hanko pressed by hand.
class LedgerSeal extends StatelessWidget {
  const LedgerSeal({
    super.key,
    this.label = 'over',
    this.semanticLabel = 'Over limit',
    this.size = 36,
  });

  /// The stamped word; kept short so it fits the ring.
  final String label;

  /// What screen readers say for the seal.
  final String semanticLabel;
  final double size;

  @override
  Widget build(BuildContext context) {
    // The theme's seal red: lighter on indigo, darker on paper.
    final seal = Theme.of(context).colorScheme.error;
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Transform.rotate(
        angle: -8 * math.pi / 180,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: seal, width: 2),
          ),
          child: Text(
            label,
            maxLines: 1,
            textScaler: TextScaler.noScaling,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: seal,
              fontWeight: FontWeight.w700,
              fontSize: size * 0.3,
            ),
          ),
        ),
      ),
    );
  }
}
