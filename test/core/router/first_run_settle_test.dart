import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/auth/domain/auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';

Future<FakeAuthRepository> _open(WidgetTester tester, {DateTime? since}) async {
  final auth = FakeAuthRepository(signedIn: true)..first = FirstRun.pending;
  final finance = FixtureFinanceRepository(
    FinanceMonth(
      month: DateTime(2026, 10),
      categories: const [],
      transactions: const [],
    ),
    firstMonth: since,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        financeRepositoryProvider.overrideWithValue(finance),
        todayProvider.overrideWithValue(fixtureToday),
      ],
      child: Consumer(
        builder: (context, ref, _) => MaterialApp.router(
          theme: AppTheme.night(),
          routerConfig: ref.watch(routerProvider),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  testWidgets('an account with data is quietly marked done, never shown '
      'the intro', (tester) async {
    final auth = await _open(tester, since: DateTime(2026, 7));
    expect(auth.first, FirstRun.done);
    expect(find.text('What comes in each month?'), findsNothing);
  });

  testWidgets('a new account with no data is sent to the intro', (
    tester,
  ) async {
    final auth = await _open(tester);
    expect(auth.first, FirstRun.pending);
    expect(find.text('What comes in each month?'), findsOneWidget);
  });
}
