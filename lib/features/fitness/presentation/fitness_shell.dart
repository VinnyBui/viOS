import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/compact_nav.dart';
import '../../../core/widgets/module_sidebar.dart';
import '../data/fitness_providers.dart';

/// Activities · Record · Progress, styled like Finance's bar. Record isn't a
/// tab: it opens the workout being recorded, or the screen to start one.
class FitnessShell extends ConsumerWidget {
  const FitnessShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  // Record sits between the two tabs.
  static const _record = 1;

  int get _selected => shell.currentIndex == 0 ? 0 : 2;

  void _go(BuildContext context, WidgetRef ref, int index) {
    if (index == _record) {
      HapticFeedback.selectionClick();
      context.go(
        ref.read(workoutProvider) == null ? Routes.record : Routes.workout,
      );
      return;
    }
    final branch = index == 0 ? 0 : 1;
    if (branch == shell.currentIndex) {
      shell.goBranch(branch, initialLocation: true);
      return;
    }
    HapticFeedback.selectionClick();
    shell.goBranch(branch);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recording = ref.watch(workoutProvider) != null;
    return PopScope(
      // Back on Progress goes to Activities. There it opens the sidebar, so an
      // edge swipe never leaves the app by accident.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (shell.currentIndex == 0) {
          openModuleSidebar(context, AppModule.fitness);
        } else {
          shell.goBranch(0);
        }
      },
      child: Scaffold(
        body: ModuleSidebarSwipe(module: AppModule.fitness, child: shell),
        bottomNavigationBar: NavigationBarTheme(
          data: NavigationBarThemeData(
            iconTheme: WidgetStateProperty.resolveWith(
              (s) => IconThemeData(
                size: 28,
                color: s.contains(WidgetState.selected)
                    ? FitnessColors.record
                    : AppColors.inkMuted,
              ),
            ),
          ),
          child: CompactNav(
            child: NavigationBar(
              height: 64,
              backgroundColor: NightColors.ground,
              selectedIndex: _selected,
              onDestinationSelected: (i) => _go(context, ref, i),
              indicatorColor: CompactNav.indicatorColor,
              indicatorShape: CompactNav.indicatorShape,
              overlayColor: const WidgetStatePropertyAll(Colors.transparent),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.view_agenda_outlined),
                  selectedIcon: Icon(Icons.view_agenda),
                  label: 'Activities',
                  tooltip: 'Activities',
                ),
                NavigationDestination(
                  icon: _RecordIcon(recording: recording),
                  label: recording ? 'Resume workout' : 'Record a workout',
                  tooltip: recording ? 'Resume workout' : 'Record',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.bar_chart_rounded),
                  selectedIcon: Icon(Icons.bar_chart_rounded),
                  label: 'Progress',
                  tooltip: 'Progress',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A ring with a dot: grey while idle, the dot red while recording.
class _RecordIcon extends StatelessWidget {
  const _RecordIcon({required this.recording});

  final bool recording;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.inkMuted, width: 2),
      ),
      child: Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: recording ? FitnessColors.record : AppColors.inkMuted,
        ),
      ),
    );
  }
}
