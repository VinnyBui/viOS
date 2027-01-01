import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/core/theme/motion.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/auth/domain/auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/wallet_sync.dart';
import 'package:vi_os/features/finance/domain/wallet_status.dart';
import 'package:vi_os/features/settings/data/app_info.dart';
import 'package:vi_os/features/settings/presentation/settings_screen.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';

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

Future<void> _pump(
  WidgetTester tester,
  FakeAuthRepository auth, {
  List<Uri>? opened,
  bool canOpen = true,
  FixtureFinanceRepository? finance,
  Size size = const Size(390, 1400),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final List<Override> overrides = [
    authRepositoryProvider.overrideWithValue(auth),
    financeRepositoryProvider.overrideWithValue(
      finance ?? FixtureFinanceRepository(demoMonth),
    ),
    todayProvider.overrideWithValue(fixtureToday),
    walletAccessChannelProvider.overrideWithValue(_Access()),
    walletStatusStoreProvider.overrideWithValue(_Store()),
    appVersionProvider.overrideWith((ref) async => '1.0.0 (build 142)'),
    openUrlProvider.overrideWithValue((uri) async {
      opened?.add(uri);
      return canOpen;
    }),
  ];
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(theme: AppTheme.night(), home: const SettingsScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

FakeAuthRepository _auth({String? nickname}) =>
    FakeAuthRepository(signedIn: true)..nickname = nickname;

void main() {
  group('repeating entries row', () {
    testWidgets('says None with nothing repeating', (tester) async {
      await _pump(tester, _auth());
      expect(find.text('Repeating entries'), findsOneWidget);
      expect(find.text('None'), findsOneWidget);
    });

    testWidgets('counts them', (tester) async {
      final repository = FixtureFinanceRepository(demoMonth);
      for (final id in ['t1', 't2', 't3']) {
        await repository.startRepeating(id);
      }
      await _pump(tester, _auth(), finance: repository);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('stays, without a count, when finance fails to load', (
      tester,
    ) async {
      await _pump(
        tester,
        _auth(),
        finance: FixtureFinanceRepository(demoMonth, failWith: 'offline'),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Repeating entries'), findsOneWidget);
      expect(find.text('None'), findsNothing);
    });

    testWidgets('fits at 320dp and 200% text', (tester) async {
      await _pump(tester, _auth(), size: const Size(320, 1600), textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('None'), findsOneWidget);
    });
  });

  group('profile card', () {
    testWidgets('shows the nickname, email and initial', (tester) async {
      await _pump(tester, _auth(nickname: 'anna'));
      expect(find.text('anna'), findsOneWidget);
      expect(find.text('alex.morgan@example.com'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('no nickname: a hint, and the email initial', (tester) async {
      await _pump(tester, _auth());
      expect(find.text('Add a nickname'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('saving in the sheet updates the card', (tester) async {
      final auth = _auth();
      await _pump(tester, auth);
      await tester.tap(find.text('Add a nickname'));
      await tester.pumpAndSettle();
      expect(find.text('Nickname'), findsWidgets);
      await tester.enterText(find.byType(TextField), '  Anna  ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(auth.nickname, 'Anna');
      expect(find.text('Anna'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
    });

    testWidgets('a blank save clears the nickname', (tester) async {
      final auth = _auth(nickname: 'Anna');
      await _pump(tester, auth);
      await tester.tap(find.text('Anna'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(auth.nickname, isNull);
      expect(find.text('Add a nickname'), findsOneWidget);
    });

    testWidgets('a failed save shows the error and keeps the sheet', (
      tester,
    ) async {
      final auth = _auth()
        ..saveFailWith = 'No connection. Check your internet and try again.';
      await _pump(tester, auth);
      await tester.tap(find.text('Add a nickname'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Anna');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text('No connection. Check your internet and try again.'),
        findsOneWidget,
      );
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Anna'), findsOneWidget);
    });

    testWidgets('Cancel closes without saving', (tester) async {
      final auth = _auth();
      await _pump(tester, auth);
      await tester.tap(find.text('Add a nickname'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Anna');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(auth.nickname, isNull);
      expect(find.text('Save'), findsNothing);
    });
  });

  group('open on', () {
    testWidgets('expands, picking Fitness saves and folds', (tester) async {
      final auth = _auth();
      await _pump(tester, auth);
      expect(find.text('Finance'), findsOneWidget);
      await tester.tap(find.text('Open on'));
      await tester.pumpAndSettle();
      expect(find.text('Fitness'), findsOneWidget);
      await tester.tap(find.text('Fitness'));
      await tester.pump(Motion.picked);
      await tester.pumpAndSettle();
      expect(auth.home, HomeModule.fitness);
      // Folded: the value line reads Fitness once, no radio row.
      expect(find.text('Fitness'), findsOneWidget);
      expect(
        tester.getSize(find.bySemanticsLabel('Open on, Fitness')).height,
        lessThan(80),
      );
    });

    testWidgets('a failed save puts the value back and says so', (
      tester,
    ) async {
      final auth = _auth()..saveFailWith = 'x';
      await _pump(tester, auth);
      await tester.tap(find.text('Open on'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fitness'));
      await tester.pump(Motion.picked);
      await tester.pumpAndSettle();
      expect(auth.home, HomeModule.finance);
      expect(find.text("Couldn't save. Try again."), findsOneWidget);
      expect(find.bySemanticsLabel('Open on, Finance'), findsOneWidget);
    });
  });

  group('about and account', () {
    testWidgets('shows the version and opens the releases page', (
      tester,
    ) async {
      final opened = <Uri>[];
      await _pump(tester, _auth(), opened: opened);
      expect(find.text('1.0.0 (build 142)'), findsOneWidget);
      await tester.ensureVisible(find.text('Check for updates'));
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse(releasesUrl)]);
    });

    testWidgets('no browser: says so', (tester) async {
      await _pump(tester, _auth(), canOpen: false);
      await tester.ensureVisible(find.text('Check for updates'));
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't open the browser."), findsOneWidget);
    });

    testWidgets('Sign out is the last row', (tester) async {
      await _pump(tester, _auth());
      final signOut = tester.getTopLeft(find.text('Sign out')).dy;
      for (final label in [
        'Check for updates',
        'Version',
        'How it works',
        'Open on',
        'Add a nickname',
      ]) {
        expect(tester.getTopLeft(find.text(label)).dy, lessThan(signOut));
      }
    });
  });

  testWidgets('signing out puts Analytics back to its start', (tester) async {
    await _pump(tester, _auth());
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsScreen)),
    );
    container.listen(analyticsViewProvider, (_, _) {});
    container.listen(analyticsMonthProvider, (_, _) {});
    container.read(analyticsViewProvider.notifier).period(6);
    container.read(analyticsMonthProvider.notifier).show(DateTime(2026, 5));

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(container.read(analyticsViewProvider).months, 1);
    expect(container.read(analyticsMonthProvider), DateTime(2026, 10));
  });

  testWidgets('worst case: no nickname, long email, 320dp, 200% text', (
    tester,
  ) async {
    final auth = _auth()
      ..email = 'a.very.long.address.that.never.ends.${'x' * 40}@example.com';
    await _pump(tester, auth, size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('Add a nickname'), findsOneWidget);
    await tester.tap(find.text('Add a nickname'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
