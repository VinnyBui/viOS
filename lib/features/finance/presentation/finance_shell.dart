import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/compact_nav.dart';
import '../../../core/widgets/module_sidebar.dart';

class FinanceShell extends StatelessWidget {
  const FinanceShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  void _go(int index) {
    if (index == shell.currentIndex) {
      // Tapping the open tab goes back to its start.
      shell.goBranch(index, initialLocation: true);
      return;
    }
    HapticFeedback.selectionClick();
    shell.goBranch(index);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Budget or Split goes Home before it leaves the app. The sidebar
      // opens from a swipe inside the screen, not from system back.
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        body: ModuleSidebarSwipe(module: AppModule.finance, child: shell),
        bottomNavigationBar: NavigationBarTheme(
          data: NavigationBarThemeData(
            iconTheme: WidgetStateProperty.resolveWith(
              (s) => IconThemeData(
                size: 28,
                color: s.contains(WidgetState.selected)
                    ? NightColors.azure
                    : AppColors.inkMuted,
              ),
            ),
          ),
          child: CompactNav(
            child: NavigationBar(
              height: 64,
              backgroundColor: NightColors.ground,
              selectedIndex: shell.currentIndex,
              onDestinationSelected: _go,
              indicatorColor: CompactNav.indicatorColor,
              indicatorShape: CompactNav.indicatorShape,
              overlayColor: const WidgetStatePropertyAll(Colors.transparent),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                  tooltip: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.pie_chart_outline_rounded),
                  selectedIcon: Icon(Icons.pie_chart_rounded),
                  label: 'Budget',
                  tooltip: 'Budget',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long),
                  label: 'Split',
                  tooltip: 'Split',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
