import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/finance_month.dart';
import '../domain/finance_repository.dart';

/// Stands in until the Supabase tables exist, so the app shows the empty
/// state instead of invented numbers.
final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) => const EmptyFinanceRepository(),
);

/// Today, overridable so tests and the dev harness can pin the date.
final todayProvider = Provider<DateTime>((ref) => DateTime.now());

final financeMonthProvider = FutureProvider.autoDispose
    .family<FinanceMonth, DateTime>(
      (ref, month) => ref.watch(financeRepositoryProvider).loadMonth(month),
    );

class EmptyFinanceRepository implements FinanceRepository {
  const EmptyFinanceRepository();

  @override
  Future<FinanceMonth> loadMonth(DateTime month) async =>
      FinanceMonth(month: month, categories: const [], transactions: const []);
}
