import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';

/// Finance's tabs: Home, Budget and Split along the bottom. Each tab keeps
/// its place while another is open.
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
      // Back on Budget or Split goes Home before it leaves the app.
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: NightColors.rule)),
          ),
          child: NavigationBar(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _go,
            indicatorColor: NightColors.rule,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.donut_large),
                label: 'Budget',
              ),
              NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long),
                label: 'Split',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
