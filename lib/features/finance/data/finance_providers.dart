import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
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

/// The category Home's card row is filtered to; null is "All transactions".
/// Kept for as long as the app is open.
final homeFilterProvider = NotifierProvider<CategoryChoice, String?>(
  CategoryChoice.new,
);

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
