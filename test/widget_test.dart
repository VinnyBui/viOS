import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';

import '../dev/finance_fixtures.dart';
import 'fake_auth_repository.dart';

Widget _app(FakeAuthRepository auth) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(auth),
    financeRepositoryProvider.overrideWithValue(
      FixtureFinanceRepository(emptyMonth),
    ),
  ],
  child: const ViosApp(),
);

void main() {
  testWidgets('signed out boots to login', (tester) async {
    await tester.pumpWidget(_app(FakeAuthRepository()));
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('No budget yet'), findsNothing);
  });

  testWidgets('signed in boots to finance, sign out returns to login', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();
    expect(find.text('No budget yet'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Finance, switch module'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('successful sign-in lands on finance', (tester) async {
    await tester.pumpWidget(_app(FakeAuthRepository()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'me@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('No budget yet'), findsOneWidget);
  });
}
