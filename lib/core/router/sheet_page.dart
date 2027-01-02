import 'package:flutter/material.dart';

import '../theme/motion.dart';

/// A route's page as a bottom sheet over the screen it was opened from.
/// Reduced motion fades it instead of sliding.
class SheetPage<T> extends Page<T> {
  const SheetPage({super.key, required this.theme, required this.child});

  final ThemeData theme;
  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => SheetRoute<T>._(context, this);
}

class SheetRoute<T> extends ModalBottomSheetRoute<T> {
  SheetRoute._(BuildContext context, SheetPage<T> page)
    : this._styled(
        page,
        reduced: Motion.reduced(context),
        localizations: MaterialLocalizations.of(context),
      );

  SheetRoute._styled(
    SheetPage<T> page, {
    required this.reduced,
    required MaterialLocalizations localizations,
  }) : super(
         settings: page,
         builder: (context) =>
             (ModalRoute.of(context)!.settings as SheetPage<T>).child,
         isScrollControlled: true,
         useSafeArea: true,
         showDragHandle: true,
         modalBarrierColor: page.theme.bottomSheetTheme.modalBarrierColor,
         barrierLabel: localizations.scrimLabel,
         barrierOnTapHint: localizations.scrimOnTapHint(
           localizations.bottomSheetLabel,
         ),
         sheetAnimationStyle: AnimationStyle(
           duration: Motion.medium,
           reverseDuration: Motion.fast,
           // A threshold holds the sheet in place for the whole fade.
           curve: reduced ? const Threshold(0) : Motion.easeOut,
           reverseCurve: reduced ? const Threshold(0) : Motion.easeOut.flipped,
         ),
       );

  final bool reduced;

  /// While true nothing on the sheet answers. A drag pops the route without
  /// asking `PopScope`, so this is the only way to hold it open.
  final locked = ValueNotifier(false);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Theme(
    data: (settings as SheetPage<T>).theme,
    child: ValueListenableBuilder(
      valueListenable: locked,
      child: super.buildPage(context, animation, secondaryAnimation),
      builder: (context, locked, child) =>
          AbsorbPointer(absorbing: locked, child: child),
    ),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => reduced
      ? FadeTransition(
          opacity: animation.drive(CurveTween(curve: Motion.easeOut)),
          child: child,
        )
      : child;

  @override
  void dispose() {
    locked.dispose();
    super.dispose();
  }
}
