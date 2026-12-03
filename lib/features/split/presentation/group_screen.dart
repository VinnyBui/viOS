import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/cobalt.dart';
import '../../finance/data/finance_providers.dart';
import '../../finance/domain/money.dart';
import '../data/split_group_providers.dart';
import '../domain/group_math.dart';
import '../domain/split_group.dart';
import '../domain/split_group_repository.dart';
import 'group_add_sheet.dart';
import 'group_bill.dart';
import 'split_share.dart';
import 'split_widgets.dart';

/// A group: where the owner stands, who pays whom, the bills behind it.
class GroupScreen extends StatelessWidget {
  const GroupScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context) => GroupLoader(
    groupId: groupId,
    builder: (group) => _Group(group: group),
  );
}

enum _GroupAction { share, edit, delete }

class _Group extends ConsumerStatefulWidget {
  const _Group({required this.group});

  final SplitGroup group;

  @override
  ConsumerState<_Group> createState() => _GroupState();
}

class _GroupState extends ConsumerState<_Group> {
  final _card = GlobalKey();
  var _busy = false;

  SplitGroup get group => widget.group;

  void _say(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: action,
          duration: action == null ? const Duration(seconds: 4) : Motion.undo,
        ),
      );
  }

  Future<void> _setSettled(bool settled) async {
    // Undo can land after this screen has gone, so nothing past here leans
    // on it.
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final repository = ref.read(splitGroupRepositoryProvider);
    final id = group.id, name = group.name;

    Future<bool> save(bool value) async {
      try {
        await repository.setSettled(id, settled: value);
      } on SplitGroupFailure catch (e) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(e.message)));
        return false;
      }
      container.invalidate(splitGroupsProvider);
      return true;
    }

    setState(() => _busy = true);
    final saved = await save(settled);
    if (mounted) setState(() => _busy = false);
    if (!saved || !settled) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$name settled'),
          duration: Motion.undo,
          // Screen reader users get as long as they need to reach Undo.
          persist: false,
          action: SnackBarAction(label: 'Undo', onPressed: () => save(false)),
        ),
      );
  }

  Future<void> _delete() async {
    if (!await confirmDeleteGroup(context, group) || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(splitGroupRepositoryProvider).deleteGroup(group.id);
    } on SplitGroupFailure catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _say(e.message);
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    // Leave first, so this screen doesn't show "This group is gone".
    context.go(Routes.split);
    ref.invalidate(splitGroupsProvider);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${group.name} deleted')));
  }

  Future<void> _share() async {
    setState(() => _busy = true);
    final ok = await shareCard(_card, groupShareText(group));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) _say("Couldn't make the picture. Try again.");
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = ref.watch(todayProvider);
    final transfers = group.transfers;
    final me = group.me.id;
    final balance = group.myBalanceCents;
    final initials = groupInitials(group);
    final toMe = transfers.where((t) => t.to == me).length;
    final fromMe = transfers.where((t) => t.from == me).length;
    final line = group.bills.isEmpty
        ? 'No bills yet.'
        : balance > 0
        ? 'Owed to you by $toMe ${toMe == 1 ? 'person' : 'people'}.'
        : balance < 0
        ? 'You owe $fromMe ${fromMe == 1 ? 'person' : 'people'}.'
        : "You're even.";

    return Stack(
      children: [
        HiddenShareCard(
          boundary: _card,
          card: _GroupShareCard(group: group, date: shareDate(today)),
        ),
        SplitPage(
          action: group.settled
              ? null
              : PopupMenuButton<_GroupAction>(
                  tooltip: 'Group options',
                  enabled: !_busy,
                  iconColor: AppColors.ink,
                  color: NightColors.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  onSelected: (action) => switch (action) {
                    _GroupAction.share => _share(),
                    _GroupAction.edit => context.push(
                      Routes.splitGroupEdit(group.id),
                    ),
                    _GroupAction.delete => _delete(),
                  },
                  itemBuilder: (_) => [
                    if (group.bills.isNotEmpty)
                      const PopupMenuItem(
                        value: _GroupAction.share,
                        child: Row(
                          children: [
                            Icon(Icons.ios_share, color: AppColors.ink),
                            SizedBox(width: 12),
                            Text('Share totals'),
                          ],
                        ),
                      ),
                    const PopupMenuItem(
                      value: _GroupAction.edit,
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, color: AppColors.ink),
                          SizedBox(width: 12),
                          Text('Edit'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: _GroupAction.delete,
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, color: AppColors.seal),
                          SizedBox(width: 12),
                          Text(
                            'Delete',
                            style: TextStyle(color: AppColors.seal),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
          header: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    group.name,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 4),
                if (group.bills.isNotEmpty) ...[
                  // Never truncate an amount: shrink it to fit instead.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatMoney(balance.abs()),
                      style: theme.textTheme.displayLarge?.copyWith(
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  group.settled ? 'Settled. $line' : line,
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
            if (group.bills.isNotEmpty) ...[
              const SizedBox(height: 24),
              // A Material, so tapping a row shows on the card, not under it.
              Material(
                color: NightColors.card,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final t in transfers)
                      _TransferRow(
                        group: group,
                        transfer: t,
                        initials: initials,
                        onTap: () => _showPerson(context, group, t.from),
                      ),
                    _ActionRow(
                      icon: Icons.receipt_long_outlined,
                      label: group.bills.length == 1
                          ? '1 bill'
                          : '${group.bills.length} bills',
                      amount: formatMoney(group.billsCents),
                      onTap: () =>
                          context.push(Routes.splitGroupBills(group.id)),
                      last: true,
                    ),
                  ],
                ),
              ),
            ],
          ],
          // Adding bills is the job while a group is open; once it's settled,
          // all that's left is sharing the totals.
          footer: SplitFooter(
            ruled: false,
            children: [
              if (group.settled)
                FilledButton.icon(
                  onPressed: _busy || group.bills.isEmpty ? null : _share,
                  icon: const Icon(Icons.ios_share),
                  label: const Text('Share totals'),
                )
              else
                FilledButton.icon(
                  onPressed: _busy ? null : () => addBill(context, ref, group),
                  icon: const Icon(Icons.add),
                  label: const Text('Add a bill'),
                ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: _busy ? null : () => _setSettled(!group.settled),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.inkSoft,
                  minimumSize: const Size(48, 48),
                ),
                child: Text(group.settled ? 'Reopen group' : 'Mark settled'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "Ben pays you" with the amount, teal when it's coming to the owner.
class _TransferRow extends StatelessWidget {
  const _TransferRow({
    required this.group,
    required this.transfer,
    required this.initials,
    required this.onTap,
  });

  final SplitGroup group;
  final Transfer transfer;
  final List<String> initials;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final from = group.person(transfer.from), to = group.person(transfer.to);
    final index = group.people.indexOf(from);
    final label = from.isMe
        ? 'You pay ${to.name}'
        : '${from.name} pays ${to.isMe ? 'you' : to.name}';
    return Semantics(
      button: true,
      label: '$label, ${formatMoney(transfer.cents)}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: NightColors.rule)),
          ),
          child: Row(
            children: [
              Face(person: index, initials: initials[index]),
              const SizedBox(width: 12),
              Expanded(
                child: NameAndAmount(
                  name: label,
                  amount: formatMoney(transfer.cents),
                  nameStyle: text.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  amountStyle: text.titleMedium?.copyWith(
                    color: to.isMe ? AppColors.teal : null,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, color: AppColors.inkSoft),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.amount,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String? amount;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: amount == null ? label : '$label, $amount',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            border: last
                ? null
                : const Border(bottom: BorderSide(color: NightColors.rule)),
          ),
          child: Row(
            children: [
              SizedBox(width: 40, child: Icon(icon, color: AppColors.ink)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
              if (amount case final amount?) ...[
                const SizedBox(width: 12),
                Text(amount, style: text.titleMedium),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: AppColors.inkSoft),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// How one person's amount comes together, bill by bill. A bill they paid
/// counts against what they owe.
void _showPerson(BuildContext context, SplitGroup group, String id) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: NightColors.card,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      final index = group.people.indexWhere((p) => p.id == id);
      final person = group.people[index];
      final owed = group.transfers.where((t) => t.from == id).toList();
      final parts = [
        for (final t in owed)
          '${formatMoney(t.cents)} to ${t.to == group.me.id ? 'you' : group.person(t.to).name}',
      ].join(', ');
      final bills = [
        for (final b in group.bills.reversed)
          (
            bill: b,
            cents: (b.shares[id] ?? 0) - (b.paidBy == id ? b.totalCents : 0),
          ),
      ].where((b) => b.cents != 0);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Face(person: index, initials: groupInitials(group)[index]),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      person.isMe ? 'You' : person.name,
                      style: text.headlineSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatMoney(owed.fold(0, (a, t) => a + t.cents)),
                  style: text.displayLarge?.copyWith(color: AppColors.ink),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$parts.',
                style: text.bodyLarge?.copyWith(
                  color: NightColors.note,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 12),
              for (final b in bills)
                Container(
                  constraints: const BoxConstraints(minHeight: 56),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: NightColors.rule)),
                  ),
                  child: NameAndAmount(
                    name: b.bill.place.isEmpty ? 'Bill' : b.bill.place,
                    amount:
                        '${b.cents < 0 ? '−' : ''}${formatMoney(b.cents.abs())}',
                    nameStyle: text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// The whole group as a picture for the chat: who pays whom, at a fixed
/// text size so it reads the same on any phone.
class _GroupShareCard extends StatelessWidget {
  const _GroupShareCard({required this.group, required this.date});

  final SplitGroup group;
  final String date;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final initials = groupInitials(group);
    final transfers = group.transfers;
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Material(
        color: NightColors.ground,
        child: SizedBox(
          width: 390,
          child: Stack(
            children: [
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: CobaltField(height: 220, drift: false),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      group.name,
                      style: text.headlineMedium?.copyWith(
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$date · ${formatMoney(_transfersCents(transfers))}',
                      style: text.bodyMedium?.copyWith(color: NightColors.note),
                    ),
                    const SizedBox(height: 12),
                    for (final (k, t) in transfers.indexed)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          border: k == transfers.length - 1
                              ? null
                              : const Border(
                                  bottom: BorderSide(color: NightColors.rule),
                                ),
                        ),
                        child: Row(
                          children: [
                            Face(
                              person: _indexOf(t.from),
                              initials: initials[_indexOf(t.from)],
                              size: 32,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _shareLine(group, t),
                                style: text.titleMedium,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              formatMoney(t.cents),
                              style: text.titleLarge?.copyWith(
                                fontFamily: AppFonts.sans,
                                fontFeatures: AppFonts.tabular,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          'viOS',
                          style: text.titleSmall?.copyWith(
                            fontFamily: AppFonts.serif,
                            fontWeight: FontWeight.w800,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _indexOf(String id) => group.people.indexWhere((p) => p.id == id);
}

/// The owner is the one sending it, so it speaks as them.
String _shareLine(SplitGroup group, Transfer t) {
  final from = group.person(t.from), to = group.person(t.to);
  final payer = from.isMe ? 'I pay' : '${from.name} pays';
  return '$payer ${to.isMe ? 'me' : to.name}';
}

/// What changes hands to settle the group, not the bills behind it.
int _transfersCents(List<Transfer> transfers) =>
    transfers.fold(0, (a, t) => a + t.cents);

/// The same lines in words, for apps that only take text.
String groupShareText(SplitGroup group) {
  final transfers = group.transfers;
  final lines = [
    for (final t in transfers)
      '${_shareLine(group, t)} ${formatMoney(t.cents)}',
  ].join('\n');
  return '${group.name}:\n$lines\nTotal ${formatMoney(_transfersCents(transfers))}';
}
