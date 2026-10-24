import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/auth/presentation/login_screen.dart';

import '../../fake_auth_repository.dart';

Future<FakeAuthRepository> _pump(WidgetTester tester) async {
  final auth = FakeAuthRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
      child: const MaterialApp(home: LoginScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> _fill(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.byType(TextFormField).at(0), email);
  await tester.enterText(find.byType(TextFormField).at(1), password);
}

void main() {
  testWidgets('empty form shows validation and does not sign in', (
    tester,
  ) async {
    final auth = await _pump(tester);

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
    expect(auth.calls, isEmpty);
  });

  testWidgets('bad email is rejected', (tester) async {
    await _pump(tester);
    await _fill(tester, 'nope', 'pw');

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('That doesn\'t look like an email'), findsOneWidget);
  });

  testWidgets('shows a spinner while signing in and trims the email', (
    tester,
  ) async {
    final auth = await _pump(tester)
      ..pending = Completer<void>();
    await _fill(tester, '  me@example.com ', 'pw');

    await tester.tap(find.text('Sign in'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(auth.calls.single, ('me@example.com', 'pw'));

    // No router here, so the spinner stays until the redirect would fire.
    auth.pending!.complete();
    await tester.pump();
  });

  testWidgets('fields are named for screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester);

    expect(
      find.bySemanticsLabel('Email'),
      findsOneWidget,
      reason: 'the caps label is visual only; the field must carry the name',
    );
    expect(find.bySemanticsLabel('Password'), findsOneWidget);
    // The caps text itself is hidden from screen readers.
    expect(find.bySemanticsLabel('EMAIL'), findsNothing);
    handle.dispose();
  });

  testWidgets('failed sign-in shows the error, editing clears it', (
    tester,
  ) async {
    (await _pump(tester)).failWith = 'Wrong email or password.';
    await _fill(tester, 'me@example.com', 'bad');

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Wrong email or password.'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(1), 'bad2');
    await tester.pumpAndSettle();
    expect(find.text('Wrong email or password.'), findsNothing);
  });
}
