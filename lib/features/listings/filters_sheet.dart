import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/utils/formatters.dart';
import '../auth/data/catalog_repository.dart';
import '../auth/data/models.dart';
import '../auth/presentation/registration/pickers.dart';
import '../home/data/listings_repository.dart';
import '../home/presentation/category_counts.dart';
import '../../core/ui/sheets.dart';

Future<ListingFilters?> showFiltersSheet(BuildContext context, ListingFilters current) {
  return showAppSheet<ListingFilters>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _FiltersForm(initial: current),
  );
}

class _FiltersForm extends StatefulWidget {
  const _FiltersForm({required this.initial});
  final ListingFilters initial;

  @override
  State<_FiltersForm> createState() => _FiltersFormState();
}

class _FiltersFormState extends State<_FiltersForm> {
  late ListingFilters _f = widget.initial;
  late final _min = TextEditingController(text: widget.initial.minPrice?.toString() ?? '');
  late final _max = TextEditingController(text: widget.initial.maxPrice?.toString() ?? '');
  final _catalog = locator<CatalogRepository>();
  String? _priceError;
  late bool _moreOpen = _hasMore(widget.initial);

  static bool _hasMore(ListingFilters f) => f.postedWithinDays != null || f.condition != null || f.verifiedOnly || f.negotiableOnly;

  int get _moreCount => [_f.postedWithinDays != null, _f.condition != null, _f.verifiedOnly, _f.negotiableOnly].where((e) => e).length;

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    try {
      final all0 = await _catalog.categories();
      // Only categories that have something in them; the chosen one always stays.
      final counts = await CategoryCounts.load(locator<ListingsRepository>());
      final cats = counts.total == null
          ? all0
          : [for (final c in all0) if ((counts.byCategory[c.id]?.total ?? 0) > 0 || c.id == _f.categoryId) c];
      if (!mounted) return;
      const all = Category(id: '', name: 'All categories', slug: '');
      final picked = await showSearchSheet<Category>(context, title: 'Category', items: [all, ...cats], labelOf: (c) => c.name);
      if (picked != null) setState(() => _f = _f.copyWith(categoryId: picked.id.isEmpty ? null : picked.id, categoryName: picked.id.isEmpty ? null : picked.name));
    } catch (_) {
      if (mounted) showAppSnack(context, 'We could not load categories. Check your connection and try again.', isError: true);
    }
  }

  Future<void> _pickCollege() async {
    try {
      final colleges = await _catalog.colleges();
      if (!mounted) return;
      final any = College(id: '', name: 'All universities', campuses: const []);
      final picked = await showSearchSheet<College>(context, title: 'University or college', items: [any, ...colleges], labelOf: (c) => c.label);
      if (picked != null) {
        setState(() => _f = picked.id.isEmpty
            ? _f.copyWith(collegeId: null, collegeName: null, campusId: null, campusName: null)
            : _f.copyWith(collegeId: picked.id, collegeName: picked.name, campusId: null, campusName: null));
      }
    } catch (_) {
      if (mounted) showAppSnack(context, 'We could not load universities. Check your connection and try again.', isError: true);
    }
  }

  Future<void> _pickCampus() async {
    final colleges = await _catalog.colleges();
    final college = colleges.where((c) => c.id == _f.collegeId).firstOrNull;
    if (college == null || !mounted) return;
    const any = Campus(id: '', name: 'All campuses');
    final picked = await showSearchSheet<Campus>(context, title: 'Campus', items: [any, ...college.campuses], labelOf: (c) => c.name, subtitleOf: (c) => c.city);
    if (picked != null) setState(() => _f = _f.copyWith(campusId: picked.id.isEmpty ? null : picked.id, campusName: picked.id.isEmpty ? null : picked.name));
  }

  void _apply() {
    final min = _min.text.trim().isEmpty ? null : num.tryParse(_min.text.trim());
    final max = _max.text.trim().isEmpty ? null : num.tryParse(_max.text.trim());
    if ((_min.text.trim().isNotEmpty && min == null) || (_max.text.trim().isNotEmpty && max == null)) {
      setState(() => _priceError = 'Enter prices as numbers.');
      return;
    }
    if (min != null && max != null && min > max) {
      setState(() => _priceError = 'The lowest price cannot be above the highest price.');
      return;
    }
    Navigator.of(context).pop(_f.copyWith(minPrice: min, maxPrice: max));
  }

  Widget _chips<T>(List<(T?, String)> options, T? value, ValueChanged<T?> onSelect) {
    final p = context.palette;
    return Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
      for (final o in options)
        Semantics(
          button: true,
          selected: o.$1 == value,
          label: o.$2,
          excludeSemantics: true,
          child: InkWell(
            borderRadius: Radii.rSm,
            onTap: () {
              Haptic.toggle();
              onSelect(o.$1);
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              decoration: BoxDecoration(borderRadius: Radii.rSm, color: o.$1 == value ? p.primary : Colors.transparent, border: Border.all(color: o.$1 == value ? p.primary : p.border)),
              child: Center(widthFactor: 1, child: Text(o.$2, style: context.text.labelMedium?.copyWith(color: o.$1 == value ? p.onPrimary : p.ink))),
            ),
          ),
        ),
    ]);
  }

  Widget _select(String label, String? value, String icon, VoidCallback? onTap) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: '$label, ${value ?? 'any'}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
          child: Row(children: [
            AppIcon(icon, size: 20, color: onTap == null ? p.border : p.muted),
            const SizedBox(width: Space.md),
            Expanded(child: Text(value ?? label, style: context.text.bodyLarge?.copyWith(color: value == null ? p.muted : p.ink))),
            AppIcon(AppIcons.chevronDown, size: 20, color: p.muted),
          ]),
        ),
      ),
    );
  }

  static const _presets = <(num?, num?)>[
    (null, null),
    (null, 10000),
    (10000, 50000),
    (50000, 200000),
    (200000, null),
  ];

  String _presetLabel((num?, num?) r) {
    if (r.$1 == null && r.$2 == null) return 'Any price';
    if (r.$1 == null) return 'Under ${formatNumber(r.$2!)}';
    if (r.$2 == null) return 'Over ${formatNumber(r.$1!)}';
    return '${formatNumber(r.$1!)} to ${formatNumber(r.$2!)}';
  }

  bool _presetSelected((num?, num?) r) {
    final min = _min.text.trim().isEmpty ? null : num.tryParse(_min.text.trim());
    final max = _max.text.trim().isEmpty ? null : num.tryParse(_max.text.trim());
    return min == r.$1 && max == r.$2;
  }

  void _applyPreset((num?, num?) r) {
    setState(() {
      _min.text = r.$1?.toString() ?? '';
      _max.text = r.$2?.toString() ?? '';
      _priceError = null;
    });
  }

  Widget _title(String t) => Padding(padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm), child: Text(t, style: context.text.titleMedium));

  Widget _moreHeader() {
    final p = context.palette;
    return Semantics(
      button: true,
      expanded: _moreOpen,
      label: 'More filters',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: () {
          Haptic.tap();
          setState(() => _moreOpen = !_moreOpen);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border)),
          child: Row(children: [
            Expanded(child: Text('More filters', style: context.text.titleMedium)),
            if (_moreCount > 0)
              Container(
                margin: const EdgeInsets.only(right: Space.sm),
                padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
                decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(999)),
                child: Text('$_moreCount', style: context.text.labelMedium?.copyWith(color: p.onPrimary, fontWeight: FontWeight.w800)),
              ),
            AppIcon(_moreOpen ? AppIcons.chevronUp : AppIcons.chevronDown, size: 20, color: p.muted),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        // As tall as the content needs, never more than 86% of the screen, so it never feels endless.
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.sm, 0),
            child: Row(children: [
              Expanded(child: kIsWeb ? const Center(child: Padding(padding: EdgeInsets.only(left: 64), child: SheetHeading(icon: AppIcons.filter, title: 'Filters'))) : Text('Filters', style: context.text.headlineSmall)),
              TextButton(
                onPressed: () => setState(() {
                  _f = ListingFilters(query: _f.query);
                  _min.clear();
                  _max.clear();
                  _priceError = null;
                }),
                child: const Text('Reset'),
              ),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: Space.xl),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _title('Sort by'),
                _chips<SortOrder>([for (final s in SortOrder.values) (s, s.label)], _f.sort, (v) => setState(() => _f = _f.copyWith(sort: v ?? SortOrder.newest))),
                _title('Type'),
                _chips<String>(const [(null, 'All'), ('product', 'Products'), ('service', 'Services')], _f.type, (v) => setState(() => _f = _f.copyWith(type: v, condition: v == 'service' ? null : _f.condition))),
                _title('Category'),
                _select('All categories', _f.categoryName, AppIcons.grid, _pickCategory),
                _title('University'),
                _select('All universities', _f.collegeName, AppIcons.cap, _pickCollege),
                if (_f.collegeId != null) ...[
                  const SizedBox(height: Space.sm),
                  _select('All campuses', _f.campusName, AppIcons.mapPin, _pickCampus),
                ],
                _title('Price (MWK)'),
                Row(children: [
                  Expanded(child: TextField(controller: _min, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Lowest'))),
                  const SizedBox(width: Space.md),
                  Expanded(child: TextField(controller: _max, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Highest'))),
                ]),
                if (_priceError != null) Padding(padding: const EdgeInsets.only(top: Space.sm), child: Text(_priceError!, style: context.text.bodySmall?.copyWith(color: p.error, fontWeight: FontWeight.w700))),
                const SizedBox(height: Space.md),
                Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
                  for (final r in _presets)
                    Semantics(
                      button: true,
                      selected: _presetSelected(r),
                      label: _presetLabel(r),
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: Radii.rSm,
                        onTap: () {
                          Haptic.toggle();
                          _applyPreset(r);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                          decoration: BoxDecoration(
                            borderRadius: Radii.rSm,
                            color: _presetSelected(r) ? p.primary : Colors.transparent,
                            border: Border.all(color: _presetSelected(r) ? p.primary : p.border),
                          ),
                          child: Center(widthFactor: 1, child: Text(_presetLabel(r), style: context.text.labelMedium?.copyWith(color: _presetSelected(r) ? p.onPrimary : p.ink))),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: Space.lg),
                _moreHeader(),
                if (_moreOpen) ...[
                  _title('Posted'),
                  _chips<int>(const [(null, 'Any time'), (1, 'Last 24 hours'), (7, 'Last 7 days'), (30, 'Last 30 days')], _f.postedWithinDays, (v) => setState(() => _f = _f.copyWith(postedWithinDays: v))),
                  if (_f.type != 'service') ...[
                    _title('Condition'),
                    _chips<String>(const [(null, 'Any'), ('new', 'New'), ('like_new', 'Like new'), ('used', 'Used'), ('for_parts', 'For parts')], _f.condition, (v) => setState(() => _f = _f.copyWith(condition: v))),
                  ],
                  const SizedBox(height: Space.lg),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Verified sellers only', style: context.text.titleMedium),
                    subtitle: Text('Only show sellers who passed ID verification.', style: context.text.bodySmall),
                    value: _f.verifiedOnly,
                    onChanged: (v) {
                      Haptic.toggle();
                      setState(() => _f = _f.copyWith(verifiedOnly: v));
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Negotiable price only', style: context.text.titleMedium),
                    subtitle: Text('Only show listings where the seller is open to offers.', style: context.text.bodySmall),
                    value: _f.negotiableOnly,
                    onChanged: (v) {
                      Haptic.toggle();
                      setState(() => _f = _f.copyWith(negotiableOnly: v));
                    },
                  ),
                ],
                const SizedBox(height: Space.lg),
              ]),
            ),
          ),
          Container(
            decoration: kIsWeb ? null : BoxDecoration(border: Border(top: BorderSide(color: p.border))),
            padding: const EdgeInsets.all(Space.lg),
            child: AppButton(label: 'Show results', onPressed: _apply),
          ),
        ]),
      ),
    );
  }
}
