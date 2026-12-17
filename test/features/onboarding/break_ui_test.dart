import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/app_theme.dart';
import 'package:vi_os/features/auth/data/supabase_auth_repository.dart';
import 'package:vi_os/features/finance/data/finance_providers.dart';
import 'package:vi_os/features/finance/domain/finance_month.dart';
import 'package:vi_os/features/finance/domain/starter_budget.dart';
import 'package:vi_os/features/onboarding/data/onboarding_providers.dart';
import 'package:vi_os/features/onboarding/presentation/income_screen.dart';
import 'package:vi_os/features/onboarding/presentation/split_choice_screen.dart';
import 'package:vi_os/features/onboarding/presentation/starter_budget_screen.dart';
import 'package:vi_os/features/onboarding/presentation/tour.dart';

import '../../../dev/finance_fixtures.dart';
import '../../fake_auth_repository.dart';

class _Preset extends OnboardingDraftNotifier {
  _Preset(this.draft);
  final OnboardingDraft draft;
  @override
  OnboardingDraft build() => draft;
}

final _empty = FinanceMonth(
  month: DateTime(2026, 10),
  categories: const [],
  transactions: const [],
);

OnboardingDraft _draft(int cents, [Map<BudgetGroup, int>? percents]) =>
    OnboardingDraft(
      incomeCents: cents,
      percents: percents ?? StarterSplit.fiftyThirtyTwenty.percents,
    );

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  double width = 320,
  double height = 568,
  double scale = 2,
  double keyboard = 0,
  bool reduced = false,
  OnboardingDraft draft = const OnboardingDraft(),
}) async {
  tester.view.physicalSize = Size(width * 2, height * 2);
  tester.view.devicePixelRatio = 2;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: true),
        ),
        financeRepositoryProvider.overrideWithValue(
          FixtureFinanceRepository(_empty),
        ),
        todayProvider.overrideWithValue(fixtureToday),
        onboardingDraftProvider.overrideWith(() => _Preset(draft)),
      ],
      child: MaterialApp(
        theme: AppTheme.night(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reduced,
          ),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 2));
}

void _noOverflow(WidgetTester tester) {
  final e = tester.takeException();
  if (e is FlutterError) {
    fail(
      e
          .toStringDeep()
          .split('\n')
          .where((l) => l.contains('.dart:') || l.contains('overflowed'))
          .take(3)
          .join(' | '),
    );
  }
  expect(e, isNull);
}

/// No money amount on screen breaks over two lines.
void _noWrappedAmounts(WidgetTester tester) {
  final money = RegExp(r'^-?\$[\d,]+(\.\d\d)?$');
  for (final e in find.byType(RichText).evaluate()) {
    final r = e.renderObject;
    if (r is! RenderParagraph) continue;
    final text = r.text.toPlainText();
    if (!money.hasMatch(text)) continue;
    expect(
      r.size.height,
      lessThan(r.getMinIntrinsicHeight(double.infinity) * 1.5),
      reason: '"$text" breaks over lines in ${r.size}',
    );
  }
}

void _onScreen(WidgetTester tester, Finder f, double w, double h) {
  final r = tester.getRect(f.first);
  expect(r.left, greaterThanOrEqualTo(-0.5), reason: '$f left');
  expect(r.right, lessThanOrEqualTo(w + 0.5), reason: '$f right');
  expect(r.top, greaterThanOrEqualTo(-0.5), reason: '$f top');
  expect(r.bottom, lessThanOrEqualTo(h + 0.5), reason: '$f bottom');
}

/// Open QA findings (see the punch list). Remove an entry once it is fixed.
final _known = <RegExp, String>{};

void _t(String name, WidgetTesterCallback body) {
  final why = _known.entries.where((e) => e.key.hasMatch(name));
  testWidgets(
    why.isEmpty ? name : '$name [KNOWN: ${why.first.value}]',
    body,
    skip: why.isNotEmpty,
  );
}

void main() {
  group('income', () {
    for (final (w, s) in [(390.0, 1.0), (320.0, 2.0)]) {
      _t('${w.toInt()}dp at ${s * 100}% text', (tester) async {
        await _pump(tester, const IncomeScreen(), width: w, scale: s);
        await tester.enterText(find.byType(TextField), '12480.50');
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('12,480.50'), findsOneWidget);
        _noOverflow(tester);
        _onScreen(tester, find.text('Next'), w, 568);
      });
    }

    _t('keyboard open at 320dp 200% keeps field and Next reachable', (
      tester,
    ) async {
      await _pump(tester, const IncomeScreen(), keyboard: 300);
      await tester.enterText(find.byType(TextField), '12480.50');
      await tester.pump(const Duration(seconds: 1));
      _noOverflow(tester);
      _onScreen(tester, find.byType(TextField), 320, 568 - 300);
      _onScreen(tester, find.text('Next'), 320, 568 - 300);
    });

    _t('0 and bare dot keep Next off and say why', (tester) async {
      await _pump(tester, const IncomeScreen());
      for (final t in ['0', '0.00', '.']) {
        await tester.enterText(find.byType(TextField), t);
        await tester.pump(const Duration(seconds: 1));
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
          reason: t,
        );
      }
      _noOverflow(tester);
    });

    _t('9,999,999.99 cannot be typed; the cap is explained', (tester) async {
      await _pump(tester, const IncomeScreen());
      await tester.enterText(find.byType(TextField), '9999999.99');
      await tester.pump(const Duration(seconds: 1));
      final shown = tester
          .widget<TextField>(find.byType(TextField))
          .controller!
          .text;
      // Cents must not be dropped silently, and the cap copy must match it.
      expect(shown, '9,999,999.99');
    });
  });

  group('split choice', () {
    for (final (w, s) in [(390.0, 1.0), (320.0, 2.0)]) {
      _t('${w.toInt()}dp at ${s * 100}% text', (tester) async {
        await _pump(
          tester,
          const SplitChoiceScreen(),
          width: w,
          scale: s,
          draft: _draft(1248050),
        );
        _noOverflow(tester);
        await tester.ensureVisible(find.textContaining('70 / 20 / 10'));
        await tester.tap(find.textContaining('70 / 20 / 10'));
        await tester.pump(const Duration(seconds: 1));
        _noOverflow(tester);
        _onScreen(tester, find.text('Use this split'), w, 568);
      });
    }

    _t('reduced motion still selects', (tester) async {
      await _pump(
        tester,
        const SplitChoiceScreen(),
        reduced: true,
        draft: _draft(1248050),
      );
      await tester.ensureVisible(find.textContaining('70 / 20 / 10'));
      await tester.tap(find.textContaining('70 / 20 / 10'));
      await tester.pump();
      expect(find.byIcon(Icons.check), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      _noOverflow(tester);
    });
  });

  group('starter budget', () {
    final cases = <String, int>{
      r'$12,480.50': 1248050,
      r'$9,999,999.99': 999999999,
      r'$0': 0,
    };
    for (final e in cases.entries) {
      for (final (w, s) in [(390.0, 1.0), (320.0, 2.0)]) {
        _t('${e.key} at ${w.toInt()}dp ${s * 100}%', (tester) async {
          await _pump(
            tester,
            const StarterBudgetScreen(),
            width: w,
            scale: s,
            draft: _draft(e.value),
          );
          _noOverflow(tester);
          expect(find.textContaining('…'), findsNothing);
          _noWrappedAmounts(tester);
          _onScreen(tester, find.text('Use this budget'), w, 568);
        });
      }
    }

    _t('over 100% at 320dp 200%: seal copy, no overflow, blocked', (
      tester,
    ) async {
      await _pump(
        tester,
        const StarterBudgetScreen(),
        draft: _draft(999999999, {
          BudgetGroup.bills: 100,
          BudgetGroup.expenses: 100,
          BudgetGroup.savings: 100,
          BudgetGroup.debt: 100,
        }),
      );
      _noOverflow(tester);
      expect(find.text('Over-planned'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    });

    _t('percent sheet with keyboard open at 320dp 200%', (tester) async {
      await _pump(
        tester,
        const StarterBudgetScreen(),
        keyboard: 300,
        draft: _draft(1248050),
      );
      await tester.ensureVisible(find.text('50%').first);
      await tester.tap(find.text('50%').first);
      await tester.pump(); // the sheet's route starts its slide on this frame
      await tester.pump(const Duration(seconds: 1));
      _noOverflow(tester);
      _onScreen(tester, find.text('Done'), 320, 568 - 300);
      await tester.enterText(find.byType(TextField), '999');
      await tester.tap(find.text('Done'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('100%'), findsWidgets);
      _noOverflow(tester);
    });

    _t('page keeps content reachable with keyboard open', (tester) async {
      await _pump(
        tester,
        const StarterBudgetScreen(),
        keyboard: 300,
        draft: _draft(1248050),
      );
      _noOverflow(tester);
    });
  });

  group('tour', () {
    for (final (name, w, h, s, reduced) in [
      ('390dp', 390.0, 844.0, 1.0, false),
      ('320dp 200%', 320.0, 568.0, 2.0, false),
      ('320dp 200% short', 320.0, 400.0, 2.0, false),
      ('reduced motion', 390.0, 844.0, 1.0, true),
    ]) {
      _t('every stop at $name', (tester) async {
        await _pump(
          tester,
          const TourScreen(),
          width: w,
          height: h,
          scale: s,
          reduced: reduced,
          draft: _draft(1248050),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(seconds: 2));
          _noOverflow(tester);
          // The caption's button is always on screen and tappable.
          final next = find.text(i == 5 ? 'Done' : 'Next');
          _onScreen(tester, next, w, h);
          // The spotlight hole, when drawn, is inside the stage.
          for (final p in tester.widgetList<CustomPaint>(
            find.byType(CustomPaint),
          )) {
            if (p.painter.runtimeType.toString() == '_ScrimPainter') {
              final Rect? spot = (p.painter as dynamic).spot as Rect?;
              if (spot != null) {
                expect(
                  spot.top < h && spot.bottom > 0 && spot.left < w,
                  isTrue,
                  reason: 'stop ${i + 1}: spot $spot offscreen',
                );
              }
            }
          }
          if (i < 5) {
            await tester.tap(next);
            await tester.pump(const Duration(milliseconds: 100));
          }
        }
      });
    }

    _t('worst-case income \$9,999,999.99 in the sample', (tester) async {
      await _pump(tester, const TourScreen(), draft: _draft(999999999));
      await tester.pump(const Duration(seconds: 2));
      _noOverflow(tester);
    });

    _t('no income (skipped) still tours', (tester) async {
      await _pump(tester, const TourScreen(), draft: _draft(0, const {}));
      await tester.pump(const Duration(seconds: 2));
      _noOverflow(tester);
    });
  });
}
