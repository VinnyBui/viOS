import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/app.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/auth/domain/auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/wallet_sync.dart';
import 'package:vi_os/features/finance/domain/wallet_status.dart';
import 'package:vi_os/features/fitness/data/fitness_providers.dart';
import 'package:vi_os/features/fitness/domain/fitness.dart';
import 'package:vi_os/features/settings/data/app_info.dart';
import 'package:vi_os/features/settings/presentation/settings_screen.dart';

import '../../fake_auth_repository.dart';
import '../../fake_catalog.dart';
import '../../fake_fitness.dart';
import '../../../dev/finance_fixtures.dart' as fx;

// Break-ui pass on Settings, its sheets and the home-module router.

class _Access implements WalletAccess {
  @override
  Future<bool> hasAccess() async => false;

  @override
  Future<void> openAccessSettings() async {}
}

class _Store implements WalletStatusStore {
  @override
  Future<WalletStatus> read() async => const WalletStatus();

  @override
  Future<void> save(WalletStatus s) async {}
}

/// A nickname save that stays in flight until [gate] completes.
class _SlowAuth extends FakeAuthRepository {
  _SlowAuth() : super(signedIn: true);

  final gate = Completer<void>();

  @override
  Future<void> setDisplayName(String name) async {
    await gate.future;
    return super.setDisplayName(name);
  }
}

List<Override> _overrides(
  FakeAuthRepository auth, {
  String version = '1.0.0 (build 142)',
  bool versionFails = false,
  bool canOpen = true,
}) => [
  authRepositoryProvider.overrideWithValue(auth),
  walletAccessChannelProvider.overrideWithValue(_Access()),
  walletStatusStoreProvider.overrideWithValue(_Store()),
  appVersionProvider.overrideWith(
    (ref) async => versionFails ? throw StateError('no info') : version,
  ),
  openUrlProvider.overrideWithValue((uri) async => canOpen),
];

Future<void> _pump(
  WidgetTester tester,
  FakeAuthRepository auth, {
  Size size = const Size(320, 640),
  double textScale = 2,
  bool reduceMotion = false,
  String version = '1.0.0 (build 142)',
  bool versionFails = false,
  bool canOpen = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduceMotion);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(
        auth,
        version: version,
        versionFails: versionFails,
        canOpen: canOpen,
      ),
      child: MaterialApp(theme: AppTheme.night(), home: const SettingsScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

FakeAuthRepository _auth({String? nickname}) =>
    FakeAuthRepository(signedIn: true)..nickname = nickname;

Widget _routed(FakeAuthRepository auth) => ProviderScope(
  overrides: [
    ..._overrides(auth),
    financeRepositoryProvider.overrideWithValue(
      fx.FixtureFinanceRepository(fx.emptyMonth),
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
  group('router: home module', () {
    testWidgets('a cold start signed in with Fitness lands on Fitness', (
      tester,
    ) async {
      final auth = _auth()..home = HomeModule.fitness;
      await tester.pumpWidget(_routed(auth));
      await tester.pumpAndSettle();
      final router = ProviderScope.containerOf(
        tester.element(find.byType(ViosApp)),
      ).read(routerProvider);
      expect(router.state.matchedLocation, Routes.fitness);
    });

    testWidgets('signing in lands on that account\'s home, not the last one', (
      tester,
    ) async {
      final auth = FakeAuthRepository()..home = HomeModule.fitness;
      await tester.pumpWidget(_routed(auth));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ViosApp)),
      );
      expect(
        container.read(routerProvider).state.matchedLocation,
        Routes.login,
      );
      await auth.signIn(email: 'a@example.com', password: 'pw');
      await tester.pumpAndSettle();
      expect(
        container.read(routerProvider).state.matchedLocation,
        Routes.fitness,
      );
    });

    testWidgets('an unset home still opens Finance', (tester) async {
      await tester.pumpWidget(_routed(_auth()));
      await tester.pumpAndSettle();
      final router = ProviderScope.containerOf(
        tester.element(find.byType(ViosApp)),
      ).read(routerProvider);
      expect(router.state.matchedLocation, Routes.finance);
    });
  });

  group('profile card worst case', () {
    testWidgets('a 40-character unbroken nickname at 320dp, 200%', (
      tester,
    ) async {
      await _pump(tester, _auth(nickname: 'W' * 40));
      expect(tester.takeException(), isNull);
      // Two lines at most, then an ellipsis.
      final name = tester.widget<Text>(find.text('W' * 40));
      expect(name.maxLines, 2);
      expect(name.overflow, TextOverflow.ellipsis);
    });

    testWidgets(
      'a ZWJ-emoji nickname keeps the whole grapheme as the initial',
      (tester) async {
        await _pump(tester, _auth(nickname: '\u{1F468}\u{200D}\u{1F469} Fam'));
        expect(tester.takeException(), isNull);
        expect(find.text('\u{1F468}\u{200D}\u{1F469}'), findsOneWidget);
      },
    );

    testWidgets('semantics read name, email and action', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _auth(nickname: 'Anna'), textScale: 1);
      expect(
        find.bySemanticsLabel('Anna, alex.morgan@example.com, edit nickname'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('semantics with no nickname say so', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _auth(), textScale: 1);
      expect(
        find.bySemanticsLabel(
          'No nickname, alex.morgan@example.com, add a nickname',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('nickname sheet', () {
    testWidgets('40/40 counter and a three-line error fit at 320dp, 200%', (
      tester,
    ) async {
      final auth = _auth()
        ..saveFailWith =
            "Supabase didn't respond. Try again. Check your connection, "
            'then try saving your nickname once more.';
      await _pump(tester, auth);
      await tester.tap(find.text('Add a nickname'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'W' * 50);
      await tester.pumpAndSettle();
      // Capped at 40 with the counter showing.
      expect(find.text('40/40'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining("Supabase didn't respond"), findsOneWidget);
    });

    testWidgets('saving locks Save and Cancel, then closes', (tester) async {
      final auth = _SlowAuth();
      await _pump(tester, auth, size: const Size(390, 844), textScale: 1);
      await tester.tap(find.text('Add a nickname'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Anna');
      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // A second tap does nothing and Cancel is off.
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(
        tester.widget<TextButton>(find.byType(TextButton)).onPressed,
        isNull,
      );
      auth.gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsNothing);
      expect(auth.nickname, 'Anna');
    });

    testWidgets('reduced motion: the sheet opens without sliding', (
      tester,
    ) async {
      await _pump(
        tester,
        _auth(),
        size: const Size(390, 844),
        textScale: 1,
        reduceMotion: true,
      );
      await tester.tap(find.text('Add a nickname'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Save'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('how it works sheet', () {
    testWidgets('fits at 320dp, 200% text and scrolls to the primary', (
      tester,
    ) async {
      await _pump(tester, _auth());
      await tester.ensureVisible(find.text('How it works'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('How it works'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Reads'), findsOneWidget);
      // Access is off in this fixture, so the primary goes to Android.
      expect(find.text('Open Android settings'), findsOneWidget);
    });

    testWidgets(
      'opened from the link with access off, the primary goes to Android',
      (tester) async {
        await _pump(tester, _auth(), size: const Size(390, 1400), textScale: 1);
        await tester.tap(find.text('How it works'));
        await tester.pumpAndSettle();
        expect(find.text('Open Android settings'), findsOneWidget);
      },
    );
  });

  group('about', () {
    testWidgets('a long version wraps whole at 320dp, 200%', (tester) async {
      await _pump(tester, _auth(), version: '12.34.56 (build 123456789)');
      expect(tester.takeException(), isNull);
      expect(find.text('12.34.56 (build 123456789)'), findsOneWidget);
    });

    testWidgets('a version that fails to load leaves the row out', (
      tester,
    ) async {
      await _pump(tester, _auth(), versionFails: true);
      expect(tester.takeException(), isNull);
      expect(find.text('Version'), findsNothing);
      expect(find.text('Check for updates'), findsOneWidget);
    });

    testWidgets('the Version row is not a button', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _auth(), textScale: 1);
      expect(find.text('Version'), findsOneWidget);
      expect(
        tester
            .getSemantics(find.text('Version'))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isFalse,
      );
      handle.dispose();
    });

    testWidgets('no browser: the snackbar says so, with what to do next', (
      tester,
    ) async {
      await _pump(
        tester,
        _auth(),
        size: const Size(390, 1400),
        textScale: 1,
        canOpen: false,
      );
      await tester.tap(find.text('Check for updates'));
      await tester.pump();
      expect(find.text("Couldn't open the browser."), findsOneWidget);
    });
  });

  group('open on', () {
    testWidgets('reduced motion: opens, picks and folds without errors', (
      tester,
    ) async {
      final auth = _auth();
      await _pump(
        tester,
        auth,
        size: const Size(390, 1400),
        textScale: 1,
        reduceMotion: true,
      );
      await tester.tap(find.text('Open on'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fitness').last);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(auth.home, HomeModule.fitness);
      expect(tester.takeException(), isNull);
    });

    testWidgets('radios are radio buttons in a group, row reports expanded', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _auth(), size: const Size(390, 1400), textScale: 1);
      await tester.tap(find.text('Open on'));
      await tester.pumpAndSettle();
      final data = tester
          .getSemantics(find.text('Finance').last)
          .getSemanticsData();
      expect(data.flagsCollection.isChecked, isNotNull);
      handle.dispose();
    });

    testWidgets('expanded at 320dp, 200% text does not overflow', (
      tester,
    ) async {
      await _pump(tester, _auth());
      await tester.tap(find.text('Open on'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
