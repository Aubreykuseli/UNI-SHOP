import 'package:flutter/material.dart';

import '../../web/web_layout.dart';
import '../theme/tokens.dart';
import 'icons.dart';

/// The back arrow for a screen's top bar: just the arrow icon, no button box, hover patch, ripple or text.
/// Shown on phones and on the website for any page that was opened on top of another (profile, settings,
/// billing, a listing...). A page with nothing behind it, such as a tab on the website, has none because there
/// is nowhere to go back to.
Widget? appBarBack(BuildContext context, {VoidCallback? onPressed, String label = 'Back'}) {
  if (WebEmbed.embedded(context) && !Navigator.of(context).canPop()) return null;
  return _BackIcon(label: label, onPressed: onPressed ?? () => Navigator.of(context).maybePop());
}

/// The same bare arrow icon, named for where it goes (read out by screen readers, not drawn). Always drawn,
/// on the website too. A null [onPressed] shows it dimmed and inactive.
Widget appBarBackTo(BuildContext context, {required String label, VoidCallback? onPressed}) {
  return _BackIcon(label: label, onPressed: onPressed);
}

class _BackIcon extends StatelessWidget {
  const _BackIcon({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          // A 48 point touch area around the icon, with nothing drawn but the arrow.
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Opacity(
                opacity: enabled ? 1 : 0.4,
                child: AppIcon(AppIcons.arrowLeft, color: context.palette.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Goes back to the screen of type [T] below this one, closing everything above it. When no such screen is
/// open (the page was opened from somewhere else, or reloaded), opens [fallback] instead.
void backToPage<T extends Widget>(BuildContext context, Widget Function() fallback) {
  final nav = Navigator.of(context);
  var found = false;

  bool holdsT(Route<dynamic> route) {
    if (route is! PageRoute<dynamic>) return false;
    final ctx = route.subtreeContext;
    if (ctx is! Element) return false;
    var budget = 400;
    var hit = false;
    void walk(Element e) {
      if (hit || budget-- <= 0) return;
      if (e.widget is T) {
        hit = true;
        return;
      }
      e.visitChildren(walk);
    }

    ctx.visitChildren(walk);
    return hit;
  }

  nav.popUntil((route) {
    if (holdsT(route)) {
      found = true;
      return true;
    }
    return route.isFirst;
  });
  if (!found) nav.push(MaterialPageRoute<void>(builder: (_) => fallback()));
}
