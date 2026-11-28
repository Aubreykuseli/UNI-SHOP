import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/data/models.dart';
import '../data/listings_repository.dart';
import 'category_counts.dart';

/// One entry in the category rail. A null id means "All".
class CategoryRailItem {
  const CategoryRailItem({required this.id, required this.label, this.count});

  final String? id;
  final String label;
  final int? count;
}

/// The entries for the rail: "All" first, then only categories that have something in them
/// (for the chosen type, when there is one). If the counts could not load, every category is shown
/// without a number. The selected category always stays so the person can see and clear it.
List<CategoryRailItem> railItems(List<Category> cats, CategoryCounts counts, {String? type, String? selectedId, String allLabel = 'All'}) {
  final known = counts.total != null;
  return [
    CategoryRailItem(id: null, label: allLabel, count: known ? counts.total!.forType(type) : null),
    for (final c in cats)
      if (!known || (counts.byCategory[c.id] ?? const TypeCount()).forType(type) > 0 || c.id == selectedId)
        CategoryRailItem(id: c.id, label: c.name, count: known ? (counts.byCategory[c.id] ?? const TypeCount()).forType(type) : null),
  ];
}

/// Horizontal category chips with the number inline ("All 90", "Beauty and Personal Care 45K") and
/// previous and next buttons that appear when there are more chips than fit. Used on Home and Browse.
class CategoryRail extends StatefulWidget {
  const CategoryRail({super.key, required this.items, required this.selectedId, required this.onSelected});

  final List<CategoryRailItem> items;
  final String? selectedId;
  final ValueChanged<CategoryRailItem> onSelected;

  @override
  State<CategoryRail> createState() => _CategoryRailState();
}

class _CategoryRailState extends State<CategoryRail> {
  final _scroll = ScrollController();
  bool _canBack = false;
  bool _canForward = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_update);
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  @override
  void didUpdateWidget(CategoryRail old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _update() {
    if (!mounted || !_scroll.hasClients) return;
    final m = _scroll.position;
    final back = m.pixels > 4;
    final forward = m.pixels < m.maxScrollExtent - 4;
    if (back != _canBack || forward != _canForward) {
      setState(() {
        _canBack = back;
        _canForward = forward;
      });
    }
  }

  void _by(double direction) {
    Haptic.tap();
    final m = _scroll.position;
    final target = (m.pixels + direction * m.viewportDimension * 0.7).clamp(0.0, m.maxScrollExtent);
    _scroll.animateTo(target, duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final overflowing = _canBack || _canForward;
    return SizedBox(
      height: 64,
      child: Row(children: [
        const SizedBox(width: Space.sm),
        if (overflowing) _Arrow(forward: false, enabled: _canBack, onTap: () => _by(-1)),
        Expanded(
          child: ListView.separated(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.md),
            itemCount: widget.items.length,
            separatorBuilder: (_, __) => const SizedBox(width: Space.sm),
            itemBuilder: (_, i) {
              final it = widget.items[i];
              return CategoryChip(label: it.label, count: it.count, selected: widget.selectedId == it.id, onTap: () => widget.onSelected(it));
            },
          ),
        ),
        if (overflowing) _Arrow(forward: true, enabled: _canForward, onTap: () => _by(1)),
        const SizedBox(width: Space.sm),
      ]),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.forward, required this.enabled, required this.onTap});

  final bool forward;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      enabled: enabled,
      label: forward ? 'Next categories' : 'Previous categories',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rSm,
        onTap: enabled ? onTap : null,
        child: Container(
          width: 40,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: Radii.rSm, border: Border.all(color: p.border)),
          child: AppIcon(forward ? AppIcons.chevronRight : AppIcons.chevronLeft, size: 20, color: enabled ? p.ink : p.muted.withOpacity(0.4)),
        ),
      ),
    );
  }
}

/// A category chip with its number on the same line.
class CategoryChip extends StatelessWidget {
  const CategoryChip({super.key, required this.label, required this.selected, required this.onTap, this.count});

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: count == null ? label : '$label, ${formatNumber(count!)}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rSm,
        onTap: () {
          Haptic.tap();
          onTap();
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          decoration: BoxDecoration(borderRadius: Radii.rSm, color: selected ? p.primary : Colors.transparent, border: Border.all(color: selected ? p.primary : p.border)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: context.text.labelMedium?.copyWith(color: selected ? p.onPrimary : p.ink)),
            if (count != null) ...[
              const SizedBox(width: Space.sm),
              Text(formatCount(count!), style: context.text.labelMedium?.copyWith(color: selected ? p.onPrimary.withOpacity(0.85) : p.muted)),
            ],
          ]),
        ),
      ),
    );
  }
}
