import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/budget_plan.dart';
import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';
import 'supabase_finance_repository.dart';

final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) => SupabaseFinanceRepository(ref.watch(supabaseClientProvider)),
);

/// Today, overridable so tests and the dev harness can pin the date.
final todayProvider = Provider<DateTime>((ref) => DateTime.now());

final financeMonthProvider = FutureProvider.autoDispose
    .family<FinanceMonth, DateTime>(
      (ref, month) => ref.watch(financeRepositoryProvider).loadMonth(month),
    );

final budgetPlanProvider = FutureProvider.autoDispose
    .family<BudgetPlan, DateTime>(
      (ref, month) => ref.watch(financeRepositoryProvider).loadPlan(month),
    );

/// What Home's card row is filtered to; null is "All transactions".
/// Kept for as long as the app is open.
final homeFilterProvider = NotifierProvider<HomeFilterChoice, HomeFilter?>(
  HomeFilterChoice.new,
);

/// One of Home's cards: a single expense category, or a whole group.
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
