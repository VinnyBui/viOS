import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../finance/domain/money.dart';
import '../domain/split_draft.dart';
import 'split_controller.dart';
import 'split_widgets.dart';

/// Everyone pays the same: the bill, the tip, and how many.
class SplitEvenScreen extends ConsumerStatefulWidget {
  const SplitEvenScreen({super.key});

  @override
  ConsumerState<SplitEvenScreen> createState() => _SplitEvenScreenState();
}

class _SplitEvenScreenState extends ConsumerState<SplitEvenScreen> {
  Future<void> _bill() async {
    final cents = await showAmountSheet(
      context,
      title: 'Bill, with tax',
      initialCents: ref.read(splitProvider).billCents,
      allowZero: false,
    );
    if (cents != null) ref.read(splitProvider.notifier).setBill(cents);
  }

  void _count(int delta) {
    final n = ref.read(splitProvider).people.length + delta;
    if (n < 2 || n > SplitDraft.maxPeople) return;
    HapticFeedback.selectionClick();
    ref.read(splitProvider.notifier).setPeopleCount(n);
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(splitProvider);
    final theme = Theme.of(context);
    final n = draft.people.length;
    final shares = draft.evenShares;
    final each = shares.last;
    final mine = shares.first;
    final owed = draft.totalCents - mine;
    final ready = draft.billCents > 0;
    // A group's bill already knows who's on it.
    final grouped = ref.watch(billTargetProvider) != null;
    final failed = switch (draft.scan) {
      ScanFailed(:final message) => message,
      _ => null,
    };

    final page = SplitPage(
      status: switch (draft.scan) {
        Reading() => 'Reading the receipt…',
        _ => null,
      },
      header: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Each person pays', style: theme.textTheme.bodyLarge),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatMoney(ready ? each : 0),
                style: theme.textTheme.displayLarge?.copyWith(
                  color: ready ? AppColors.ink : AppColors.inkMuted,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              !ready
                  ? 'Enter the bill to see it.'
                  : mine != each
                  ? 'You pay ${formatMoney(mine)} to cover the odd cent. '
                        '${formatMoney(owed)} is owed to you.'
                  : '${formatMoney(owed)} is owed to you.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: NightColors.note,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      content: [
        const SizedBox(height: 24),
        if (failed != null) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline, size: 20, color: AppColors.seal),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  failed.replaceFirst(
                    'Type the items in instead.',
                    'Type the bill in instead.',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.seal,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: NightColors.card,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TotalLine(
                label: 'Bill, with tax',
                value: ready ? formatMoney(draft.billCents) : 'Add it',
                onTap: _bill,
              ),
              const Divider(),
              TipPicker(
                tip: draft.tip,
                baseCents: draft.tipBaseCents,
                onChanged: ref.read(splitProvider.notifier).setTip,
              ),
              if (!grouped) const Divider(),
              if (!grouped)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 64),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'People, with you',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ),
                      IconButton.filledTonal(
                        tooltip: 'One fewer person',
                        onPressed: n > 2 ? () => _count(-1) : null,
                        icon: const Icon(Icons.remove),
                        style: _stepStyle,
                      ),
                      Semantics(
                        liveRegion: true,
                        label: '$n people',
                        excludeSemantics: true,
                        child: SizedBox(
                          width: 44,
                          child: Text(
                            '$n',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontFamily: AppFonts.sans,
                              fontFeatures: AppFonts.tabular,
                            ),
                          ),
                        ),
                      ),
                      IconButton.filledTonal(
                        tooltip: 'One more person',
                        onPressed: n < SplitDraft.maxPeople
                            ? () => _count(1)
                            : null,
                        icon: const Icon(Icons.add),
                        style: _stepStyle,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
      footer: SplitFooter(
        ruled: false,
        children: [
          FilledButton(
            onPressed: ready
                ? () => context.push(Routes.splitEvenResult)
                : null,
            child: const Text('Next: who owes what'),
          ),
        ],
      ),
    );
    // Back lands on the items, which read the draft as a by-item bill.
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) ref.read(splitProvider.notifier).useByItem();
      },
      child: page,
    );
  }
}

final _stepStyle = IconButton.styleFrom(
  backgroundColor: NightColors.rule,
  foregroundColor: AppColors.ink,
  disabledBackgroundColor: NightColors.rule,
  disabledForegroundColor: AppColors.inkMuted,
  minimumSize: const Size(48, 48),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
);
