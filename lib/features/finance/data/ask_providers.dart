import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/ask.dart';
import '../domain/ask_repository.dart';
import 'supabase_ask_repository.dart';

final askRepositoryProvider = Provider<AskRepository>(
  (ref) => SupabaseAskRepository(ref.watch(supabaseClientProvider)),
);

/// Read on each opening of Analytics, so turning it on or off in Supabase
/// takes effect without signing in again. Show no box while it loads or if it
/// fails.
final askAccessProvider = FutureProvider.autoDispose<AskAccess>(
  (ref) => ref.watch(askRepositoryProvider).loadAccess(),
);
