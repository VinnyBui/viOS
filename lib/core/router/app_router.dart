import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/supabase_auth_repository.dart';
import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/finance/presentation/add_transaction_screen.dart';
import '../../features/finance/domain/finance_month.dart';
import '../../features/finance/presentation/budget_screen.dart';
import '../../features/finance/presentation/entry_screen.dart';
import '../../features/finance/presentation/finance_home_screen.dart';
import '../../features/finance/presentation/finance_shell.dart';
import '../../features/fitness/presentation/activities_screen.dart';
import '../../features/fitness/presentation/activity_screen.dart';
import '../../features/fitness/presentation/exercises_screen.dart';
import '../../features/fitness/presentation/fitness_shell.dart';
import '../../features/fitness/presentation/match_screen.dart';
import '../../features/fitness/presentation/progress_screen.dart';
import '../../features/fitness/presentation/record_screen.dart';
import '../../features/fitness/presentation/workout_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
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
import '../widgets/module_sidebar.dart' show AppModule;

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

  /// App settings, over either module.
  static const settings = '/settings';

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

  /// Fitness's tabs: Activities and Progress. Record and the workout being
  /// logged open over them.
  static const fitness = '/fitness';
  static const fitnessProgress = '/fitness-progress';
  static const record = '/fitness/record';
  static const workout = '/fitness/workout';
  static String activity(String id) => '/fitness/activity/$id';

  /// Matching the user's exercises to the library, and the list of every
  /// exercise. Pushed over the tabs.
  static const fitnessMatch = '/fitness/match';
  static const fitnessExercises = '/fitness/exercises';
}

/// Signed out → login. Signed in on login → [home], the module the user
/// chose to open on. Otherwise stay.
String? authRedirect({
  required bool isSignedIn,
  required String location,
  String home = Routes.finance,
}) {
  final onLogin = location == Routes.login;
  if (!isSignedIn) return onLogin ? null : Routes.login;
  if (onLogin) return home;
  return null;
}

/// The first route of a module.
String homeRoute(HomeModule m) => switch (m) {
  HomeModule.finance => Routes.finance,
  HomeModule.fitness => Routes.fitness,
};

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  final refresh = _StreamListenable(auth.signedInChanges);
  ref.onDispose(refresh.dispose);

  // Screens that hold data are night; fitness's are night with its red for
  // the live field. Login is plain black.
  final login = AppTheme.login();
  final night = AppTheme.night();
  final fitness = AppTheme.fitness();
  final root = GlobalKey<NavigatorState>();

  // A tab's own screen: no transition, the bar stays put.
  Page<void> tab(GoRouterState state, Widget child, {ThemeData? theme}) =>
      NoTransitionPage(
        key: state.pageKey,
        child: Theme(data: theme ?? night, child: child),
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
    initialLocation: homeRoute(auth.homeModule),
    refreshListenable: refresh,
    redirect: (context, state) => authRedirect(
      isSignedIn: auth.isSignedIn,
      location: state.matchedLocation,
      home: homeRoute(auth.homeModule),
    ),
    routes: [
      GoRoute(
        path: Routes.login,
        // Signing out should feel quicker than signing in.
        pageBuilder: (context, state) => _fadePage(
          state,
          Theme(data: login, child: const LoginScreen()),
          Motion.fast,
        ),
      ),
      GoRoute(
        path: Routes.settings,
        parentNavigatorKey: root,
        pageBuilder: (context, state) => _fadePage(
          state,
          Theme(
            // Opened from Fitness, it keeps Fitness's look.
            data: state.extra == AppModule.fitness ? fitness : night,
            child: const SettingsScreen(),
          ),
          Motion.open,
          from: 0.4,
          scaleFrom: 0.96,
        ),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, shell) => _fadePage(
          state,
          Theme(
            data: fitness,
            child: FitnessShell(shell: shell),
          ),
          Motion.medium,
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.fitness,
                pageBuilder: (context, state) =>
                    tab(state, const ActivitiesScreen(), theme: fitness),
                routes: [
                  GoRoute(
                    path: 'record',
                    parentNavigatorKey: root,
                    pageBuilder: (context, state) => _sheetPage(
                      state,
                      Theme(data: fitness, child: const RecordScreen()),
                    ),
                  ),
                  GoRoute(
                    path: 'workout',
                    parentNavigatorKey: root,
                    pageBuilder: (context, state) => _sheetPage(
                      state,
                      Theme(data: fitness, child: const WorkoutScreen()),
                    ),
                  ),
                  GoRoute(
                    path: 'match',
                    parentNavigatorKey: root,
                    pageBuilder: (context, state) => _fadePage(
                      state,
                      Theme(data: fitness, child: const MatchScreen()),
                      Motion.medium,
                    ),
                  ),
                  GoRoute(
                    path: 'exercises',
                    parentNavigatorKey: root,
                    pageBuilder: (context, state) => _fadePage(
                      state,
                      Theme(data: fitness, child: const ExercisesScreen()),
                      Motion.medium,
                    ),
                  ),
                  GoRoute(
                    path: 'activity/:id',
                    parentNavigatorKey: root,
                    pageBuilder: (context, state) => _fadePage(
                      state,
                      Theme(
                        data: fitness,
                        child: ActivityScreen(
                          workoutId: state.pathParameters['id']!,
                        ),
                      ),
                      Motion.medium,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.fitnessProgress,
                pageBuilder: (context, state) =>
                    tab(state, const ProgressScreen(), theme: fitness),
              ),
            ],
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
