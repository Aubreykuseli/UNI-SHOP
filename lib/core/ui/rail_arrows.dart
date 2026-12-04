import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'feedback.dart';
import 'icons.dart';

/// Wraps a horizontal scrolling row and adds Previous / Next arrow buttons at its left and right edges,
/// on the website and on the phone. An arrow only shows while there is more to scroll in that direction.
/// Each press scrolls by most of the visible width.
///
/// [builder] must give the horizontal scrollable the [ScrollController] it receives.
class RailArrows extends StatefulWidget {
  const RailArrows({super.key, required this.builder, this.label = 'items'});

  final Widget Function(BuildContext context, ScrollController controller) builder;

  /// Used in the accessibility labels: "Previous <label>" / "Next <label>".
  final String label;

  @override
  State<RailArrows> createState() => _RailArrowsState();
}

class _RailArrowsState extends State<RailArrows> {
  final _controller = ScrollController();
  bool _canBack = false;
  bool _canForward = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _update(ScrollMetrics m) {
    if (m.axis != Axis.horizontal) return;
    final back = m.pixels > m.minScrollExtent + 1;
    final forward = m.pixels < m.maxScrollExtent - 1;
    if (back == _canBack && forward == _canForward) return;
    // Notifications can arrive during layout, so the rebuild waits for the end of the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {
        _canBack = back;
        _canForward = forward;
      });
    });
  }

  void _scrollBy(int direction) {
    if (!_controller.hasClients) return;
    Haptic.tap();
    final pos = _controller.position;
    final step = pos.viewportDimension * 0.8;
    final target = (pos.pixels + direction * step).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    _controller.animateTo(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        _update(n.metrics);
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          _update(n.metrics);
          return false;
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            widget.builder(context, _controller),
            if (_canBack)
              Positioned(left: Space.xs, child: _ArrowButton(forward: false, label: 'Previous ${widget.label}', onPressed: () => _scrollBy(-1))),
            if (_canForward)
              Positioned(right: Space.xs, child: _ArrowButton(forward: true, label: 'Next ${widget.label}', onPressed: () => _scrollBy(1))),
          ],
        ),
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({required this.forward, required this.label, required this.onPressed});

  final bool forward;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Material(
          color: p.surface,
          shape: CircleBorder(side: BorderSide(color: p.border)),
          elevation: 2,
          shadowColor: Colors.black38,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Center(child: AppIcon(forward ? AppIcons.chevronRight : AppIcons.chevronLeft, size: 22, color: p.ink)),
            ),
          ),
        ),
      ),
    );
  }
}
