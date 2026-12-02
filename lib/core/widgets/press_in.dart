import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';

/// A list row that sinks and darkens while pressed. It paints its own
/// pressed fill rather than ink, so the glow above a night screen can't
/// hide it. A drag lets go of the press, so scrolling doesn't flash rows.
/// Needs a [Material] above it.
class PressIn extends StatefulWidget {
  const PressIn({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<PressIn> createState() => _PressInState();
}

class _PressInState extends State<PressIn> {
  bool _down = false;
  Offset? _start;

  void _set(bool down) {
    if (mounted && _down != down) setState(() => _down = down);
  }

  void _release() => Future.delayed(Motion.fast, () => _set(false));

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    return Listener(
      onPointerDown: (e) {
        _start = e.position;
        _set(true);
      },
      onPointerMove: (e) {
        final start = _start;
        if (start != null && (e.position - start).distance > kTouchSlop) {
          _start = null;
          _set(false);
        }
      },
      onPointerUp: (_) {
        if (_start != null) _release();
        _start = null;
      },
      onPointerCancel: (_) {
        _start = null;
        _set(false);
      },
      child: InkWell(
        onTap: widget.onTap,
        highlightColor: Colors.transparent,
        splashColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        child: AnimatedOpacity(
          opacity: reduced && _down ? 0.7 : 1,
          duration: Motion.press,
          curve: Motion.easeOut,
          child: AnimatedScale(
            scale: !reduced && _down ? 0.97 : 1,
            duration: Motion.press,
            curve: Motion.easeOut,
            child: AnimatedContainer(
              duration: Motion.press,
              curve: Motion.easeOut,
              decoration: BoxDecoration(
                color: _down ? NightColors.pressed : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// What a row uncovers as it's swiped right to edit it.
class EditTile extends StatelessWidget {
  const EditTile({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: NightColors.rule,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.only(left: 36),
      child: const Icon(Icons.edit_outlined, color: NightColors.note),
    );
  }
}

/// What a row uncovers as it's swiped left to delete it.
class DeleteTile extends StatelessWidget {
  const DeleteTile({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.seal,
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 36),
      child: const Icon(Icons.delete_outline, color: NightColors.ground),
    );
  }
}

/// A full-width row that fills while pressed and lets go the moment the
/// finger lifts, so a row that opens something never leaves its highlight
/// behind under the screen that replaces it. A drag lets go too. Needs a
/// [Material] above it. The fill is `night-rule`, light enough to see on the
/// black ground under a thumb.
class PressFill extends StatefulWidget {
  const PressFill({
    super.key,
    required this.onTap,
    required this.child,
    this.radius = BorderRadius.zero,
  });

  final VoidCallback onTap;
  final Widget child;

  /// Square for a row that runs edge to edge; rounded for a button.
  final BorderRadius radius;

  @override
  State<PressFill> createState() => _PressFillState();
}

class _PressFillState extends State<PressFill> {
  bool _down = false;
  Offset? _start;

  void _set(bool down) {
    if (mounted && _down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) {
        _start = e.position;
        _set(true);
      },
      onPointerMove: (e) {
        final start = _start;
        if (start != null && (e.position - start).distance > kTouchSlop) {
          _start = null;
          _set(false);
        }
      },
      onPointerUp: (_) {
        _start = null;
        _set(false);
      },
      onPointerCancel: (_) {
        _start = null;
        _set(false);
      },
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: widget.radius,
        highlightColor: Colors.transparent,
        splashColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        child: AnimatedContainer(
          duration: Motion.exit,
          curve: Motion.easeOut,
          decoration: BoxDecoration(
            color: _down ? NightColors.rule : Colors.transparent,
            borderRadius: widget.radius,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
