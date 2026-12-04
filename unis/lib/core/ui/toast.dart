import 'dart:async';

import 'package:flutter/material.dart';

import '../../web/web_layout.dart';
import '../navigation/app_navigator.dart';
import '../theme/tokens.dart';
import 'icons.dart';

/// Website messages ("Listing deleted", "Thanks, our team will look into this"): a small card that slides in
/// at the top right, under the top bar, stays a few seconds and slides out. Never full width.
/// Phones and native apps keep the normal bottom snack bar (see showAppMessage in feedback.dart).
/// Colours of a toast or snack bar, resolved from the current theme so light and dark each get a message that
/// stands out from the page: a tint of the success or error colour over the surface, a border of that colour,
/// and the normal ink for the text. Used by the website toast and the phone snack bar alike.
@immutable
class ToastStyle {
  const ToastStyle({required this.background, required this.border, required this.foreground, required this.accent, required this.icon});

  final Color background;
  final Color border;
  final Color foreground;
  final Color accent;
  final String icon;

  static ToastStyle of(BuildContext context, {bool isError = false}) {
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = isError ? p.error : p.success;
    return ToastStyle(
      background: Color.alphaBlend(accent.withAlpha(dark ? 38 : 22), p.surface),
      border: accent.withAlpha(dark ? 150 : 130),
      foreground: p.ink,
      accent: accent,
      icon: isError ? AppIcons.alert : AppIcons.check,
    );
  }

  /// The shadow colour: soft in light, deeper in dark so the card still lifts off a dark page.
  static Color shadowOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xB3000000) : const Color(0x33142033);
}

abstract final class AppToast {
  static const int _maxVisible = 3;

  static final ValueNotifier<List<_ToastData>> _items = ValueNotifier<List<_ToastData>>(const []);
  static OverlayEntry? _host;
  static int _nextId = 0;

  static void show(String message, {bool isError = false, String? actionLabel, VoidCallback? onAction}) {
    final overlay = AppNavigator.key.currentState?.overlay;
    if (overlay == null) return;
    final item = _ToastData(
      id: _nextId++,
      message: message,
      isError: isError,
      actionLabel: actionLabel,
      onAction: onAction,
    );
    final next = [..._items.value, item];
    // The oldest ones leave when there are too many.
    _items.value = next.length > _maxVisible ? next.sublist(next.length - _maxVisible) : next;
    if (_host == null) {
      _host = OverlayEntry(builder: (_) => const _ToastHost());
      overlay.insert(_host!);
    }
  }

  static void _remove(int id) {
    _items.value = [for (final t in _items.value) if (t.id != id) t];
    if (_items.value.isEmpty) {
      _host?.remove();
      _host?.dispose();
      _host = null;
    }
  }
}

class _ToastData {
  const _ToastData({required this.id, required this.message, required this.isError, this.actionLabel, this.onAction});

  final int id;
  final String message;
  final bool isError;
  final String? actionLabel;
  final VoidCallback? onAction;
}

class _ToastHost extends StatelessWidget {
  const _ToastHost();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + WebBreakpoints.navHeight + Space.md;
    return Stack(children: [
      Positioned(
        top: top,
        right: Space.lg,
        child: ValueListenableBuilder<List<_ToastData>>(
          valueListenable: AppToast._items,
          builder: (context, items, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final t in items)
                Padding(
                  key: ValueKey(t.id),
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: _ToastCard(data: t),
                ),
            ],
          ),
        ),
      ),
    ]);
  }
}

class _ToastCard extends StatefulWidget {
  const _ToastCard({required this.data});

  final _ToastData data;

  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  Timer? _timer;
  bool _leaving = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final instant = context.reduceMotion;
    _c.duration = instant ? Duration.zero : const Duration(milliseconds: 280);
    _c.reverseDuration = instant ? Duration.zero : const Duration(milliseconds: 200);
    _c.forward();
    _timer = Timer(Duration(seconds: widget.data.isError ? 6 : 4), _dismiss);
  }

  Future<void> _dismiss() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    _timer?.cancel();
    await _c.reverse();
    AppToast._remove(widget.data.id);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final d = widget.data;
    final style = ToastStyle.of(context, isError: d.isError);
    final curved = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return SlideTransition(
      position: Tween<Offset>(begin: const Offset(1.15, 0), end: Offset.zero).animate(curved),
      child: FadeTransition(
        opacity: curved,
        child: Semantics(
          liveRegion: true,
          container: true,
          child: Material(
            color: style.background,
            elevation: 6,
            shadowColor: ToastStyle.shadowOf(context),
            shape: RoundedRectangleBorder(borderRadius: Radii.rMd, side: BorderSide(color: style.border)),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 260, maxWidth: 400),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.sm, Space.md),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    AppIcon(style.icon, size: 20, color: style.accent),
                    const SizedBox(width: Space.md),
                    Flexible(
                      child: Text(
                        d.message,
                        style: context.text.bodyMedium?.copyWith(color: style.foreground, fontWeight: AppType.strong),
                      ),
                    ),
                    if (d.actionLabel != null) ...[
                      const SizedBox(width: Space.sm),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: style.foreground, minimumSize: const Size(0, 36)),
                        onPressed: () {
                          d.onAction?.call();
                          _dismiss();
                        },
                        child: Text(d.actionLabel!),
                      ),
                    ],
                    IconButton(
                      tooltip: 'Dismiss',
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(minimumSize: const Size(36, 36), fixedSize: const Size(36, 36), padding: EdgeInsets.zero),
                      onPressed: _dismiss,
                      icon: AppIcon(AppIcons.x, size: 18, color: p.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
