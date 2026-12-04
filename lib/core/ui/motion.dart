import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Fades and lifts [child] in when its screen opens. Give each block on a screen a rising [index] and the
/// blocks arrive one after the other. Skipped when the phone or browser asks for reduced motion.
class Staggered extends StatelessWidget {
  const Staggered({super.key, required this.index, required this.child, this.step = 70, this.base = 320, this.lift = 14});

  final int index;
  final Widget child;

  /// Extra milliseconds of delay per index.
  final int step;

  /// Milliseconds the first block takes to arrive.
  final int base;

  /// How far (in logical pixels) the block rises while it fades in.
  final double lift;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    final delay = (index * step).clamp(0, 700);
    final total = base + delay;
    // One tween covers delay + fade, so no timers are needed; the first part of the curve is the wait.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * lift), child: child),
      ),
      child: child,
    );
  }
}

/// Shrinks [child] a little while a finger or the mouse is down on it, then springs back.
/// It only draws; the child keeps its own tap handling.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.enabled = true, this.scale = 0.97});

  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || context.reduceMotion) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Duration(milliseconds: _down ? 90 : 160),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
