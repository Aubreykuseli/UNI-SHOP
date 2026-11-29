import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'feedback.dart';
import 'icons.dart';

/// One slot in [AppBottomNav].
class NavSlot {
  const NavSlot({required this.icon, required this.label, this.isAction = false});

  final String icon;
  final String label;

  /// An action slot (for example Post) is a button, never the selected page.
  final bool isAction;
}

/// Bottom navigation: flat surface, hairline top edge, a heavier
/// icon for the active page. There is no filled pill behind the active item. The action slot
/// is a rounded button in the brand orange.
class AppBottomNav extends StatelessWidget {
  const AppBottomNav({
    super.key,
    required this.index,
    required this.slots,
    required this.onSelect,
    this.decorate,
  });

  final int index;
  final List<NavSlot> slots;
  final ValueChanged<int> onSelect;

  /// Lets the caller wrap an icon, for example with an unread badge.
  final Widget Function(int index, Widget icon)? decorate;

  static const double height = 64;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Material(
      color: p.surface,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.border.withOpacity(dark ? 0.6 : 0.8))),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(dark ? 0.32 : 0.05), blurRadius: 20, offset: const Offset(0, -6)),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: bottom),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SizedBox(
            height: height,
            child: Row(
              children: [
                for (var i = 0; i < slots.length; i++)
                  Expanded(
                    child: _NavButton(
                      slot: slots[i],
                      selected: !slots[i].isAction && i == index,
                      onTap: () {
                        Haptic.tap();
                        onSelect(i);
                      },
                      decorate: decorate == null ? null : (icon) => decorate!(i, icon),
                    ),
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

class _NavButton extends StatelessWidget {
  const _NavButton({required this.slot, required this.selected, required this.onTap, this.decorate});

  final NavSlot slot;
  final bool selected;
  final VoidCallback onTap;
  final Widget Function(Widget icon)? decorate;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fast = context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220);
    final color = selected ? p.link : p.muted;

    Widget icon;
    if (slot.isAction) {
      // The Post button is a large, label-free rounded button in the brand orange.
      icon = Container(
        width: 60,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.accent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: AppIcon(slot.icon, size: 30, color: p.onAccent, strokeWidth: 2.8),
      );
    } else {
      // The badge wraps only the 24px glyph (not the full-width slot), so it sits right on the icon corner.
      Widget glyph = AnimatedScale(
        scale: selected ? 1.08 : 1,
        duration: fast,
        curve: Curves.easeOutCubic,
        child: AppIcon(slot.icon, size: 24, color: color, strokeWidth: selected ? 2.3 : 1.8),
      );
      if (decorate != null) glyph = decorate!(glyph);
      icon = SizedBox(height: 34, child: Center(child: glyph));
    }

    return Semantics(
      button: true,
      selected: selected,
      label: slot.isAction ? 'Post a listing' : slot.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: slot.isAction
            ? Center(child: icon)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AnimatedDefaultTextStyle(
                      duration: fast,
                      style: context.text.labelMedium!.copyWith(
                        fontSize: 11.5,
                        height: 1.1,
                        color: color,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      ),
                      child: Text(slot.label),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
