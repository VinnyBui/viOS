import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../finance/domain/money.dart';
import '../domain/split_draft.dart';
import 'split_controller.dart';
import 'split_widgets.dart';

/// From this many people, a row of faces won't fit, so each item opens a
/// sheet of names instead.
const bigGroup = 7;

/// Who had each item. Tap faces, or press one and slide across the row to
/// pick several.
class SplitAssignScreen extends ConsumerStatefulWidget {
  const SplitAssignScreen({super.key});

  @override
  ConsumerState<SplitAssignScreen> createState() => _SplitAssignScreenState();
}

class _SplitAssignScreenState extends ConsumerState<SplitAssignScreen> {
  final _rows = <int, GlobalKey>{};
  int? _flash;
  Timer? _flashTimer;

  @override
  void dispose() {
    _flashTimer?.cancel();
    super.dispose();
  }

  void _set(int item, int person, bool on) {
    HapticFeedback.selectionClick();
    ref.read(splitProvider.notifier).setOwner(item, person, on: on);
  }

  /// Brings the first item without anyone into view and lights it up.
  void _jump(int item) {
    final context = _rows[item]?.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      alignment: 0.3,
      duration: Motion.reduced(this.context) ? Duration.zero : Motion.medium,
      curve: Motion.easeInOut,
    );
    setState(() => _flash = item);
    _flashTimer?.cancel();
    // Long enough to find it; not an animation.
    _flashTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  Future<void> _who(int item) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      // The names take drags for sliding, so the sheet closes by Done,
      // back or a tap outside.
      enableDrag: false,
      builder: (_) => _WhoSheet(item: item, onSet: _set),
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(splitProvider);
    final theme = Theme.of(context);
    final initials = draft.initials;
    final names = draft.names;
    final unassigned = draft.unassigned;
    final big = draft.people.length >= bigGroup;
    final shares = draft.shares;
    return SplitPage(
      // Just the total: the place is on the screens either side, and a
      // long one would crowd the list.
      status: formatMoney(draft.totalCents),
      title: 'Who had what?',
      subtitle: big
          ? 'Tap an item to pick who had it. Slide across names to pick '
                'several.'
          : 'Tap who had each item. Slide across the faces to pick several '
                'at once.',
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      content: [
        const SizedBox(height: 4),
        for (final (i, item) in draft.items.indexed) ...[
          AnimatedContainer(
            key: _rows.putIfAbsent(i, GlobalKey.new),
            duration: Motion.medium,
            curve: Motion.easeOut,
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            decoration: BoxDecoration(
              color: _flash == i ? NightColors.card : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NameAndAmount(name: item.name, amount: formatMoney(item.cents)),
                const SizedBox(height: 10),
                if (big)
                  _Picked(item: item, initials: initials, onTap: () => _who(i))
                else
                  FaceRow(
                    itemName: item.name,
                    owners: item.owners,
                    initials: initials,
                    names: names,
                    onSet: (person, on) => _set(i, person, on),
                    trailing: _ShareNote(item: item),
                  ),
              ],
            ),
          ),
          // Under the highlight, not part of it, so it stays straight.
          if (i < draft.items.length - 1)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Divider(height: 1),
            ),
        ],
      ],
      footer: SplitFooter(
        children: [
          if (big)
            _MyShare(
              mine: shares.first.totalCents,
              others: shares.skip(1).fold(0, (a, s) => a + s.totalCents),
              count: shares.length - 1,
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  for (final (p, share) in shares.indexed)
                    Expanded(
                      child: Semantics(
                        label: '${names[p]}, ${formatMoney(share.totalCents)}',
                        excludeSemantics: true,
                        child: Column(
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                formatMoney(share.totalCents),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              names[p],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (unassigned.isEmpty)
            FilledButton(
              onPressed: () => context.push(Routes.splitResult),
              child: const Text('See who owes what'),
            )
          else
            // Not disabled: it says what's missing and takes you there.
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: NightColors.rule,
                foregroundColor: AppColors.ink,
              ),
              onPressed: () => _jump(unassigned.first),
              child: Text(
                unassigned.length == 1
                    ? '1 item left · ${draft.items[unassigned.first].name}'
                    : '${unassigned.length} items left · show the first',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}

/// "$2.13 each" on a shared item, "No one yet" on an empty one.
class _ShareNote extends StatelessWidget {
  const _ShareNote({required this.item});

  final SplitItem item;

  @override
  Widget build(BuildContext context) {
    final n = item.owners.length;
    if (n == 1) return const SizedBox.shrink();
    return Text(
      n == 0 ? 'No one yet' : '${formatMoney((item.cents / n).round())} each',
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: n == 0 ? AppColors.inkMuted : AppColors.inkSoft),
    );
  }
}

/// Everyone's face for one item. Tap one to flip it; press and slide
/// sideways and every face from there to the finger takes the first one's
/// new state. Sliding back undoes the faces it leaves.
class FaceRow extends StatefulWidget {
  const FaceRow({
    super.key,
    required this.itemName,
    required this.owners,
    required this.initials,
    required this.names,
    required this.onSet,
    this.trailing,
    this.columns,
  });

  final String itemName;
  final Set<int> owners;
  final List<String> initials, names;
  final void Function(int person, bool on) onSet;
  final Widget? trailing;

  /// Lays the people out as a grid of named chips this many across, for
  /// the sheet. Null is a row of faces.
  final int? columns;

  @override
  State<FaceRow> createState() => _FaceRowState();
}

class _FaceRowState extends State<FaceRow> {
  final _keys = <GlobalKey>[];

  /// What a slide sets faces to, the face it started on, the face under
  /// the finger now, and who had the item before it started.
  bool? _to;
  int? _anchor, _last;
  Set<int> _before = const {};

  int? _hit(Offset global) {
    for (final (i, key) in _keys.indexed) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final local = box.globalToLocal(global);
      if (box.size.contains(local)) return i;
    }
    return null;
  }

  void _flip(int person) =>
      widget.onSet(person, !widget.owners.contains(person));

  void _start(Offset global) {
    final person = _hit(global);
    if (person == null) return;
    _before = {...widget.owners};
    _to = !_before.contains(person);
    _anchor = _last = person;
    widget.onSet(person, _to!);
  }

  /// Everyone from the first face to the one under the finger takes the
  /// slide's state; sliding back lets go of the faces left behind, so they
  /// return to how they were.
  void _move(Offset global) {
    final to = _to, anchor = _anchor;
    final person = _hit(global);
    if (to == null || anchor == null || person == null || person == _last) {
      return;
    }
    _last = person;
    final lo = person < anchor ? person : anchor;
    final hi = person < anchor ? anchor : person;
    for (var p = 0; p < widget.initials.length; p++) {
      final want = p >= lo && p <= hi ? to : _before.contains(p);
      if (widget.owners.contains(p) != want) widget.onSet(p, want);
    }
  }

  void _end() {
    _to = null;
    _anchor = _last = null;
    _before = const {};
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.initials.length;
    while (_keys.length < n) {
      _keys.add(GlobalKey());
    }
    final columns = widget.columns;
    final children = [
      for (var p = 0; p < n; p++)
        Semantics(
          key: _keys[p],
          button: true,
          toggled: widget.owners.contains(p),
          label: '${widget.names[p]}, ${widget.itemName}',
          onTap: () => _flip(p),
          child: columns == null
              ? Padding(
                  // 48dp to touch, 40 to see.
                  padding: const EdgeInsets.all(4),
                  child: Face(
                    person: p,
                    initials: widget.initials[p],
                    on: widget.owners.contains(p),
                  ),
                )
              : _NameChip(
                  person: p,
                  initials: widget.initials[p],
                  name: widget.names[p],
                  on: widget.owners.contains(p),
                ),
        ),
    ];

    final layout = columns == null
        ? Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...children,
              if (widget.trailing case final t?)
                Padding(padding: const EdgeInsets.only(left: 8), child: t),
            ],
          )
        : LayoutBuilder(
            builder: (context, constraints) {
              const gap = 8.0;
              final width =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final c in children) SizedBox(width: width, child: c),
                ],
              );
            },
          );

    // The row slides sideways only, so the list still scrolls; the grid
    // sits in a sheet that doesn't, so it slides any way.
    return GestureDetector(
      excludeFromSemantics: true,
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onTapUp: (d) {
        if (_hit(d.globalPosition) case final p?) _flip(p);
      },
      onHorizontalDragStart: columns == null
          ? (d) => _start(d.globalPosition)
          : null,
      onHorizontalDragUpdate: columns == null
          ? (d) => _move(d.globalPosition)
          : null,
      onHorizontalDragEnd: columns == null ? (_) => _end() : null,
      onHorizontalDragCancel: columns == null ? _end : null,
      onPanStart: columns == null ? null : (d) => _start(d.globalPosition),
      onPanUpdate: columns == null ? null : (d) => _move(d.globalPosition),
      onPanEnd: columns == null ? null : (_) => _end(),
      onPanCancel: columns == null ? null : _end,
      child: layout,
    );
  }
}

class _NameChip extends StatelessWidget {
  const _NameChip({
    required this.person,
    required this.initials,
    required this.name,
    required this.on,
  });

  final int person;
  final String initials, name;
  final bool on;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.press,
      curve: Motion.easeOut,
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: on ? AppColors.ink : NightColors.rule,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Face(person: person, initials: initials, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                color: on ? NightColors.ground : AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A big group's item: the faces already on it, and the button that opens
/// the names.
class _Picked extends StatelessWidget {
  const _Picked({
    required this.item,
    required this.initials,
    required this.onTap,
  });

  final SplitItem item;
  final List<String> initials;
  final VoidCallback onTap;

  static const _shown = 5;

  @override
  Widget build(BuildContext context) {
    final owners = item.owners.toList()..sort();
    final n = owners.length;
    final label = switch (n) {
      0 => 'Who had this?',
      1 => owners.first == 0 ? 'Me · change' : '1 person · change',
      _ => '$n people · ${formatMoney((item.cents / n).round())} each',
    };
    return Row(
      children: [
        if (n > 0) ...[
          ExcludeSemantics(
            child: SizedBox(
              height: 28,
              width: 28 + 20.0 * (n.clamp(1, _shown) - 1),
              child: Stack(
                children: [
                  for (final (k, p) in owners.take(_shown).indexed)
                    Positioned(
                      left: 20.0 * k,
                      child: Face(
                        person: p,
                        initials: initials[p],
                        size: 28,
                        ring: true,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Material(
            color: n == 0 ? NightColors.rule : NightColors.card,
            shape: const StadiumBorder(),
            child: InkWell(
              onTap: onTap,
              customBorder: const StadiumBorder(),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A big group's footer: the owner's share and what the rest owe.
class _MyShare extends StatelessWidget {
  const _MyShare({
    required this.mine,
    required this.others,
    required this.count,
  });

  final int mine, others, count;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text('Your share ${formatMoney(mine)}', style: text.titleSmall),
          Text(
            '${formatMoney(others)} from $count others',
            style: text.bodyMedium?.copyWith(color: AppColors.inkSoft),
          ),
        ],
      ),
    );
  }
}

/// A big group's names for one item, two across.
class _WhoSheet extends ConsumerWidget {
  const _WhoSheet({required this.item, required this.onSet});

  final int item;
  final void Function(int item, int person, bool on) onSet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(splitProvider);
    final it = draft.items[item];
    final theme = Theme.of(context);
    final n = it.owners.length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        // Scrolls only when the names don't fit; until then every drag is
        // a slide.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NameAndAmount(
                name: it.name,
                amount: formatMoney(it.cents),
                nameStyle: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                n == 0
                    ? 'Slide across names to pick several.'
                    : n == 1
                    ? '1 person. Slide across names to pick several.'
                    : '$n people · ${formatMoney((it.cents / n).round())} '
                          'each. Slide across names to pick several.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 16),
              FaceRow(
                itemName: it.name,
                owners: it.owners,
                initials: draft.initials,
                names: draft.names,
                columns: 2,
                onSet: (person, on) => onSet(item, person, on),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
