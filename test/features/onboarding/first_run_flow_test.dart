import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vi_os/core/router/app_router.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/auth/domain/auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/finance_repository.dart';
import 'package:vi_os/features/onboarding/data/onboarding_providers.dart';
import 'package:vi_os/features/onboarding/presentation/income_screen.dart';
import 'package:vi_os/features/onboarding/presentation/split_choice_screen.dart';
import 'package:vi_os/features/onboarding/presentation/starter_budget_screen.dart';
import 'package:vi_os/features/onboarding/presentation/tour.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';

/// A new account: no categories, nothing logged.
final _empty = FinanceMonth(
  month: DateTime(2026, 10),
  categories: const [],
  transactions: const [],
);

/// Stands in for the user's own data during the tour: any call is a bug.
class _Untouched implements FinanceRepository {
  int calls = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls++;
    throw StateError('The tour reached the real repository.');
  }
}

({FakeAuthRepository auth, FixtureFinanceRepository finance, GoRouter router})
_ctx = _ctxFor(FirstRun.pending);

({FakeAuthRepository auth, FixtureFinanceRepository finance, GoRouter router})
_ctxFor(FirstRun first) {
  final auth = FakeAuthRepository(signedIn: true)..first = first;
  final finance = FixtureFinanceRepository(_empty);
  final router = GoRouter(
    initialLocation: Routes.welcome,
    routes: [
      GoRoute(
        path: Routes.welcome,
        builder: (_, _) =>
            Theme(data: AppTheme.night(), child: const IncomeScreen()),
        routes: [
          GoRoute(
            path: 'split',
            builder: (_, _) =>
                Theme(data: AppTheme.night(), child: const SplitChoiceScreen()),
          ),
          GoRoute(
            path: 'budget',
            builder: (_, _) => Theme(
              data: AppTheme.night(),
              child: const StarterBudgetScreen(),
            ),
          ),
          GoRoute(
            path: 'tour',
            builder: (_, _) =>
                Theme(data: AppTheme.night(), child: const TourScreen()),
          ),
        ],
      ),
      GoRoute(
        path: Routes.finance,
        builder: (_, _) => const Scaffold(body: Text('Real finance home')),
      ),
    ],
  );
  return (auth: auth, finance: finance, router: router);
}

Future<void> _pump(
  WidgetTester tester, {
  FirstRun first = FirstRun.pending,
  FinanceRepository? root,
  String? at,
}) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  _ctx = _ctxFor(first);
  if (at != null) _ctx.router.go(at);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(_ctx.auth),
        financeRepositoryProvider.overrideWithValue(root ?? _ctx.finance),
        todayProvider.overrideWithValue(fixtureToday),
      ],
      child: MaterialApp.router(
        theme: AppTheme.night(),
        routerConfig: _ctx.router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

IconButton _button(WidgetTester tester, String tooltip) => tester.widget(
  find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)),
);

Finder get _primary => find.byType(FilledButton);

bool _enabled(WidgetTester tester, Finder f) =>
    tester.widget<FilledButton>(f).onPressed != null;

Future<void> _toSplit(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField), '4200');
  await tester.pumpAndSettle();
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

Future<void> _toBudget(WidgetTester tester, {String? pick}) async {
  await _toSplit(tester);
  if (pick != null) {
    await tester.tap(find.text(pick));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('Use this split'));
  await tester.pumpAndSettle();
}

void main() {
  group('income', () {
    testWidgets('Next waits for an amount', (tester) async {
      await _pump(tester);
      expect(find.text('What comes in each month?'), findsOneWidget);
      expect(_enabled(tester, _primary), isFalse);
      await tester.enterText(find.byType(TextField), '4200');
      await tester.pumpAndSettle();
      expect(find.text('4,200'), findsOneWidget);
      expect(_enabled(tester, _primary), isTrue);
      // The field's enter-at-the-end window closes.
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('Skip for now sets budgetDone and starts the tour', (
      tester,
    ) async {
      await _pump(tester);
      await tester.tap(find.text('Skip for now'));
      await tester.pumpAndSettle();
      expect(_ctx.auth.first, FirstRun.budgetDone);
      expect(_ctx.finance.savedEdits, isNull);
      expect(find.text('Sample data'), findsOneWidget);
    });
  });

  group('split and starter budget', () {
    testWidgets('picking a split changes the amounts', (tester) async {
      await _pump(tester);
      await _toBudget(tester);
      expect(find.text('Your starter budget'), findsOneWidget);
      // 50 / 30 / 20 of $4,200.
      expect(find.text('\$2,100.00'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('70 / 20 / 10'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this split'));
      await tester.pumpAndSettle();
      // Bills 40% = $1,680, Debt 10% = $420.
      expect(find.text('\$1,680.00'), findsOneWidget);
      expect(find.text('\$420.00'), findsOneWidget);
      expect(find.text('40%'), findsOneWidget);
    });

    testWidgets('the steppers stop at 0 and 100', (tester) async {
      await _pump(tester);
      await _toBudget(tester);
      // Debt starts at 0: nothing to take away.
      expect(_button(tester, 'Less Debt').onPressed, isNull);
      // Savings 20 climbs in 5s and stops at 100.
      for (var i = 0; i < 16; i++) {
        await tester.tap(find.byTooltip('More Savings'));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      expect(_button(tester, 'More Savings').onPressed, isNull);
    });

    testWidgets('over 100% reads Over-planned and blocks the save', (
      tester,
    ) async {
      await _pump(tester);
      await _toBudget(tester);
      expect(find.text('Left to assign'), findsOneWidget);
      expect(_enabled(tester, _primary), isTrue);
      await tester.tap(find.byTooltip('More Savings'));
      await tester.pumpAndSettle();
      expect(find.text('Over-planned'), findsOneWidget);
      expect(find.text('Left to assign'), findsNothing);
      expect(_enabled(tester, _primary), isFalse);
      expect(_ctx.finance.savedEdits, isNull);
    });

    testWidgets('under 100% still saves, with the rest left to assign', (
      tester,
    ) async {
      await _pump(tester);
      await _toBudget(tester);
      await tester.tap(find.byTooltip('Less Savings'));
      await tester.pumpAndSettle();
      expect(find.text('Left to assign'), findsOneWidget);
      expect(find.text('\$210.00'), findsWidgets);
      expect(_enabled(tester, _primary), isTrue);
    });

    testWidgets('Use this budget saves one category per group', (tester) async {
      await _pump(tester);
      await _toBudget(tester);
      await tester.tap(find.text('Use this budget'));
      await tester.pumpAndSettle();
      final saved = {
        for (final e in _ctx.finance.savedEdits!)
          e.category.name: e.category.amountCents,
      };
      expect(saved, {
        'Income': 420000,
        'Bills': 210000,
        'Expenses': 126000,
        'Savings': 84000,
      });
      expect(_ctx.auth.first, FirstRun.budgetDone);
      expect(find.text('Sample data'), findsOneWidget);
    });

    testWidgets('a failed save says so and stays put', (tester) async {
      await _pump(tester);
      _ctx.finance.saveFailsWith = 'The server said no.';
      await _toBudget(tester);
      await tester.tap(find.text('Use this budget'));
      await tester.pumpAndSettle();
      expect(find.text('The server said no.'), findsOneWidget);
      expect(find.text('Your starter budget'), findsOneWidget);
      expect(_ctx.auth.first, FirstRun.pending);
    });

    testWidgets('Skip saves the income only', (tester) async {
      await _pump(tester);
      await _toBudget(tester);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      final saved = _ctx.finance.savedEdits!;
      expect(saved.map((e) => e.category.name), ['Income']);
      expect(saved.single.category.amountCents, 420000);
      expect(_ctx.auth.first, FirstRun.budgetDone);
    });

    testWidgets("I'll set my own saves the income only", (tester) async {
      await _pump(tester);
      await _toSplit(tester);
      await tester.tap(find.text("I'll set my own"));
      await tester.pumpAndSettle();
      expect(_ctx.finance.savedEdits!.map((e) => e.category.name), ['Income']);
      expect(_ctx.auth.first, FirstRun.budgetDone);
    });

    testWidgets('typing a share sets it', (tester) async {
      await _pump(tester);
      await _toBudget(tester);
      await tester.tap(find.text('0%'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '12');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('12%'), findsOneWidget);
    });

    testWidgets('a flag that fails to save still lets the flow finish', (
      tester,
    ) async {
      await _pump(tester);
      _ctx.auth.saveFailWith = "Couldn't save. Try again.";
      await tester.tap(find.text('Skip for now'));
      await tester.pumpAndSettle();
      expect(find.text('Sample data'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(
        container.read(onboardingDraftProvider).reached,
        FirstRun.budgetDone,
      );
    });
  });

  group('tour', () {
    Future<void> openTour(
      WidgetTester tester, {
      FirstRun first = FirstRun.budgetDone,
      FinanceRepository? root,
    }) => _pump(tester, first: first, root: root, at: Routes.welcomeTour);

    testWidgets('steps forward and back through six stops', (tester) async {
      await openTour(tester);
      expect(find.text('1 of 6'), findsOneWidget);
      expect(find.text('Back'), findsNothing);
      expect(find.text('Sample data'), findsOneWidget);
      for (var i = 2; i <= 6; i++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        expect(find.text('$i of 6'), findsOneWidget);
      }
      expect(find.text('Next'), findsNothing);
      expect(find.text('Done'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('5 of 6'), findsOneWidget);
    });

    testWidgets('End tour sets done and lands on Home', (tester) async {
      await openTour(tester);
      await tester.tap(find.text('End tour'));
      await tester.pumpAndSettle();
      expect(_ctx.auth.first, FirstRun.done);
      expect(find.text('Real finance home'), findsOneWidget);
    });

    testWidgets('Done on the last stop sets done too', (tester) async {
      await openTour(tester);
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(_ctx.auth.first, FirstRun.done);
      expect(find.text('Real finance home'), findsOneWidget);
    });

    testWidgets('a replay leaves the flag as it was', (tester) async {
      await openTour(tester, first: FirstRun.done);
      await tester.tap(find.text('End tour'));
      await tester.pumpAndSettle();
      expect(_ctx.auth.first, FirstRun.done);
      expect(find.text('Real finance home'), findsOneWidget);
    });

    testWidgets('taps on the app behind are absorbed', (tester) async {
      await openTour(tester);
      await tester.tap(find.byTooltip('Add transaction'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('1 of 6'), findsOneWidget);
      expect(find.text('Real finance home'), findsNothing);
      await tester.tap(find.byTooltip('Budget'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('1 of 6'), findsOneWidget);
    });

    testWidgets('shows sample entries and never touches the real data', (
      tester,
    ) async {
      final real = _Untouched();
      await openTour(tester, root: real);
      expect(find.text('Corner Bistro'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      expect(real.calls, 0);
    });

    testWidgets('pauses the wallet sync while it is open', (tester) async {
      await openTour(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(container.read(tourActiveProvider), isTrue);
      await tester.tap(find.text('End tour'));
      await tester.pumpAndSettle();
      expect(container.read(tourActiveProvider), isFalse);
    });
  });

  testWidgets('firstRunProvider follows the saved step', (tester) async {
    await _pump(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    expect(container.read(firstRunProvider), FirstRun.pending);
    await container.read(firstRunProvider.notifier).save(FirstRun.done);
    expect(container.read(firstRunProvider), FirstRun.done);
  });
}
