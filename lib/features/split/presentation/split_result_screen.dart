import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../finance/data/finance_providers.dart';
import '../../finance/domain/money.dart';
import '../../finance/presentation/add_transaction_screen.dart';
import '../domain/split_draft.dart';
import 'group_bill.dart';
import 'split_controller.dart';
import 'split_share.dart';
import 'split_widgets.dart';

/// Who owes what: the total owed to the owner, each person's part, then
/// share it or log the owner's own.
class SplitResultScreen extends ConsumerStatefulWidget {
  const SplitResultScreen({super.key});

  @override
  ConsumerState<SplitResultScreen> createState() => _SplitResultScreenState();
}

class _SplitResultScreenState extends ConsumerState<SplitResultScreen> {
  final _card = GlobalKey();
  int? _open;
  var _sharing = false;

  Future<void> _share(SplitDraft draft) async {
    setState(() => _sharing = true);
    final ok = await shareCard(_card, shareText(draft));
    if (!mounted) return;
    setState(() => _sharing = false);
    if (!ok) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text("Couldn't make the picture. Try again."),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(splitProvider);
    final today = ref.watch(todayProvider);
    final theme = Theme.of(context);
    final shares = draft.shares;
    final names = draft.names;
    final initials = draft.initials;
    final mine = shares.first.totalCents;
    final owed = draft.totalCents - mine;
    final others = shares.length - 1;
    final place = draft.place.trim();
    final target = ref.watch(billTargetProvider);
    final payer = target == null ? null : payerName(draft, target);

    return Stack(
      children: [
        HiddenShareCard(
          boundary: _card,
          card: SplitShareCard(draft: draft, date: shareDate(today)),
        ),
        SplitPage(
          header: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.isEmpty ? 'Today' : '$place · Today',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 4),
                // Never truncate an amount: shrink it to fit instead.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatMoney(payer == null ? owed : mine),
                    style: theme.textTheme.displayLarge?.copyWith(
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${payer == null ? 'Owed to you by $others '
                            '${others == 1 ? 'person' : 'people'}' : 'You owe $payer'}. '
                  'The bill was ${formatMoney(draft.totalCents)}.',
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
            // A Material, so tapping a person shows on the card, not under it.
            Material(
              color: NightColors.card,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  // Everyone else first; the owner's own share last.
                  for (final p in [
                    for (var i = 1; i < shares.length; i++) i,
                    0,
                  ])
                    _PersonRow(
                      person: p,
                      name: p == 0 ? 'Your share' : names[p],
                      initials: initials[p],
                      items: [
                        for (final item in draft.items)
                          if (item.owners.contains(p))
                            (
                              name: item.name,
                              cents: (item.cents / item.owners.length).round(),
                              shared: item.owners.length,
                            ),
                      ],
                      discountCents: shares[p].discountCents,
                      taxCents: shares[p].taxCents,
                      tipCents: shares[p].tipCents,
                      totalCents: shares[p].totalCents,
                      open: _open == p,
                      last: p == 0,
                      onTap: () =>
                          setState(() => _open = _open == p ? null : p),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Tap anyone to see their items.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          footer: target != null
              ? GroupBillFooter(
                  target: target,
                  draft: draft,
                  onShare: _sharing ? null : () => _share(draft),
                )
              : SplitFooter(
                  ruled: false,
                  children: [
                    FilledButton.icon(
                      onPressed: _sharing ? null : () => _share(draft),
                      icon: const Icon(Icons.ios_share),
                      label: const Text('Share totals'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: mine == 0
                          ? null
                          : () => context.push(
                              Routes.addTransaction,
                              extra: EntryPrefill(
                                amountCents: mine,
                                location: place,
                                items: draft.receiptLines,
                                note:
                                    'My share of '
                                    '${formatMoney(draft.totalCents)}, '
                                    'split ${shares.length} ways',
                              ),
                            ),
                      child: Text('Add my ${formatMoney(mine)} to expenses'),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

typedef _ItemPart = ({String name, int cents, int shared});

/// One person: their total, what makes it up, and their items when open.
class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.person,
    required this.name,
    required this.initials,
    required this.items,
    required this.discountCents,
    required this.taxCents,
    required this.tipCents,
    required this.totalCents,
    required this.open,
    required this.last,
    required this.onTap,
  });

  final int person;
  final String name, initials;
  final List<_ItemPart> items;
  final int discountCents, taxCents, tipCents, totalCents;
  final bool open, last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final count = items.length;
    final summary = [
      '$count item${count == 1 ? '' : 's'}',
      if (discountCents > 0) 'discount −${formatMoney(discountCents)}',
      'tax ${formatMoney(taxCents)}',
      'tip ${formatMoney(tipCents)}',
    ].join(' · ');
    return Semantics(
      button: true,
      expanded: open,
      label: '$name, ${formatMoney(totalCents)}. $summary',
      excludeSemantics: !open,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            border: last
                ? null
                : const Border(bottom: BorderSide(color: NightColors.rule)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Face(person: person, initials: initials),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(summary, style: text.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(formatMoney(totalCents), style: text.titleMedium),
                ],
              ),
              AnimatedSize(
                duration: Motion.medium,
                curve: Motion.easeOut,
                alignment: Alignment.topCenter,
                child: !open
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(left: 52, top: 8),
                        child: Column(
                          children: [
                            for (final item in items)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.shared > 1
                                            ? '${item.name} · shared ${item.shared} ways'
                                            : item.name,
                                        style: text.bodyMedium?.copyWith(
                                          color: AppColors.inkSoft,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      formatMoney(item.cents),
                                      style: text.bodyMedium?.copyWith(
                                        color: AppColors.inkSoft,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
