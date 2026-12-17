import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/press_in.dart';
import '../../finance/domain/starter_budget.dart';
import '../../finance/presentation/category_style.dart';
import '../data/onboarding_providers.dart';
import 'onboarding_widgets.dart';

/// First run, step 2: which starting split of income to begin from.
class SplitChoiceScreen extends ConsumerStatefulWidget {
  const SplitChoiceScreen({super.key});

  @override
  ConsumerState<SplitChoiceScreen> createState() => _SplitChoiceScreenState();
}

class _SplitChoiceScreenState extends ConsumerState<SplitChoiceScreen> {
  late StarterSplit _picked = ref.read(onboardingDraftProvider).split;
  bool _saving = false;
  String? _error;

  void _use() {
    ref.read(onboardingDraftProvider.notifier).pick(_picked);
    context.push(Routes.welcomeBudget);
  }

  Future<void> _own() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await finishBudgetStep(
        context,
        ref,
        incomeOnlyEdits(ref.read(onboardingDraftProvider).incomeCents),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = budgetSaveError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingPage(
      title: 'Start from a split',
      note: 'Pick a starting point. You can change every share next.',
      onBack: context.pop,
      error: _error,
      primary: PrimaryAction(
        label: 'Use this split',
        saving: _saving,
        onPressed: _use,
      ),
      secondary: TextButton(
        onPressed: _saving ? null : _own,
        child: const Text("I'll set my own"),
      ),
      children: [
        for (final (i, split) in StarterSplit.values.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          _SplitCard(
            title: switch (split) {
              StarterSplit.fiftyThirtyTwenty => '50 / 30 / 20',
              StarterSplit.seventyTwentyTen => '70 / 20 / 10',
            },
            note: switch (split) {
              StarterSplit.fiftyThirtyTwenty =>
                'Half to bills, 30% to spend, 20% saved.',
              StarterSplit.seventyTwentyTen =>
                '70% to bills and spending, 20% saved, 10% to debt.',
            },
            split: split,
            selected: split == _picked,
            onTap: () => setState(() => _picked = split),
          ),
        ],
      ],
    );
  }
}

class _SplitCard extends StatelessWidget {
  const _SplitCard({
    required this.title,
    required this.note,
    required this.split,
    required this.selected,
    required this.onTap,
  });

  final String title, note;
  final StarterSplit split;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = [
      for (final g in starterGroups)
        if ((split.percents[g] ?? 0) > 0) g,
    ];
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $note',
      excludeSemantics: true,
      onTap: onTap,
      child: PressIn(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.fast,
          curve: Motion.easeOut,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: NightColors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.ink : NightColors.card,
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(title, style: theme.textTheme.titleMedium),
                  ),
                  if (selected)
                    const Icon(Icons.check, size: 20, color: AppColors.teal),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                note,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 16),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: 12,
                    child: Row(
                      children: [
                        for (final (i, g) in shown.indexed) ...[
                          if (i > 0) const SizedBox(width: 2),
                          Expanded(
                            flex: split.percents[g]!,
                            child: ColoredBox(color: groupColor(g)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ExcludeSemantics(
                child: Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    for (final g in shown)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: groupColor(g),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '${starterGroupName(g)} ${split.percents[g]}%',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: AppColors.inkSoft,
                              ),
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
}
