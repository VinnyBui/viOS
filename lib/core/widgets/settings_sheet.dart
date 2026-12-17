import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';

const _corners = BorderRadius.vertical(top: Radius.circular(24));
const _innerCorners = BorderRadius.vertical(top: Radius.circular(23));

/// A bottom sheet with the module sidebar's edge: `night-card`, 24px top
/// corners and a 1px rim of ink over card. [builder] makes everything under
/// the title; it is padded 24px at the sides and lifts above the keyboard.
Future<T?> showSettingsSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  final reduced = Motion.reduced(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: NightColors.ground.withValues(alpha: 0.6),
    sheetAnimationStyle: reduced
        ? AnimationStyle.noAnimation
        : AnimationStyle(
            duration: Motion.medium,
            reverseDuration: Motion.fast,
            curve: Motion.easeOut,
            reverseCurve: Motion.easeOut.flipped,
          ),
    builder: (context) => _SettingsSheet(title: title, builder: builder),
  );
}

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({required this.title, required this.builder});

  final String title;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        // The outer fill shows as a 1px rim on the left, top and right.
        padding: const EdgeInsets.fromLTRB(1, 1, 1, 0),
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            AppColors.ink.withValues(alpha: 0.16),
            NightColors.card,
          ),
          borderRadius: _corners,
        ),
        child: Material(
          color: NightColors.card,
          borderRadius: _innerCorners,
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    width: 32,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.inkMuted,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                ),
                builder(context),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The sheet's one primary action: full width, 56px, paper white. While
/// [saving] the label gives way to a spinner and taps do nothing.
class SettingsSheetPrimary extends StatelessWidget {
  const SettingsSheetPrimary({
    super.key,
    required this.label,
    required this.onPressed,
    this.saving = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final duration = Motion.reduced(context) ? Duration.zero : Motion.fast;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: FilledButton(
        onPressed: saving ? () {} : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.ink,
          foregroundColor: NightColors.ground,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: Theme.of(context).textTheme.titleMedium,
        ),
        child: AnimatedSwitcher(
          duration: duration,
          child: saving
              ? Semantics(
                  label: 'Saving',
                  child: const SizedBox(
                    key: ValueKey('saving'),
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: NightColors.ground,
                    ),
                  ),
                )
              : Text(label, key: const ValueKey('label')),
        ),
      ),
    );
  }
}

/// The soft text button under the primary action.
class SettingsSheetSecondary extends StatelessWidget {
  const SettingsSheetSecondary({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.inkSoft,
          minimumSize: const Size.fromHeight(48),
          textStyle: Theme.of(context).textTheme.labelLarge,
        ),
        child: Text(label),
      ),
    );
  }
}
