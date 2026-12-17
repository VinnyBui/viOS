import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../auth/data/supabase_auth_repository.dart';
import '../../auth/domain/auth_repository.dart';
import '../../finance/data/finance_providers.dart';
import '../../finance/domain/budget_plan.dart';
import '../../finance/domain/finance_month.dart';
import '../../finance/domain/finance_repository.dart';
import '../../finance/domain/starter_budget.dart';
import '../data/onboarding_providers.dart';

/// The shape every first-run step shares: back arrow, a serif title, one
/// plain line, the step's content, and the actions pinned at the bottom
/// (the primary full width, a text button under it).
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({
    super.key,
    required this.title,
    required this.note,
    required this.children,
    required this.primary,
    this.secondary,
    this.onBack,
    this.error,
  });

  final String title, note;
  final List<Widget> children;
  final Widget primary;
  final Widget? secondary;

  /// Null on the first step, which has nowhere to go back to.
  final VoidCallback? onBack;

  /// A form-level error, shown above the primary action.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Little room left above the keyboard: the back row and the text button
    // wait so the field and the primary action stay on screen.
    final cramped =
        MediaQuery.viewInsetsOf(context).bottom > 0 &&
        MediaQuery.sizeOf(context).height -
                MediaQuery.viewInsetsOf(context).bottom <
            400;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: cramped ? 0 : 56,
              child: Align(
                alignment: Alignment.centerLeft,
                child: onBack == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: IconButton(
                          tooltip: 'Back',
                          onPressed: onBack,
                          icon: const Icon(Icons.arrow_back),
                        ),
                      ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: theme.textTheme.headlineLarge),
                    const SizedBox(height: 12),
                    Text(
                      note,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: NightColors.note,
                      ),
                    ),
                    const SizedBox(height: 32),
                    ...children,
                  ],
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    (MediaQuery.sizeOf(context).height -
                        MediaQuery.viewInsetsOf(context).bottom) *
                    0.5,
              ),
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  size: 20,
                                  color: AppColors.seal,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    error!,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: AppColors.seal,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      primary,
                      if (secondary != null && !cramped) ...[
                        const SizedBox(height: 8),
                        SizedBox(height: 48, child: secondary),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The full-width primary action; [saving] cross-fades its label to a
/// spinner.
class PrimaryAction extends StatelessWidget {
  const PrimaryAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.saving = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: saving ? null : onPressed,
      child: AnimatedSwitcher(
        duration: Motion.fast,
        child: saving
            ? const SizedBox(
                key: ValueKey('saving'),
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label, key: const ValueKey('label')),
      ),
    );
  }
}

/// The groups the starter budget splits income across, in the order the
/// rows list them.
const starterGroups = [
  BudgetGroup.bills,
  BudgetGroup.expenses,
  BudgetGroup.savings,
  BudgetGroup.debt,
];

String starterGroupName(BudgetGroup group) => switch (group) {
  BudgetGroup.income => 'Income',
  BudgetGroup.bills => 'Bills',
  BudgetGroup.expenses => 'Expenses',
  BudgetGroup.savings => 'Savings',
  BudgetGroup.debt => 'Debt',
};

/// Saves [edits] (none when empty) for this month, then marks the budget
/// step done and moves on to the tour. Throws [FinanceFailure] when the save
/// fails; a failed flag save never stops the flow, because the budget is
/// already in and the flow can't come back for a user with data.
Future<void> finishBudgetStep(
  BuildContext context,
  WidgetRef ref,
  List<PlanEdit> edits, {
  Map<BudgetGroup, int>? starterCents,
}) async {
  final router = GoRouter.of(context);
  if (edits.isNotEmpty) {
    await ref
        .read(financeRepositoryProvider)
        .savePlan(ref.read(thisMonthProvider), edits);
    ref
      ..invalidate(budgetPlanProvider)
      ..invalidate(financeMonthProvider)
      ..invalidate(firstDataMonthProvider);
  }
  final draft = ref.read(onboardingDraftProvider.notifier);
  if (starterCents != null) draft.saved(starterCents);
  draft.reach(FirstRun.budgetDone);
  try {
    await ref.read(firstRunProvider.notifier).save(FirstRun.budgetDone);
  } on AuthFailure {
    // Retried on the next launch; the session carries on regardless.
  }
  router.go(Routes.welcomeTour);
}

/// Only the Income category, or nothing when [incomeCents] is 0.
List<PlanEdit> incomeOnlyEdits(int incomeCents) => [
  for (final e in starterEdits(incomeCents, const {}))
    if (e.category.group == BudgetGroup.income) e,
];

/// What a failed budget save says.
String budgetSaveError(Object e) =>
    e is FinanceFailure ? e.message : "Couldn't save the budget. Try again.";
