import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/ask.dart';
import '../domain/ask_repository.dart';
import 'supabase_ask_repository.dart';

final askRepositoryProvider = Provider<AskRepository>(
  (ref) => SupabaseAskRepository(ref.watch(supabaseClientProvider)),
);

final askAccessProvider = FutureProvider.autoDispose<AskAccess>(
  (ref) => ref.watch(askRepositoryProvider).loadAccess(),
);
