import 'package:flutter/material.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../auth/data/catalog_repository.dart';
import '../auth/data/models.dart';
import '../auth/presentation/registration/pickers.dart';

/// A dropdown-style field that opens a searchable list of universities and colleges.
/// Reports the chosen college, or null when "All universities" is picked or the filter is cleared.
class UniversityFilterField extends StatefulWidget {
  const UniversityFilterField({super.key, required this.collegeId, required this.collegeName, required this.onChanged});

  final String? collegeId;
  final String? collegeName;
  final ValueChanged<College?> onChanged;

  @override
  State<UniversityFilterField> createState() => _UniversityFilterFieldState();
}

class _UniversityFilterFieldState extends State<UniversityFilterField> {
  bool _loading = false;

  Future<void> _open() async {
    if (_loading) return;
    Haptic.tap();
    setState(() => _loading = true);
    try {
      final colleges = await locator<CatalogRepository>().colleges();
      if (!mounted) return;
      setState(() => _loading = false);
      final any = College(id: '', name: 'All universities', campuses: const []);
      final current = colleges.where((c) => c.id == widget.collegeId).firstOrNull;
      final picked = await showSearchSheet<College>(
        context,
        title: 'Filter by university',
        items: [any, ...colleges],
        labelOf: (c) => c.id.isEmpty ? c.name : c.label,
        selected: current ?? any,
      );
      if (picked != null) widget.onChanged(picked.id.isEmpty ? null : picked);
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        showAppSnack(context, 'We could not load universities. Check your connection and try again.', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final has = widget.collegeId != null;
    return Semantics(
      button: true,
      label: 'University filter, ${has ? widget.collegeName : 'all universities'}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: _open,
        child: Container(
          height: 48,
          padding: const EdgeInsets.only(left: Space.lg),
          decoration: BoxDecoration(
            borderRadius: Radii.rMd,
            border: Border.all(color: has ? p.link : p.border, width: has ? 1.5 : 1),
          ),
          child: Row(children: [
            AppIcon(AppIcons.cap, size: 20, color: has ? p.link : p.muted),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text(
                has ? (widget.collegeName ?? 'University') : 'All universities',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyLarge?.copyWith(color: has ? p.ink : p.muted, fontWeight: has ? FontWeight.w700 : FontWeight.w500),
              ),
            ),
            if (_loading)
              const Padding(padding: EdgeInsets.symmetric(horizontal: Space.lg), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4)))
            else if (has)
              IconButton(
                tooltip: 'Clear university filter',
                onPressed: () {
                  Haptic.tap();
                  widget.onChanged(null);
                },
                icon: AppIcon(AppIcons.x, size: 20, color: p.muted),
              )
            else
              Padding(padding: const EdgeInsets.symmetric(horizontal: Space.md + 2), child: AppIcon(AppIcons.chevronDown, size: 20, color: p.muted)),
          ]),
        ),
      ),
    );
  }
}
