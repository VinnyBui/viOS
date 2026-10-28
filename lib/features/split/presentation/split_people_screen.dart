import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../domain/split_draft.dart';
import 'split_controller.dart';
import 'split_widgets.dart';

/// How many are splitting, then their names. A scanned receipt is read
/// meanwhile.
class SplitPeopleScreen extends ConsumerStatefulWidget {
  const SplitPeopleScreen({super.key});

  @override
  ConsumerState<SplitPeopleScreen> createState() => _SplitPeopleScreenState();
}

class _SplitPeopleScreenState extends ConsumerState<SplitPeopleScreen> {
  final _names = <TextEditingController>[];

  @override
  void initState() {
    super.initState();
    _sync(ref.read(splitProvider).people);
  }

  @override
  void dispose() {
    for (final c in _names) {
      c.dispose();
    }
    super.dispose();
  }

  /// One field per person after the owner, keeping what's typed.
  void _sync(List<String> people) {
    while (_names.length < people.length - 1) {
      _names.add(TextEditingController(text: people[_names.length + 1]));
    }
    while (_names.length > people.length - 1) {
      _names.removeLast().dispose();
    }
  }

  void _count(int delta) {
    final split = ref.read(splitProvider.notifier);
    final n = ref.read(splitProvider).people.length + delta;
    if (n < 2 || n > SplitDraft.maxPeople) return;
    HapticFeedback.selectionClick();
    split.setPeopleCount(n);
    setState(() => _sync(ref.read(splitProvider).people));
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(splitProvider);
    final theme = Theme.of(context);
    final n = draft.people.length;
    final initials = draft.initials;

    return SplitPage(
      title: "Who's splitting?",
      subtitle: 'Count yourself in. Names are optional.',
      status: switch (draft.scan) {
        Reading() => 'Reading the receipt…',
        Read(:final receipt) =>
          '${receipt.items.length} item${receipt.items.length == 1 ? '' : 's'} read',
        ScanFailed() => "Couldn't read the receipt",
        NotScanned() => null,
      },
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      content: [
        const SizedBox(height: 28),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _StepButton(
              icon: Icons.remove,
              label: 'One fewer person',
              onTap: n > 2 ? () => _count(-1) : null,
            ),
            const SizedBox(width: 20),
            // The count shrinks rather than push the buttons off screen.
            Flexible(
              child: Semantics(
                liveRegion: true,
                label: '$n people',
                excludeSemantics: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 88),
                    child: Column(
                      children: [
                        Text(
                          '$n',
                          style: theme.textTheme.displayLarge?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'people',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 20),
            _StepButton(
              icon: Icons.add,
              label: 'One more person',
              onTap: n < SplitDraft.maxPeople ? () => _count(1) : null,
            ),
          ],
        ),
        const SizedBox(height: 28),
        _NameRow(
          // The owner is always first and can't be renamed, so no field
          // underline.
          editable: false,
          face: Face(person: 0, initials: initials[0], size: 28),
          child: Text('Me', style: theme.textTheme.bodyLarge),
        ),
        for (var i = 1; i < n; i++) ...[
          const SizedBox(height: 8),
          _NameRow(
            face: Face(person: i, initials: initials[i], size: 28),
            child: TextField(
              controller: _names[i - 1],
              textCapitalization: TextCapitalization.words,
              textInputAction: i == n - 1
                  ? TextInputAction.done
                  : TextInputAction.next,
              maxLength: 40,
              decoration: InputDecoration(
                hintText: 'Person ${i + 1}',
                counterText: '',
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (v) => ref.read(splitProvider.notifier).setName(i, v),
            ),
          ),
        ],
      ],
      footer: SplitFooter(
        ruled: false,
        children: switch (draft.scan) {
          // The receipt is read while names go in; the button shows how
          // far along it is, and going ahead anyway is fine.
          Reading() => [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                "Add who's here while it reads. Usually under 10 seconds.",
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ),
            _ReadingButton(onTap: () => context.push(Routes.splitItems)),
          ],
          Read(:final receipt) => [
            FilledButton(
              onPressed: () => context.push(Routes.splitItems),
              child: Text(
                receipt.items.length == 1
                    ? 'Next: check the item'
                    : 'Next: check the ${receipt.items.length} items',
              ),
            ),
          ],
          _ => [
            FilledButton(
              onPressed: () => context.push(Routes.splitItems),
              child: const Text('Next: add the items'),
            ),
          ],
        },
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton.filled(
      tooltip: label,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: NightColors.card,
        foregroundColor: AppColors.ink,
        disabledBackgroundColor: NightColors.card,
        disabledForegroundColor: AppColors.inkMuted,
        minimumSize: const Size(56, 56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      icon: Icon(icon),
    );
  }
}

/// A face and a name on a card with a field's underline.
class _NameRow extends StatelessWidget {
  const _NameRow({
    required this.face,
    required this.child,
    this.editable = true,
  });

  final Widget face, child;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: NightColors.card,
        borderRadius: editable
            ? const BorderRadius.vertical(top: Radius.circular(14))
            : BorderRadius.circular(14),
        border: editable
            ? const Border(bottom: BorderSide(color: AppColors.outline))
            : null,
      ),
      child: Row(
        children: [
          face,
          const SizedBox(width: 12),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Next, while the receipt is still being read: it fills toward nine
/// tenths over about how long a read takes, and finishes when it's done
/// (the screen swaps in the real button then). Reduced motion shows it
/// still, half full.
class _ReadingButton extends StatefulWidget {
  const _ReadingButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_ReadingButton> createState() => _ReadingButtonState();
}

class _ReadingButtonState extends State<_ReadingButton>
    with SingleTickerProviderStateMixin {
  late final _fill = AnimationController(
    vsync: this,
    duration: Motion.scanEstimate,
  )..forward();

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    final style = Theme.of(context).textTheme.titleMedium;
    return Semantics(
      button: true,
      label: 'Reading the receipt. Go ahead anyway',
      excludeSemantics: true,
      child: Material(
        color: NightColors.rule,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: SizedBox(
            height: 56,
            child: Stack(
              children: [
                AnimatedBuilder(
                  animation: _fill,
                  builder: (context, _) => FractionallySizedBox(
                    widthFactor: reduced
                        ? 0.5
                        : 0.9 * Motion.easeOut.transform(_fill.value),
                    heightFactor: 1,
                    // A soft ink wash, like the loading shimmer.
                    child: ColoredBox(
                      color: AppColors.ink.withValues(alpha: 0.12),
                    ),
                  ),
                ),
                Center(child: Text('Reading the receipt…', style: style)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
