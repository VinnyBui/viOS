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
import '../../features/finance/presentation/finance_shell.dart';
import '../../features/fitness/presentation/fitness_home_screen.dart';
import '../../features/fitness/presentation/workout_screen.dart';
import '../../features/split/presentation/group_bills_screen.dart';
import '../../features/split/presentation/group_new_screen.dart';
import '../../features/split/presentation/group_screen.dart';
import '../../features/split/presentation/split_assign_screen.dart';
import '../../features/split/presentation/split_even_result_screen.dart';
import '../../features/split/presentation/split_even_screen.dart';
import '../../features/split/presentation/split_items_screen.dart';
import '../../features/split/presentation/split_people_screen.dart';
import '../../features/split/presentation/split_result_screen.dart';
import '../../features/split/presentation/split_tab_screen.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';

abstract final class Routes {
  static const login = '/login';

  /// Finance's tabs: Home, Budget and Split.
  static const finance = '/finance';
  static const budget = '/budget';
  static const split = '/split';

  /// Takes an optional [EntryPrefill] as `extra`.
  static const addTransaction = '/finance/add';

  /// Takes the [Transaction] as `extra`; pops with it when it's to be
  /// deleted.
  static const entry = '/finance/entry';

  /// The steps of a split, over the tabs. They read and write the split in
  /// progress, so none takes `extra`.
  static const splitPeople = '/split/people';
  static const splitItems = '/split/items';
  static const splitAssign = '/split/assign';
  static const splitResult = '/split/result';
  static const splitEven = '/split/even';
  static const splitEvenResult = '/split/even/result';

  /// Groups of bills, over the tabs.
  static const splitGroupNew = '/split/group-new';
  static String splitGroup(String id) => '/split/group/$id';
  static String splitGroupBills(String id) => '/split/group/$id/bills';
  static String splitGroupEdit(String id) => '/split/group/$id/edit';

  /// Fitness: pick a day, then log it.
  static const fitness = '/fitness';
  static const workout = '/fitness/workout';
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
  // to the night theme. Login is full cobalt.
  final cobalt = AppTheme.cobalt();
  final night = AppTheme.night();
  final root = GlobalKey<NavigatorState>();

  // A tab's own screen: no transition, the bar stays put.
  Page<void> tab(GoRouterState state, Widget child) => NoTransitionPage(
    key: state.pageKey,
    child: Theme(data: night, child: child),
  );

  // A step of a split, full screen over the tabs.
  GoRoute step(String path, Widget child) => GoRoute(
    path: path,
    parentNavigatorKey: root,
    pageBuilder: (context, state) =>
        _fadePage(state, Theme(data: night, child: child), Motion.medium),
  );

  final router = GoRouter(
    navigatorKey: root,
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
          Theme(data: cobalt, child: const LoginScreen()),
          Motion.fast,
        ),
      ),
      // One screen, so no tabs: the module title switches back to Finance.
      GoRoute(
        path: Routes.fitness,
        pageBuilder: (context, state) => _fadePage(
          state,
          Theme(data: night, child: const FitnessHomeScreen()),
          Motion.medium,
        ),
        routes: [
          GoRoute(
            path: 'workout',
            pageBuilder: (context, state) => _sheetPage(
              state,
              Theme(data: night, child: const WorkoutScreen()),
            ),
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, shell) => _fadePage(
          state,
          Theme(
            data: night,
            child: FinanceShell(shell: shell),
          ),
          Motion.medium,
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.finance,
                pageBuilder: (context, state) =>
                    tab(state, const FinanceHomeScreen()),
                routes: [
                  GoRoute(
                    path: 'add',
                    parentNavigatorKey: root,
                    pageBuilder: (context, state) => _sheetPage(
                      state,
                      Theme(
                        data: night,
                        child: AddTransactionScreen(
                          initialCategoryId:
                              state.uri.queryParameters['category'],
                          prefill: state.extra is EntryPrefill
                              ? state.extra! as EntryPrefill
                              : null,
                        ),
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'entry',
                    parentNavigatorKey: root,
                    // The entry rides along in memory; without one (a cold
                    // deep link) there's nothing to show, so it's Home.
                    redirect: (context, state) =>
                        state.extra is Transaction ? null : Routes.finance,
                    pageBuilder: (context, state) => _fadePage(
                      state,
                      Theme(
                        data: night,
                        child: EntryScreen(
                          transaction: state.extra! as Transaction,
                        ),
                      ),
                      Motion.open,
                      from: 0.4,
                      scaleFrom: 0.96,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.budget,
                pageBuilder: (context, state) =>
                    tab(state, const BudgetScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.split,
                pageBuilder: (context, state) =>
                    tab(state, const SplitTabScreen()),
                routes: [
                  step('people', const SplitPeopleScreen()),
                  step('items', const SplitItemsScreen()),
                  step('assign', const SplitAssignScreen()),
                  step('result', const SplitResultScreen()),
                  step('even', const SplitEvenScreen()),
                  step('even/result', const SplitEvenResultScreen()),
                  step('group-new', const GroupNewScreen()),
                  GoRoute(
                    path: 'group/:id',
                    parentNavigatorKey: root,
                    pageBuilder: (context, state) => _fadePage(
                      state,
                      Theme(
                        data: night,
                        child: GroupScreen(
                          groupId: state.pathParameters['id']!,
                        ),
                      ),
                      Motion.medium,
                    ),
                    routes: [
                      GoRoute(
                        path: 'bills',
                        parentNavigatorKey: root,
                        pageBuilder: (context, state) => _fadePage(
                          state,
                          Theme(
                            data: night,
                            child: GroupBillsScreen(
                              groupId: state.pathParameters['id']!,
                            ),
                          ),
                          Motion.medium,
                        ),
                      ),
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: root,
                        pageBuilder: (context, state) => _fadePage(
                          state,
                          Theme(
                            data: night,
                            child: GroupEditScreen(
                              groupId: state.pathParameters['id']!,
                            ),
                          ),
                          Motion.medium,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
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
