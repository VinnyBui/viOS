import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/finance/presentation/finance_home_screen.dart';

abstract final class Routes {
  static const finance = '/finance';
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: Routes.finance,
    routes: [
      GoRoute(
        path: Routes.finance,
        builder: (context, state) => const FinanceHomeScreen(),
      ),
    ],
  );
});
