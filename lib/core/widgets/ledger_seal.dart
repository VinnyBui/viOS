import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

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
            border: Border.all(color: AppColors.seal, width: 2),
          ),
          child: Text(
            label,
            maxLines: 1,
            textScaler: TextScaler.noScaling,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.seal,
              fontWeight: FontWeight.w700,
              fontSize: size * 0.3,
            ),
          ),
        ),
      ),
    );
  }
}
