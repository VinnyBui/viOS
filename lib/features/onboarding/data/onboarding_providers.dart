import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_repository.dart';
import '../../finance/domain/finance_month.dart';
import '../../finance/domain/starter_budget.dart';

/// Whether the first-run tour is on screen. The wallet sync sits above the
/// router, so it reads this from the app's own scope; the tour sets it.
final tourActiveProvider = NotifierProvider<TourActive, bool>(TourActive.new);

class TourActive extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool active) => state = active;
}

/// What the first-run steps have gathered so far, kept for this session only.
class OnboardingDraft {
  const OnboardingDraft({
    this.incomeCents = 0,
    this.split = StarterSplit.fiftyThirtyTwenty,
    this.percents = const {},
    this.saved,
    this.reached = FirstRun.pending,
  });

  /// A typical month's take-home pay; 0 when skipped.
  final int incomeCents;
  final StarterSplit split;

  /// The shares being edited on the starter budget screen.
  final Map<BudgetGroup, int> percents;

  /// The amounts saved as the starter budget; null when none were.
  final Map<BudgetGroup, int>? saved;

  /// How far this session got. The router trusts the later of this and the
  /// account's flag, so a flag that failed to save never loops the flow.
  final FirstRun reached;

  OnboardingDraft copyWith({
    int? incomeCents,
    StarterSplit? split,
    Map<BudgetGroup, int>? percents,
    Map<BudgetGroup, int>? saved,
    FirstRun? reached,
  }) => OnboardingDraft(
    incomeCents: incomeCents ?? this.incomeCents,
    split: split ?? this.split,
    percents: percents ?? this.percents,
    saved: saved ?? this.saved,
    reached: reached ?? this.reached,
  );
}

final onboardingDraftProvider =
    NotifierProvider<OnboardingDraftNotifier, OnboardingDraft>(
      OnboardingDraftNotifier.new,
    );

class OnboardingDraftNotifier extends Notifier<OnboardingDraft> {
  @override
  OnboardingDraft build() => const OnboardingDraft();

  void setIncome(int cents) => state = state.copyWith(incomeCents: cents);

  /// Picks [split] and starts its shares afresh.
  void pick(StarterSplit split) =>
      state = state.copyWith(split: split, percents: split.percents);

  void setPercent(BudgetGroup group, int percent) => state = state.copyWith(
    percents: {...state.percents, group: percent.clamp(0, 100)},
  );

  void saved(Map<BudgetGroup, int> cents) =>
      state = state.copyWith(saved: cents);

  void reach(FirstRun step) {
    if (step.index > state.reached.index) {
      state = state.copyWith(reached: step);
    }
  }

  void reset() => state = const OnboardingDraft();
}

/// What the tour can point at. Each key is attached by the real screen
/// that owns the widget, found through [TourTargets.maybeOf]; outside the
/// tour there is none and screens attach nothing.
class TourTargets {
  final leftToSpend = GlobalKey(debugLabel: 'tour left to spend');
  final spendLine = GlobalKey(debugLabel: 'tour spend line');
  final add = GlobalKey(debugLabel: 'tour add');
  final recent = GlobalKey(debugLabel: 'tour recent');
  final budgetTab = GlobalKey(debugLabel: 'tour budget tab');
  final modules = GlobalKey(debugLabel: 'tour modules');
  final gear = GlobalKey(debugLabel: 'tour gear');

  static TourTargets? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TourTargetsScope>()?.targets;
}

class TourTargetsScope extends InheritedWidget {
  const TourTargetsScope({
    super.key,
    required this.targets,
    required super.child,
  });

  final TourTargets targets;

  @override
  bool updateShouldNotify(TourTargetsScope old) => targets != old.targets;
}
