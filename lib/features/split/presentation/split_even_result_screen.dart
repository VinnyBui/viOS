import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../finance/data/finance_providers.dart';
import '../../finance/domain/money.dart';
import '../../finance/presentation/add_transaction_screen.dart';
import '../domain/split_draft.dart';
import 'group_bill.dart';
import 'split_controller.dart';
import 'split_share.dart';
import 'split_widgets.dart';

/// Who owes what, split evenly: the total owed to the owner and each
/// person's part. Names are optional and go in here, by tapping someone.
class SplitEvenResultScreen extends ConsumerStatefulWidget {
  const SplitEvenResultScreen({super.key});

  @override
  ConsumerState<SplitEvenResultScreen> createState() =>
      _SplitEvenResultScreenState();
}

class _SplitEvenResultScreenState extends ConsumerState<SplitEvenResultScreen> {
  final _card = GlobalKey();
  var _sharing = false;

  /// Whose name sheet is open, so their pencil hides meanwhile.
  int? _naming;

  Future<void> _name(int person) async {
    setState(() => _naming = person);
    final name = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _NameSheet(
        name: ref.read(splitProvider).people[person],
        hint: 'Person ${person + 1}',
      ),
    );
    if (!mounted) return;
    setState(() => _naming = null);
    if (name != null) ref.read(splitProvider.notifier).setName(person, name);
  }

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
    final shares = draft.evenShares;
    final names = draft.names;
    final initials = draft.initials;
    final mine = shares.first;
    final owed = draft.totalCents - mine;
    final n = shares.length;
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
          status: 'Split $n ways',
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
                  '${payer == null ? 'Owed to you by ${n - 1} '
                            '${n == 2 ? 'person' : 'people'}' : 'You owe $payer'}. '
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
                  for (var p = 1; p < n; p++)
                    _PersonRow(
                      person: p,
                      name: names[p],
                      initials: initials[p],
                      named: draft.people[p].trim().isNotEmpty,
                      cents: shares[p],
                      editing: _naming == p,
                      onTap: _naming == null && target == null
                          ? () => _name(p)
                          : null,
                    ),
                  _PersonRow(
                    person: 0,
                    name: 'Your share',
                    initials: initials[0],
                    named: true,
                    cents: mine,
                    last: true,
                  ),
                ],
              ),
            ),
            if (target == null) ...[
              const SizedBox(height: 10),
              Text(
                'Tap anyone to name them.',
                style: theme.textTheme.bodySmall,
              ),
            ],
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
                      onPressed: () => context.push(
                        Routes.addTransaction,
                        extra: EntryPrefill(
                          amountCents: mine,
                          location: place,
                          items: draft.receiptLines,
                          note:
                              'My share of ${formatMoney(draft.totalCents)}, '
                              'split $n ways',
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

/// One person and what they pay. Someone not named yet says so.
class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.person,
    required this.name,
    required this.initials,
    required this.named,
    required this.cents,
    this.onTap,
    this.last = false,
    this.editing = false,
  });

  final int person;
  final String name, initials;
  final bool named, last, editing;
  final int cents;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final row = Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: Row(
        children: [
          Face(person: person, initials: initials),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: name,
                    children: [
                      if (!named)
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Pencil(
                            hidden: editing,
                            padding: const EdgeInsets.only(left: 6),
                          ),
                        ),
                    ],
                  ),
                  style: text.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: named ? null : AppColors.inkMuted,
                  ),
                ),
                if (!named) ...[
                  const SizedBox(height: 2),
                  Text('Tap to add a name', style: text.bodySmall),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(formatMoney(cents), style: text.titleMedium),
        ],
      ),
    );
    final tap = onTap;
    if (tap == null) {
      return MergeSemantics(child: row);
    }
    return Semantics(
      button: true,
      label: '$name, ${formatMoney(cents)}',
      onTapHint: named ? 'Change name' : 'Add a name',
      excludeSemantics: true,
      child: InkWell(onTap: tap, child: row),
    );
  }
}

class _NameSheet extends StatefulWidget {
  const _NameSheet({required this.name, required this.hint});

  final String name, hint;

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_name.text.trim());

  @override
  Widget build(BuildContext context) {
    return SheetFields(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Name', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                maxLength: 40,
                decoration: InputDecoration(
                  labelText: 'Name',
                  hintText: widget.hint,
                  counterText: '',
                ),
                onSubmitted: (_) => _done(),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _done, child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
  }
}
