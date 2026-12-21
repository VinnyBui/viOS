import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';

/// "Every month" with its switch. The whole row toggles, and screen readers
/// hear it as one switch.
class EveryMonthRow extends StatelessWidget {
  /// A row of the entry's details card.
  const EveryMonthRow({
    super.key,
    required this.on,
    required this.onChanged,
    this.detail,
  }) : inSheet = false;

  /// Under the fields of New entry's Details sheet.
  const EveryMonthRow.sheet({
    super.key,
    required this.on,
    required this.onChanged,
  }) : inSheet = true,
       detail = null;

  final bool on, inSheet;

  /// Null while it can't be changed yet.
  final ValueChanged<bool>? onChanged;

  /// When it falls due, shown while on.
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = inSheet
        ? theme.textTheme.bodyLarge
        : theme.textTheme.bodyMedium?.copyWith(
            color: on ? AppColors.ink : AppColors.inkSoft,
          );
    final shown = on ? detail : null;
    final toggle = onChanged == null ? null : () => onChanged!(!on);

    return Semantics(
      container: true,
      toggled: on,
      enabled: toggle != null,
      label: shown == null ? 'Every month' : 'Every month, $shown',
      onTap: toggle,
      excludeSemantics: true,
      child: InkWell(
        onTap: toggle,
        borderRadius: inSheet ? BorderRadius.circular(14) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: inSheet
                ? const EdgeInsets.fromLTRB(12, 8, 12, 0)
                : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Icon(
                  Icons.repeat,
                  size: inSheet ? 24 : 20,
                  color: AppColors.inkSoft,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Every month', style: label),
                      if (shown != null)
                        Text(
                          shown,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.inkSoft,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ToggleSwitch(on: on),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The app's switch, teal when on. It only draws: the row around it takes
/// the taps.
class ToggleSwitch extends StatelessWidget {
  const ToggleSwitch({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final duration = Motion.reduced(context) ? Duration.zero : Motion.fast;
    final thumb = on ? 24.0 : 16.0;
    return AnimatedContainer(
      duration: duration,
      curve: Motion.easeOut,
      width: 52,
      height: 32,
      decoration: BoxDecoration(
        color: on ? AppColors.teal : NightColors.rule,
        borderRadius: BorderRadius.circular(16),
      ),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      padding: EdgeInsets.symmetric(horizontal: on ? 4 : 8),
      child: AnimatedContainer(
        duration: duration,
        curve: Motion.easeOut,
        width: thumb,
        height: thumb,
        decoration: BoxDecoration(
          color: on ? NightColors.ground : AppColors.inkMuted,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
