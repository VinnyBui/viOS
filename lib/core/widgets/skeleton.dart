import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';

/// Placeholder blocks shaped like a screen's content while it loads. One
/// faint band sweeps across every block at once, so they read as a single
/// surface; under reduced motion the blocks fade slowly instead. Screen
/// readers hear [label] once rather than the blocks.
///
/// If it's still showing after [Motion.stillLoading], a snackbar says so
/// and offers [onRetry]; it goes away with the skeleton. Without [onRetry]
/// it never says that.
class Skeleton extends StatefulWidget {
  const Skeleton({
    super.key,
    required this.label,
    this.onRetry,
    required this.child,
  });

  final String label;
  final VoidCallback? onRetry;
  final Widget child;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);
  bool? _reduced;
  bool _visible = true;

  Timer? _slow;
  ScaffoldMessengerState? _messenger;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _stillLoading;

  @override
  void initState() {
    super.initState();
    _waitForSlow();
  }

  void _waitForSlow() {
    _slow?.cancel();
    if (widget.onRetry == null || !_visible) return;
    _slow = Timer(Motion.stillLoading, _showStillLoading);
  }

  void _showStillLoading() {
    final messenger = _messenger;
    if (!mounted || messenger == null) return;
    final controller = messenger.showSnackBar(
      SnackBar(
        content: const Text('Still loading. Check your connection.'),
        // Stays until the data arrives or the owner retries.
        persist: true,
        action: SnackBarAction(label: 'Try again', onPressed: _retry),
      ),
    );
    _stillLoading = controller;
    controller.closed.then((_) {
      if (_stillLoading == controller) _stillLoading = null;
    });
  }

  void _closeStillLoading() {
    // Closed after this frame: the messenger is mid-rebuild while the
    // skeleton leaves the tree, and may itself be gone by then.
    if ((_stillLoading, _messenger) case (final open?, final messenger?)) {
      _stillLoading = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (messenger.mounted) open.close();
      });
    }
  }

  /// The action closes the snackbar itself; the wait starts over.
  void _retry() {
    widget.onRetry?.call();
    _waitForSlow();
  }

  static const _bandWidth = 220.0;

  /// Ink at the band's peak. Much less and it vanishes on night-card.
  static const _bandAlpha = 0.18;

  /// The band crosses in this share of each cycle and rests for the rest.
  static const _sweep = 0.8;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
    // A hidden tab mutes its tickers, so a skeleton there can sit half faded
    // out long after its data landed. It says nothing until it's seen again.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible != _visible) {
      _visible = visible;
      if (visible) {
        _waitForSlow();
      } else {
        _slow?.cancel();
        _closeStillLoading();
      }
    }
    final reduced = Motion.reduced(context);
    if (reduced == _reduced) return;
    _reduced = reduced;
    _controller
      ..duration = reduced ? Motion.pulse : Motion.shimmer
      ..repeat(reverse: reduced);
  }

  @override
  void dispose() {
    _slow?.cancel();
    _closeStillLoading();
    _controller.dispose();
    super.dispose();
  }

  Shader _band(Rect bounds) {
    // Steady speed: an eased sweep spends its time at the edges and dashes
    // across the middle, where it reads as nothing happening.
    final t = (_controller.value / _sweep).clamp(0.0, 1.0);
    final x = -_bandWidth + t * (bounds.width + _bandWidth);
    return LinearGradient(
      colors: [
        AppColors.ink.withValues(alpha: 0),
        AppColors.ink.withValues(alpha: _bandAlpha),
        AppColors.ink.withValues(alpha: 0),
      ],
    ).createShader(Rect.fromLTWH(x, 0, _bandWidth, bounds.height));
  }

  @override
  Widget build(BuildContext context) {
    // The blocks paint once; only the band over them changes each frame.
    final blocks = RepaintBoundary(
      child: ExcludeSemantics(child: widget.child),
    );
    return Semantics(
      container: true,
      liveRegion: true,
      label: widget.label,
      child: _reduced!
          ? FadeTransition(
              opacity: _controller.drive(
                Tween(
                  begin: 1.0,
                  end: 0.5,
                ).chain(CurveTween(curve: Motion.easeInOut)),
              ),
              child: blocks,
            )
          : AnimatedBuilder(
              animation: _controller,
              // Drawn only where a block is, so the ground stays dark.
              builder: (context, child) => ShaderMask(
                blendMode: BlendMode.srcATop,
                // A new closure each frame: ShaderMask only repaints when
                // the callback changes, so a tear-off would freeze the band.
                shaderCallback: (bounds) => _band(bounds),
                child: child,
              ),
              child: blocks,
            ),
    );
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.radius = 6,
    this.color = NightColors.card,
  });

  final double? width, height;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// A bar standing in for one line of text in [style]. It takes the line's
/// full height, so nothing jumps when the text arrives. The bar is [width]
/// at normal text size and grows with the font-size setting like the text
/// would, but never past the space it has: real text doesn't get wider on a
/// wider screen, so neither does its bar.
class SkeletonText extends StatelessWidget {
  const SkeletonText({
    super.key,
    required this.style,
    required this.width,
    this.alignment = AlignmentDirectional.centerStart,
    this.color = NightColors.card,
  });

  final TextStyle? style;
  final double width;
  final AlignmentGeometry alignment;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final size = scaler.scale(style?.fontSize ?? 14);
    final bar = size * 0.75;
    return SizedBox(
      height: size * (style?.height ?? 1.2),
      child: Align(
        alignment: alignment,
        // The parent's constraints cap the box when it would overflow.
        child: SkeletonBox(
          width: scaler.scale(width),
          height: bar,
          radius: math.min(bar / 2, 10),
          color: color,
        ),
      ),
    );
  }
}
