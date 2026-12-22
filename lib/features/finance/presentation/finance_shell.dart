import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/compact_nav.dart';
import '../../../core/widgets/module_sidebar.dart';
import '../data/ask_providers.dart';
import '../data/finance_providers.dart';
import 'ask_chat.dart';

class FinanceShell extends StatelessWidget {
  const FinanceShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// Analytics' place among the tabs.
  static const _analytics = 2;

  void _go(BuildContext context, int index) {
    // Entries are written elsewhere, so the page is worked out afresh each
    // time it's opened.
    final container = ProviderScope.containerOf(context, listen: false);
    if (index == _analytics) {
      container
        ..invalidate(spendingHistoryProvider)
        ..invalidate(askAccessProvider);
    }
    if (index == shell.currentIndex) {
      // Tapping the open tab goes back to its start.
      if (index == _analytics && container.exists(askChatProvider)) {
        container.read(askChatProvider.notifier).close();
      }
      shell.goBranch(index, initialLocation: true);
      return;
    }
    HapticFeedback.selectionClick();
    shell.goBranch(index);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Any other tab goes Home before it leaves the app. The sidebar
      // opens from a swipe inside the screen, not from system back.
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        body: ModuleSidebarSwipe(module: AppModule.finance, child: shell),
        bottomNavigationBar: FinanceNavBar(
          selectedIndex: shell.currentIndex,
          onSelected: (index) => _go(context, index),
        ),
      ),
    );
  }
}

/// Finance's bottom bar. The first-run tour draws it too, with [budgetKey]
/// on the Budget tab and no taps.
class FinanceNavBar extends StatelessWidget {
  const FinanceNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.budgetKey,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Key? budgetKey;

  @override
  Widget build(BuildContext context) {
    return NavigationBarTheme(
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
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelected,
          indicatorColor: CompactNav.indicatorColor,
          indicatorShape: CompactNav.indicatorShape,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
              tooltip: 'Home',
            ),
            NavigationDestination(
              key: budgetKey,
              icon: const Icon(Icons.pie_chart_outline_rounded),
              selectedIcon: const Icon(Icons.pie_chart_rounded),
              label: 'Budget',
              tooltip: 'Budget',
            ),
            const NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart_rounded),
              label: 'Analytics',
              tooltip: 'Analytics',
            ),
            const NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Split',
              tooltip: 'Split',
            ),
          ],
        ),
      ),
    );
  }
}
