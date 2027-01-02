import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/data/wallet_sync.dart';
import 'package:vi_os/features/finance/domain/wallet_import.dart';
import 'package:vi_os/features/finance/domain/wallet_payment.dart';
import 'package:vi_os/features/finance/domain/wallet_status.dart';
import 'package:vi_os/features/finance/presentation/entry_sheet.dart';
import 'package:vi_os/features/finance/presentation/finance_home_screen.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/settings/data/app_info.dart';
import 'package:vi_os/features/settings/presentation/settings_screen.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';

class _Access implements WalletAccess {
  _Access({this.on = false, this.error});

  bool on;
  final Object? error;
  int opened = 0;

  @override
  Future<bool> hasAccess() async {
    if (error != null) throw error!;
    return on;
  }

  @override
  Future<void> openAccessSettings() async => opened++;
}

class _Store implements WalletStatusStore {
  _Store([this.status = const WalletStatus()]);

  WalletStatus status;

  @override
  Future<WalletStatus> read() async => status;

  @override
  Future<void> save(WalletStatus s) async => status = s;
}

List<Override> _overrides(_Access access, _Store store) => [
  walletAccessChannelProvider.overrideWithValue(access),
  walletStatusStoreProvider.overrideWithValue(store),
  todayProvider.overrideWithValue(fixtureToday),
  authRepositoryProvider.overrideWithValue(FakeAuthRepository(signedIn: true)),
  appVersionProvider.overrideWith((ref) async => '1.0.0 (build 1)'),
];

Future<void> _pumpSettings(
  WidgetTester tester,
  _Access access, [
  _Store? store,
]) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(access, store ?? _Store()),
      child: MaterialApp(theme: AppTheme.night(), home: const SettingsScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<ProviderContainer> _pumpHome(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ..._overrides(_Access(), _Store()),
        financeRepositoryProvider.overrideWithValue(
          FixtureFinanceRepository(walletMonth),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.night(),
        home: const FinanceHomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(FinanceHomeScreen)),
  );
}

void main() {
  group('settings', () {
    testWidgets('off: a How it works link, no inline privacy, no status', (
      tester,
    ) async {
      await _pumpSettings(tester, _Access());
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Wallet payments'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('How it works'), findsOneWidget);
      expect(find.text('PRIVACY'), findsNothing);
      expect(find.text('Reads'), findsNothing);
      expect(find.textContaining('Wallets counted'), findsNothing);
    });

    testWidgets('off: the row explains first, then opens Android', (
      tester,
    ) async {
      final access = _Access();
      await _pumpSettings(tester, access);
      await tester.tap(find.text('Wallet payments'));
      await tester.pumpAndSettle();
      expect(access.opened, 0);
      expect(find.text('Reads'), findsOneWidget);
      expect(find.text('Ignores'), findsOneWidget);
      expect(find.text('Sends'), findsOneWidget);
      expect(find.textContaining('Android will say'), findsOneWidget);
      await tester.tap(find.text('Open Android settings'));
      await tester.pumpAndSettle();
      expect(access.opened, 1);
      expect(find.text('Reads'), findsNothing);
    });

    testWidgets('on: the row goes straight to Android', (tester) async {
      final access = _Access(on: true);
      await _pumpSettings(tester, access);
      await tester.tap(find.text('Wallet payments'));
      await tester.pumpAndSettle();
      expect(access.opened, 1);
      expect(find.text('Reads'), findsNothing);
    });

    testWidgets('How it works ends in Done when access is on', (tester) async {
      final access = _Access(on: true);
      await _pumpSettings(tester, access);
      await tester.tap(find.text('How it works'));
      await tester.pumpAndSettle();
      expect(find.text('Reads'), findsOneWidget);
      expect(find.text('Open Android settings'), findsNothing);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Reads'), findsNothing);
      expect(access.opened, 0);
    });

    testWidgets('on: nothing yet', (tester) async {
      await _pumpSettings(tester, _Access(on: true));
      expect(find.text('On'), findsOneWidget);
      expect(
        find.text('Nothing yet. Your next wallet payment shows up here.'),
        findsOneWidget,
      );
      expect(find.textContaining('Android will say'), findsNothing);
      expect(
        find.textContaining('Google Wallet, Samsung Wallet'),
        findsOneWidget,
      );
    });

    testWidgets('on: added today', (tester) async {
      await _pumpSettings(
        tester,
        _Access(on: true),
        _Store(
          WalletStatus(
            lastAddedAt: DateTime(2026, 10, 24, 14, 14),
            todayDate: DateTime(2026, 10, 24),
            todayCount: 3,
          ),
        ),
      );
      expect(
        find.text('Added 3 payments today · last at 2:14 PM'),
        findsOneWidget,
      );
    });

    testWidgets('on: waiting for a budget links to Budget', (tester) async {
      await _pumpSettings(
        tester,
        _Access(on: true),
        _Store(const WalletStatus(waiting: 2, reason: WalletWaiting.noBudget)),
      );
      expect(
        find.text("2 payments waiting: set up October's budget to add them."),
        findsOneWidget,
      );
      expect(find.text('Set up budget'), findsOneWidget);
    });

    testWidgets('on: waiting offline', (tester) async {
      await _pumpSettings(
        tester,
        _Access(on: true),
        _Store(const WalletStatus(waiting: 2, reason: WalletWaiting.offline)),
      );
      expect(
        find.text(
          "2 payments waiting: they'll be added when you're back online.",
        ),
        findsOneWidget,
      );
      expect(find.text('Set up budget'), findsNothing);
    });

    testWidgets('not available: no switch, an error line', (tester) async {
      await _pumpSettings(
        tester,
        _Access(error: PlatformException(code: 'none')),
      );
      expect(find.text('Not available'), findsOneWidget);
      expect(
        find.text("Wallet payments aren't available on this phone."),
        findsOneWidget,
      );
      expect(find.text('How it works'), findsOneWidget);
    });
  });

  group('home', () {
    testWidgets('Show on the snackbar turns on the wallet filter', (
      tester,
    ) async {
      final container = await _pumpHome(tester);
      container
          .read(walletNoticeProvider.notifier)
          .tell(
            const WalletAdded(WalletImportResult(byWallet: {Wallet.google: 2})),
          );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Added 2 from Google Wallet'), findsOneWidget);
      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();
      expect(container.read(homeFilterProvider), const WalletFilter());
    });

    testWidgets('mixed wallets say so', (tester) async {
      final container = await _pumpHome(tester);
      container
          .read(walletNoticeProvider.notifier)
          .tell(
            const WalletAdded(
              WalletImportResult(
                byWallet: {Wallet.google: 1, Wallet.samsung: 1},
              ),
            ),
          );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Added 2 wallet payments'), findsOneWidget);
    });

    testWidgets('the filter lists only wallet entries, and clears', (
      tester,
    ) async {
      final container = await _pumpHome(tester);
      expect(find.text('Noodle Bar'), findsOneWidget);
      container.read(homeFilterProvider.notifier).choose(const WalletFilter());
      await tester.pumpAndSettle();
      expect(find.text('From wallet'), findsOneWidget);
      expect(find.text('Noodle Bar'), findsNothing);
      expect(find.text('Blue Bottle Coffee'), findsOneWidget);
      expect(find.text('Kiosk 14'), findsOneWidget);
      await tester.tap(find.text('From wallet'));
      await tester.pumpAndSettle();
      expect(container.read(homeFilterProvider), isNull);
      expect(find.text('Noodle Bar'), findsOneWidget);
    });

    testWidgets('a wallet row says where it came from; a guess says so', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pumpHome(tester);
      await tester.scrollUntilVisible(
        find.textContaining('Appliance'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .last,
      );
      expect(find.bySemanticsLabel(RegExp('From Google Wallet')), findsWidgets);
      expect(
        find.bySemanticsLabel(RegExp('From Samsung Wallet')),
        findsOneWidget,
      );
      expect(find.text('Guessed'), findsNothing); // inside a rich text
      expect(
        find.textContaining('Guessed · Misc', findRichText: true),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('settings moved to the sidebar', (tester) async {
      await _pumpHome(tester);
      expect(find.byTooltip('Settings'), findsNothing);
    });
  });

  group('entry', () {
    Future<void> pumpEntry(WidgetTester tester, String id) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ..._overrides(_Access(), _Store()),
            financeRepositoryProvider.overrideWithValue(
              FixtureFinanceRepository(walletMonth),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.night(),
            home: Scaffold(
              body: EntrySheet(
                transaction: walletMonth.transactions.firstWhere(
                  (t) => t.id == id,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a wallet entry says which wallet added it', (tester) async {
      await pumpEntry(tester, 'w1');
      expect(find.text('Added from Google Wallet'), findsOneWidget);
    });

    testWidgets('a typed entry has no such line', (tester) async {
      await pumpEntry(tester, 't16');
      expect(find.textContaining('Added from'), findsNothing);
    });
  });

  group('320dp wide at 200% text', () {
    Future<void> pumpNarrow(
      WidgetTester tester,
      Widget home, {
      _Access? access,
      _Store? store,
      List<Override> extra = const [],
    }) async {
      tester.view.physicalSize = const Size(320, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ..._overrides(access ?? _Access(), store ?? _Store()),
            ...extra,
          ],
          child: MaterialApp(
            theme: AppTheme.night(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: home,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('settings: off', (tester) async {
      await pumpNarrow(tester, const SettingsScreen());
      expect(find.text('Off'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('settings: on, long waiting line', (tester) async {
      await pumpNarrow(
        tester,
        const SettingsScreen(),
        access: _Access(on: true),
        store: _Store(
          const WalletStatus(waiting: 12, reason: WalletWaiting.noBudget),
        ),
      );
      expect(find.text('On'), findsOneWidget);
      expect(find.textContaining('payments waiting'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('settings: not available', (tester) async {
      await pumpNarrow(
        tester,
        const SettingsScreen(),
        access: _Access(error: PlatformException(code: 'none')),
      );
      expect(find.text('Not available'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('home: From wallet pill, and rows with the mark and Guessed', (
      tester,
    ) async {
      await pumpNarrow(
        tester,
        const FinanceHomeScreen(),
        extra: [
          financeRepositoryProvider.overrideWithValue(
            FixtureFinanceRepository(walletMonth),
          ),
        ],
      );
      expect(tester.takeException(), isNull);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(FinanceHomeScreen)),
      );
      container.read(homeFilterProvider.notifier).choose(const WalletFilter());
      await tester.pumpAndSettle();
      expect(find.text('From wallet'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.textContaining('Guessed', findRichText: true),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .last,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
