import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/auth/presentation/login_screen.dart';

import '../../fake_auth_repository.dart';

/// Worst-case input on the narrowest phone, at 200% text. Any layout
/// overflow throws, so these tests fail loudly if something stops fitting.
Future<FakeAuthRepository> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final auth = FakeAuthRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
      child: MaterialApp(
        theme: AppTheme.cobalt(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const LoginScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> _submit(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.byType(TextFormField).at(0), email);
  await tester.enterText(find.byType(TextFormField).at(1), password);
  await tester.ensureVisible(find.byType(FilledButton));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(FilledButton));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('validation messages stay readable at 320dp and 200% text', (
    tester,
  ) async {
    await _pump(tester);
    await _submit(tester, 'aleksandra.wisniewska-kowalczyk', '');

    final error = tester.widget<Text>(
      find.text('That doesn\'t look like an email'),
    );
    // Single-line error text would be cut off with an ellipsis here.
    final painter = TextPainter(
      text: TextSpan(text: error.data, style: error.style),
      textDirection: TextDirection.ltr,
      textScaler: const TextScaler.linear(2),
    )..layout();
    final box = tester.getSize(find.text('That doesn\'t look like an email'));
    expect(
      box.width >= painter.width || box.height > painter.height,
      isTrue,
      reason: 'error message is truncated',
    );
  });

  testWidgets('long server message wraps and keeps the button on screen', (
    tester,
  ) async {
    final auth = await _pump(tester);
    auth.failWith =
        'Password cannot be longer than 72 characters. Passwords longer '
        'than 72 bytes are truncated by bcrypt and are therefore rejected.';
    await _submit(
      tester,
      'bartholomew.fitzgerald@northwind-industries-holdings.example.com',
      'pw',
    );

    expect(find.textContaining('72 characters'), findsOneWidget);
    await tester.ensureVisible(find.byType(FilledButton));
    expect(tester.takeException(), isNull);
  });

  testWidgets('non-Latin and emoji input do not break the fields', (
    tester,
  ) async {
    final auth = await _pump(tester);
    auth.failWith = 'Wrong email or password.';
    await _submit(tester, 'nguyễn.thị.ánh@ví-dụ.vn', 'mật khẩu 🔐 ผ่าน');

    expect(auth.calls.single.$1, 'nguyễn.thị.ánh@ví-dụ.vn');
    expect(tester.takeException(), isNull);
  });
}
