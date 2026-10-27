import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/supabase_auth_repository.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/finance/presentation/add_transaction_screen.dart';
import '../../features/finance/domain/finance_month.dart';
import '../../features/finance/presentation/budget_screen.dart';
import '../../features/finance/presentation/entry_screen.dart';
import '../../features/finance/presentation/finance_home_screen.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';

abstract final class Routes {
  static const login = '/login';
  static const finance = '/finance';
  static const addTransaction = '/finance/add';
  static const budget = '/finance/budget';

  /// Takes the [Transaction] as `extra`; pops with it when it's to be
  /// deleted.
  static const entry = '/finance/entry';
}

/// Signed out → login. Signed in on login → finance. Otherwise stay.
String? authRedirect({required bool isSignedIn, required String location}) {
  final onLogin = location == Routes.login;
  if (!isSignedIn) return onLogin ? null : Routes.login;
  if (onLogin) return Routes.finance;
  return null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  final refresh = _StreamListenable(auth.signedInChanges);
  ref.onDispose(refresh.dispose);

  // Shell screens use the app's indigo theme; screens that hold data switch
  // to the night theme. Login is a white sheet in the paper theme.
  final paper = AppTheme.paper();
  final night = AppTheme.night();

  final router = GoRouter(
    initialLocation: Routes.finance,
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(
      isSignedIn: auth.isSignedIn,
      location: state.matchedLocation,
    ),
    routes: [
      GoRoute(
        path: Routes.login,
        // Signing out should feel quicker than signing in.
        pageBuilder: (context, state) => _fadePage(
          state,
          Theme(data: paper, child: const LoginScreen()),
          Motion.fast,
        ),
      ),
      GoRoute(
        path: Routes.finance,
        pageBuilder: (context, state) => _fadePage(
          state,
          Theme(data: night, child: const FinanceHomeScreen()),
          Motion.medium,
        ),
        routes: [
          GoRoute(
            path: 'add',
            pageBuilder: (context, state) => _sheetPage(
              state,
              Theme(
                data: night,
                child: AddTransactionScreen(
                  initialCategoryId: state.uri.queryParameters['category'],
                ),
              ),
            ),
          ),
          GoRoute(
            path: 'entry',
            // The entry rides along in memory; without one (a cold deep
            // link) there's nothing to show, so it's Home.
            redirect: (context, state) =>
                state.extra is Transaction ? null : Routes.finance,
            pageBuilder: (context, state) => _fadePage(
              state,
              Theme(
                data: night,
                child: EntryScreen(transaction: state.extra! as Transaction),
              ),
              Motion.open,
              from: 0.4,
              scaleFrom: 0.96,
            ),
          ),
          GoRoute(
            path: 'budget',
            pageBuilder: (context, state) => _fadePage(
              state,
              Theme(data: night, child: const BudgetScreen()),
              Motion.medium,
            ),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

CustomTransitionPage<void> _fadePage(
  GoRouterState state,
  Widget child,
  Duration duration, {
  double from = 0,
  double scaleFrom = 0.98,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: duration,
    reverseTransitionDuration: Motion.fast,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(parent: animation, curve: Motion.easeOut);
      return FadeTransition(
        opacity: Tween(begin: from, end: 1.0).animate(curved),
        child: Motion.reduced(context)
            ? child
            : ScaleTransition(
                scale: Tween(begin: scaleFrom, end: 1.0).animate(curved),
                child: child,
              ),
      );
    },
  );
}

/// A full-screen sheet that rises from the bottom, where the + button was.
/// Reduced motion keeps only the fade.
CustomTransitionPage<void> _sheetPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: Motion.enter,
    reverseTransitionDuration: Motion.fast,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Motion.easeOut,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: curved,
        child: Motion.reduced(context)
            ? child
            : SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.08),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
      );
    },
  );
}

class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<Object?> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
