import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/icons.dart';

/// Searchable single choice list in a bottom sheet.
Future<T?> showSearchSheet<T>(
  BuildContext context, {
  required String title,
  required List<T> items,
  required String Function(T) labelOf,
  String? Function(T)? subtitleOf,
  T? selected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      var query = '';
      return StatefulBuilder(
        builder: (context, setState) {
          final p = context.palette;
          final filtered = items.where((i) {
            final hay = '${labelOf(i)} ${subtitleOf?.call(i) ?? ''}'.toLowerCase();
            return hay.contains(query.toLowerCase());
          }).toList();
          return SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.8,
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: context.text.titleLarge),
                        const SizedBox(height: Space.md),
                        TextField(
                          onChanged: (v) => setState(() => query = v),
                          decoration: InputDecoration(
                            hintText: 'Search',
                            prefixIcon: Padding(
                              padding: const EdgeInsets.all(Space.md + 2),
                              child: AppIcon(AppIcons.search, size: 20, color: p.muted),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(child: Text('No matches. Try another search.', style: context.text.bodyMedium))
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => const Divider(),
                            itemBuilder: (_, i) {
                              final item = filtered[i];
                              final sub = subtitleOf?.call(item);
                              return ListTile(
                                minVerticalPadding: Space.md,
                                contentPadding: const EdgeInsets.symmetric(horizontal: Space.xl),
                                title: Text(labelOf(item), style: context.text.titleMedium),
                                subtitle: sub == null ? null : Text(sub, style: context.text.bodySmall),
                                trailing: item == selected ? AppIcon(AppIcons.check, color: p.primary) : null,
                                onTap: () {
                                  Haptic.tap();
                                  Navigator.of(sheetContext).pop(item);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Form field that looks like an input and opens a searchable sheet.
class SelectField<T> extends FormField<T> {
  SelectField({
    super.key,
    required String label,
    required String icon,
    required T? value,
    required String Function(T) display,
    required Future<T?> Function(BuildContext) onOpen,
    required ValueChanged<T> onSelected,
    String? emptyError,
    bool enabled = true,
  }) : super(
          initialValue: value,
          validator: (v) => v == null ? (emptyError ?? 'Choose an option.') : null,
          builder: (state) {
            final context = state.context;
            final p = context.palette;
            final hasValue = value != null;
            return Semantics(
              button: true,
              label: hasValue ? '$label, ${display(value as T)}' : label,
              child: InkWell(
                borderRadius: Radii.rMd,
                onTap: !enabled
                    ? null
                    : () async {
                        final picked = await onOpen(context);
                        if (picked != null) {
                          onSelected(picked);
                          state.didChange(picked);
                        }
                      },
                child: InputDecorator(
                  isEmpty: !hasValue,
                  decoration: InputDecoration(
                    labelText: label,
                    errorText: state.errorText,
                    prefixIcon: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.md + 2),
                      child: AppIcon(icon, size: 20, color: p.muted),
                    ),
                    prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    suffixIcon: Padding(
                      padding: const EdgeInsets.all(Space.md + 2),
                      child: AppIcon(AppIcons.chevronDown, size: 20, color: p.muted),
                    ),
                  ),
                  child: Text(hasValue ? display(value as T) : '', style: context.text.bodyLarge),
                ),
              ),
            );
          },
        );
}
