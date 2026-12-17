import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../finance/domain/finance_month.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/starter_budget.dart';
import '../../finance/presentation/category_style.dart';
import '../data/onboarding_providers.dart';
import 'onboarding_widgets.dart';

/// First run, step 3: the income split across the groups, each share
/// adjustable before it's saved.
class StarterBudgetScreen extends ConsumerStatefulWidget {
  const StarterBudgetScreen({super.key});

  @override
  ConsumerState<StarterBudgetScreen> createState() =>
      _StarterBudgetScreenState();
}

class _StarterBudgetScreenState extends ConsumerState<StarterBudgetScreen> {
  static const _step = 5;

  bool _saving = false;
  String? _error;

  Future<void> _save({required bool incomeOnly}) async {
    final draft = ref.read(onboardingDraftProvider);
    final cents = splitCents(draft.incomeCents, draft.percents);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await finishBudgetStep(
        context,
        ref,
        incomeOnly
            ? incomeOnlyEdits(draft.incomeCents)
            : starterEdits(draft.incomeCents, cents),
        starterCents: incomeOnly ? null : cents,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = budgetSaveError(e);
      });
    }
  }

  Future<void> _type(BudgetGroup group, int current) async {
    final typed = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: NightColors.card,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _PercentSheet(group: group, percent: current),
    );
    if (typed != null) {
      ref.read(onboardingDraftProvider.notifier).setPercent(group, typed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final draft = ref.watch(onboardingDraftProvider);
    final notifier = ref.read(onboardingDraftProvider.notifier);
    final percents = draft.percents;
    final cents = splitCents(draft.incomeCents, percents);
    final total = percents.values.fold(0, (s, p) => s + p);
    final assigned = cents.values.fold(0, (s, c) => s + c);
    final left = draft.incomeCents - assigned;
    final over = total > 100;

    return OnboardingPage(
      title: 'Your starter budget',
      note: 'Each share of your income goes to a group. Change them any time.',
      onBack: context.pop,
      error: _error ?? (over ? 'Bring the shares down to 100% or less.' : null),
      primary: PrimaryAction(
        label: 'Use this budget',
        saving: _saving,
        onPressed: over ? null : () => _save(incomeOnly: false),
      ),
      secondary: TextButton(
        onPressed: _saving ? null : () => _save(incomeOnly: true),
        child: const Text('Skip'),
      ),
      children: [
        Text(
          'Monthly income',
          style: theme.textTheme.bodyLarge?.copyWith(color: AppColors.inkSoft),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            formatMoney(draft.incomeCents),
            style: theme.textTheme.displayLarge,
          ),
        ),
        const SizedBox(height: 24),
        for (final group in starterGroups) ...[
          const Divider(height: 1, thickness: 1, color: NightColors.rule),
          _ShareRow(
            group: group,
            percent: percents[group] ?? 0,
            cents: cents[group] ?? 0,
            onChange: (p) => notifier.setPercent(group, p),
            onType: () => _type(group, percents[group] ?? 0),
            step: _step,
          ),
        ],
        const Divider(height: 1, thickness: 1, color: NightColors.rule),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Semantics(
            liveRegion: true,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    over ? 'Over-planned' : 'Left to assign',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: over ? AppColors.seal : AppColors.inkSoft,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      formatMoney(over ? -left : left),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: over ? AppColors.seal : AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One group: its colour key, name and amount, then − 40% + to move its
/// share by [step] points. Tapping the number types one.
class _ShareRow extends StatelessWidget {
  const _ShareRow({
    required this.group,
    required this.percent,
    required this.cents,
    required this.onChange,
    required this.onType,
    required this.step,
  });

  final BudgetGroup group;
  final int percent, cents, step;
  final ValueChanged<int> onChange;
  final VoidCallback onType;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = starterGroupName(group);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: groupColor(group),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatMoney(cents),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Less $name',
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              onPressed: percent <= 0
                  ? null
                  : () => onChange((percent - step).clamp(0, 100)),
              icon: const Icon(Icons.remove, size: 20),
            ),
            Semantics(
              button: true,
              label: '$name share, $percent percent. Type a share',
              excludeSemantics: true,
              onTap: onType,
              child: InkWell(
                onTap: onType,
                borderRadius: BorderRadius.circular(14),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 52,
                    minHeight: 48,
                  ),
                  child: Center(
                    child: Text(
                      '$percent%',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'More $name',
              constraints: const BoxConstraints.tightFor(width: 48, height: 48),
              onPressed: percent >= 100
                  ? null
                  : () => onChange((percent + step).clamp(0, 100)),
              icon: const Icon(Icons.add, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _PercentSheet extends StatefulWidget {
  const _PercentSheet({required this.group, required this.percent});

  final BudgetGroup group;
  final int percent;

  @override
  State<_PercentSheet> createState() => _PercentSheetState();
}

class _PercentSheetState extends State<_PercentSheet> {
  late final _text = TextEditingController(text: '${widget.percent}');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() =>
      Navigator.of(context).pop((int.tryParse(_text.text) ?? 0).clamp(0, 100));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = starterGroupName(widget.group);
    // With the keyboard up and little room, the label carries the name and
    // the title waits so the field and Done stay on screen.
    final cramped =
        MediaQuery.viewInsetsOf(context).bottom > 0 &&
        MediaQuery.sizeOf(context).height -
                MediaQuery.viewInsetsOf(context).bottom <
            400;
    final gap = cramped ? 8.0 : 16.0;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, cramped ? 8 : 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!cramped) ...[
              Text(
                '$name share',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              SizedBox(height: gap),
            ],
            TextField(
              controller: _text,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              onSubmitted: (_) => _done(),
              decoration: InputDecoration(
                labelText: cramped
                    ? '$name share, percent of income'
                    : 'Percent of income',
                suffixText: '%',
              ),
            ),
            SizedBox(height: gap),
            FilledButton(onPressed: _done, child: const Text('Done')),
          ],
        ),
      ),
    );
  }
}
