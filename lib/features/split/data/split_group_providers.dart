import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/split_group.dart';
import '../domain/split_group_repository.dart';
import 'supabase_split_group_repository.dart';

final splitGroupRepositoryProvider = Provider<SplitGroupRepository>(
  (ref) => SupabaseSplitGroupRepository(ref.watch(supabaseClientProvider)),
);

/// Groups swiped away, by id. They stay out of the list while Undo is on
/// offer, and only then are they deleted for real.
class DeletingGroups extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void add(String id) => state = {...state, id};

  void remove(String id) => state = {...state}..remove(id);
}

final deletingGroupsProvider = NotifierProvider<DeletingGroups, Set<String>>(
  DeletingGroups.new,
);

/// Every group. Refresh with `ref.invalidate` after any change.
final splitGroupsProvider = FutureProvider.autoDispose<List<SplitGroup>>(
  (ref) => ref.watch(splitGroupRepositoryProvider).loadGroups(),
);
