import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/finance/presentation/finance_shell.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/fitness/presentation/fitness_shell.dart';
import 'package:vi_os/features/settings/presentation/settings_screen.dart';
import 'package:vi_os/core/theme/app_theme.dart';

import '../dev/finance_fixtures.dart';
import 'fake_auth_repository.dart';
import 'fake_catalog.dart';
import 'fake_fitness.dart';

Widget _app(FakeAuthRepository auth) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(auth),
    financeRepositoryProvider.overrideWithValue(
      FixtureFinanceRepository(emptyMonth),
    ),
    fitnessRepositoryProvider.overrideWithValue(
      FakeFitnessRepository(FitnessLog.empty),
    ),
    fitnessStoreProvider.overrideWithValue(MemoryFitnessStore()),
    fitnessUserIdProvider.overrideWithValue('test-user'),
    fakeCatalogOverride,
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

    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('menu opens the sidebar with just the gear for settings', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Settings'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('alex.morgan@example.com'), findsNothing);
    expect(find.text('MODULES'), findsOneWidget);
    expect(find.text('Vault'), findsOneWidget);

    // Coming soon rows don't respond.
    await tester.tap(find.text('Vault'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Settings'), findsOneWidget);
  });

  testWidgets('tapping Fitness in the sidebar goes there', (tester) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fitness'));
    await tester.pumpAndSettle();

    final router = GoRouter.of(tester.element(find.byType(FitnessShell)));
    expect(router.state.matchedLocation, Routes.fitness);
    expect(find.byTooltip('Settings'), findsNothing);
    // The button keeps its own name next to the title and date.
    expect(find.bySemanticsLabel('Menu'), findsOneWidget);
  });

  testWidgets('Settings opens from Fitness, and sign out works there', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fitness'));
    await tester.pumpAndSettle();
    expect(find.byType(FitnessShell), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Sign out'), findsOneWidget);
    // It keeps Fitness's theme, not Finance's night blue.
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).colorScheme.outline,
      AppTheme.fitness().colorScheme.outline,
    );

    await tester.ensureVisible(find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('sign out calls the repository', (tester) async {
    final auth = FakeAuthRepository(signedIn: true);
    await tester.pumpWidget(_app(auth));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(auth.signedIn, isFalse);
  });

  Future<ProviderContainer> openOverEdits(
    WidgetTester tester,
    FakeAuthRepository auth, {
    bool saving = false,
  }) async {
    await tester.pumpWidget(_app(auth));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Budget'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(FinanceShell)),
    );
    container.read(budgetChangesProvider.notifier).report(2, saving: saving);
    // Budget has no menu button, so it's the swipe there.
    await tester.dragFrom(const Offset(100, 300), const Offset(200, 0));
    await tester.pumpAndSettle();
    return container;
  }

  for (final target in ['Fitness', 'Settings']) {
    Finder tapTarget() =>
        target == 'Settings' ? find.byTooltip(target) : find.text(target);

    testWidgets('$target asks before dropping budget edits', (tester) async {
      final auth = FakeAuthRepository(signedIn: true);
      await openOverEdits(tester, auth);

      await tester.tap(tapTarget());
      await tester.pumpAndSettle();
      expect(find.text('Discard 2 changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(auth.signedIn, isTrue);
      expect(find.byType(FinanceShell), findsOneWidget);

      // The sidebar is still open.
      await tester.tap(tapTarget());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      if (target == 'Fitness') {
        expect(find.byType(FinanceShell), findsNothing);
      } else {
        expect(find.text('Wallet payments'), findsOneWidget);
      }
      expect(auth.signedIn, isTrue);
    });

    testWidgets('$target waits while the budget saves', (tester) async {
      final auth = FakeAuthRepository(signedIn: true);
      await openOverEdits(tester, auth, saving: true);

      await tester.tap(tapTarget());
      await tester.pumpAndSettle();
      expect(find.textContaining('Still saving the budget'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsNothing);
      expect(find.byType(FinanceShell), findsOneWidget);
      expect(auth.signedIn, isTrue);
    });
  }

  testWidgets('scrim and system back close the sidebar', (tester) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(780, 300));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Settings'), findsNothing);

    // On a tab that otherwise sends back to Home.
    await tester.tap(find.byTooltip('Split'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Settings'), findsNothing);
    expect(find.text('Split a bill'), findsOneWidget);
  });

  testWidgets('system back on Home is not intercepted, so the app exits', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();

    expect(await tester.binding.handlePopRoute(), isFalse);
    expect(find.byTooltip('Settings'), findsNothing);
  });

  testWidgets('system back on Activities is not intercepted', (tester) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fitness'));
    await tester.pumpAndSettle();
    expect(find.byType(FitnessShell), findsOneWidget);

    expect(await tester.binding.handlePopRoute(), isFalse);
    expect(find.byTooltip('Settings'), findsNothing);
  });

  testWidgets('system back on another tab goes to the first tab', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Split'));
    await tester.pumpAndSettle();

    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('No budget yet'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isFalse);
  });

  testWidgets('a rightward swipe from mid-screen opens the sidebar', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(300, 300), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Settings'), findsOneWidget);
  });

  testWidgets('a swipe inside the system gesture inset does nothing', (
    tester,
  ) async {
    tester.view.systemGestureInsets = const FakeViewPadding(left: 48 * 3);
    addTearDown(tester.view.resetSystemGestureInsets);
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(20, 300), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Settings'), findsNothing);
  });

  testWidgets('a leftward swipe does not open the sidebar', (tester) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(500, 300), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Settings'), findsNothing);
  });

  testWidgets('a slow swipe left over the panel or scrim closes the sidebar', (
    tester,
  ) async {
    await tester.pumpWidget(_app(FakeAuthRepository(signedIn: true)));
    await tester.pumpAndSettle();

    for (final start in const [Offset(300, 300), Offset(760, 300)]) {
      await tester.dragFrom(const Offset(300, 300), const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Settings'), findsOneWidget);

      final gesture = await tester.startGesture(start);
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Settings'), findsNothing);
      expect(find.text('No budget yet'), findsOneWidget);
    }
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
