import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../core/theme/tokens.dart';

/// Draws the whole website at 90% (kWebScale): every screen, dialog, sheet, menu, card, button, icon,
/// text and input, with nothing left out.
///
/// The app is laid out in a window that is 1 / 0.9 larger and then scaled down to fill the real window.
/// Taps, hover, scrolling, the keyboard and the text cursor all follow the scale, because the scaling is
/// part of the render tree (FittedBox), not a picture of it. MediaQuery reports the larger logical size, so
/// breakpoints, dialogs and sheets agree with what is drawn. Native apps are not scaled.
class WebZoom extends StatelessWidget {
  const WebZoom({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb || kWebScale == 1.0) return child;
    final mq = MediaQuery.of(context);
    const s = kWebScale;
    final scaled = mq.copyWith(
      size: mq.size / s,
      padding: mq.padding / s,
      viewPadding: mq.viewPadding / s,
      viewInsets: mq.viewInsets / s,
      systemGestureInsets: mq.systemGestureInsets / s,
    );
    return LayoutBuilder(builder: (context, box) {
      if (!box.hasBoundedWidth || !box.hasBoundedHeight || box.maxWidth <= 0 || box.maxHeight <= 0) {
        return MediaQuery(data: scaled, child: child);
      }
      return FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: box.maxWidth / s,
          height: box.maxHeight / s,
          child: MediaQuery(data: scaled, child: child),
        ),
      );
    });
  }
}

/// Converts a rectangle measured in window pixels (for example from RenderBox.localToGlobal) into the
/// scaled space that menus and dialogs are positioned in.
Rect toScaledSpace(Rect r) => kWebScale == 1.0 ? r : Rect.fromLTRB(r.left / kWebScale, r.top / kWebScale, r.right / kWebScale, r.bottom / kWebScale);
