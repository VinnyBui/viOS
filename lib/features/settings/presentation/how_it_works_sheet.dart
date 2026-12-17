import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/settings_sheet.dart';

/// What wallet payments read and send. True when the person chose to go on to
/// Android's Notification access page ([openSettings]); null otherwise.
Future<bool?> showHowItWorksSheet(
  BuildContext context, {
  required bool openSettings,
}) => showSettingsSheet<bool>(
  context,
  title: 'How it works',
  builder: (context) => _HowItWorks(openSettings: openSettings),
);

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.openSettings});

  final bool openSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Row(
          icon: Icons.visibility_outlined,
          title: 'Reads',
          body: 'Only Google Wallet and Samsung Wallet payment notifications.',
          rule: true,
        ),
        const _Row(
          icon: Icons.notifications_off_outlined,
          title: 'Ignores',
          body:
              'Every other notification. viOS drops it without reading or '
              'keeping it.',
          rule: true,
        ),
        const _Row(
          icon: Icons.arrow_outward,
          title: 'Sends',
          body:
              'The amount, place and day become an entry in your Finance. '
              'Nothing else leaves the phone.',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Text(
            'Android will say viOS can read all notifications. viOS ignores '
            'everything but your wallet.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.inkSoft,
            ),
          ),
        ),
        SettingsSheetPrimary(
          label: openSettings ? 'Open Android settings' : 'Done',
          onPressed: () => Navigator.of(context).pop(openSettings),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.body,
    this.rule = false,
  });

  final IconData icon;
  final String title, body;
  final bool rule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: rule
            ? const Border(bottom: BorderSide(color: NightColors.rule))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.inkSoft),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.labelLarge),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
