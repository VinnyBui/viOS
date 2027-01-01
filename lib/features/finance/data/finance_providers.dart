import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/analytics.dart';
import '../domain/budget_plan.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import 'queued_finance_repository.dart';
import 'supabase_finance_repository.dart';

/// Straight to Supabase, with nothing kept on the phone.
final serverFinanceRepositoryProvider = Provider<FinanceRepository>(
  (ref) => SupabaseFinanceRepository(
    ref.watch(supabaseClientProvider),
    // Read at each save, so an app left open over a month end still knows
    // which months have started.
    today: DateTime.now,
  ),
);

/// What screens use: new entries are kept on the phone and sent from there.
final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) =>
      QueuedFinanceRepository(ref.watch(serverFinanceRepositoryProvider), ref),
);

final todayProvider = Provider<DateTime>((ref) => DateTime.now());

final financeMonthProvider = FutureProvider.autoDispose
    .family<FinanceMonth, DateTime>(
      (ref, month) => ref.watch(financeRepositoryProvider).loadMonth(month),
    );

final budgetPlanProvider = FutureProvider.autoDispose
    .family<BudgetPlan, DateTime>(
      (ref, month) => ref.watch(financeRepositoryProvider).loadPlan(month),
    );

/// The month Analytics shows on its own. Apart from [viewedMonthProvider],
/// which Home and Budget share.
final analyticsMonthProvider = NotifierProvider<AnalyticsMonth, DateTime>(
  AnalyticsMonth.new,
);

class AnalyticsMonth extends Notifier<DateTime> {
  @override
  DateTime build() => ref.watch(thisMonthProvider);

  void show(DateTime month) => state = DateTime(month.year, month.month);
}

/// The first day Analytics needs: its usual months, or the month before the
/// picked one when that is further back.
final analyticsStartProvider = Provider<DateTime>((ref) {
  final usual = historyStart(ref.watch(todayProvider));
  final month = ref.watch(analyticsMonthProvider);
  final before = DateTime(month.year, month.month - 1);
  return before.isBefore(usual) ? before : usual;
});

/// What Analytics is worked out from. Invalidate it after entries change.
final spendingHistoryProvider = FutureProvider.autoDispose<SpendingHistory>(
  (ref) => ref
      .watch(financeRepositoryProvider)
      .loadHistory(
        ref.watch(todayProvider),
        from: ref.watch(analyticsStartProvider),
      ),
);

/// How Analytics is laid out, kept while the app is open.
typedef AnalyticsView = ({int months, bool bars, bool places});

final analyticsViewProvider =
    NotifierProvider<AnalyticsViewChoice, AnalyticsView>(
      AnalyticsViewChoice.new,
    );

class AnalyticsViewChoice extends Notifier<AnalyticsView> {
  @override
  AnalyticsView build() => (months: 1, bars: false, places: false);

  void period(int months) =>
      state = (months: months, bars: state.bars, places: state.places);

  void chart({required bool bars}) =>
      state = (months: state.months, bars: bars, places: state.places);

  void tab({required bool places}) =>
      state = (months: state.months, bars: state.bars, places: places);
}

final thisMonthProvider = Provider<DateTime>((ref) {
  final today = ref.watch(todayProvider);
  return DateTime(today.year, today.month);
});

final viewedMonthProvider = NotifierProvider<ViewedMonth, DateTime>(
  ViewedMonth.new,
);

class ViewedMonth extends Notifier<DateTime> {
  @override
  DateTime build() => ref.watch(thisMonthProvider);

  void show(DateTime month) => state = DateTime(month.year, month.month);
}

final firstDataMonthProvider = FutureProvider.autoDispose<DateTime?>(
  (ref) => ref.watch(financeRepositoryProvider).firstDataMonth(),
);

/// Budget's unsaved edits, and whether they're being saved, so a month change
/// from any tab can ask before dropping them or wait. Lives only while Budget
/// does.
final budgetChangesProvider =
    NotifierProvider.autoDispose<BudgetChanges, ({int count, bool saving})>(
      BudgetChanges.new,
    );

class BudgetChanges extends Notifier<({int count, bool saving})> {
  @override
  ({int count, bool saving}) build() => (count: 0, saving: false);

  void report(int count, {required bool saving}) =>
      state = (count: count, saving: saving);
}

/// Whether the Budget overview's "tap a group" hint was closed. Kept for the
/// session only.
final budgetHintDismissedProvider = NotifierProvider<BudgetHintDismissed, bool>(
  BudgetHintDismissed.new,
);

class BudgetHintDismissed extends Notifier<bool> {
  @override
  bool build() => false;

  void dismiss() => state = true;
}

/// Null is "All transactions".
final homeFilterProvider = NotifierProvider<HomeFilterChoice, HomeFilter?>(
  HomeFilterChoice.new,
);

sealed class HomeFilter {
  const HomeFilter();
}

final class CategoryFilter extends HomeFilter {
  const CategoryFilter(this.categoryId);

  final String categoryId;

  @override
  bool operator ==(Object other) =>
      other is CategoryFilter && other.categoryId == categoryId;

  @override
  int get hashCode => categoryId.hashCode;
}

final class GroupFilter extends HomeFilter {
  const GroupFilter(this.group);

  final BudgetGroup group;

  @override
  bool operator ==(Object other) =>
      other is GroupFilter && other.group == group;

  @override
  int get hashCode => group.hashCode;
}

final class WalletFilter extends HomeFilter {
  const WalletFilter();

  @override
  bool operator ==(Object other) => other is WalletFilter;

  @override
  int get hashCode => 0;
}

class HomeFilterChoice extends Notifier<HomeFilter?> {
  @override
  HomeFilter? build() => null;

  void choose(HomeFilter? filter) => state = filter;
}

/// The category of the last entry saved in this session, so the next entry
/// starts on it.
final lastCategoryProvider = NotifierProvider<CategoryChoice, String?>(
  CategoryChoice.new,
);

class CategoryChoice extends Notifier<String?> {
  @override
  String? build() => null;

  void choose(String? categoryId) => state = categoryId;
}
