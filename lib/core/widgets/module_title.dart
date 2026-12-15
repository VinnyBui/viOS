import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'module_sidebar.dart';

export 'module_sidebar.dart' show AppModule;

/// The menu button and module name at the top of a module's screens. The
/// button opens the sidebar.
class ModuleTitle extends StatelessWidget {
  const ModuleTitle({super.key, this.module = AppModule.finance});

  final AppModule module;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          container: true,
          button: true,
          label: 'Menu',
          excludeSemantics: true,
          onTap: () => openModuleSidebar(context, module),
          child: InkResponse(
            onTap: () => openModuleSidebar(context, module),
            radius: 24,
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: NightColors.card,
                    shape: BoxShape.circle,
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [_Bar(), SizedBox(height: 4), _Bar()],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            module.label,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: AppColors.ink),
          ),
        ),
      ],
    );
  }
}

/// One of the menu button's two lines.
class _Bar extends StatelessWidget {
  const _Bar();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 2,
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(9999),
      ),
    );
  }
}
