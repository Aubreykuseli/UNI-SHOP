import 'package:flutter/material.dart';
import '../../core/ui/icons.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/app_text_field.dart';
import '../../core/ui/buttons.dart';
import '../../core/ui/feedback.dart';
import '../../core/utils/errors.dart';
import '../auth/presentation/auth_helpers.dart';
import '../home/data/listings_repository.dart';
import '../../core/ui/sheets.dart';

const _reasons = {
  'spam': 'Spam or duplicate',
  'scam': 'Looks like a scam',
  'prohibited': 'Prohibited item or service',
  'offensive': 'Offensive content',
  'wrong_category': 'Wrong category',
  'other': 'Something else',
};

Future<void> showReportSheet(BuildContext context, {required String targetType, required String targetId, required String title}) async {
  if (!await requireAuth(context, reason: 'Create an account to report content.')) return;
  if (!context.mounted) return;
  await showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ReportForm(targetType: targetType, targetId: targetId, title: title),
  );
}

class _ReportForm extends StatefulWidget {
  const _ReportForm({required this.targetType, required this.targetId, required this.title});
  final String targetType;
  final String targetId;
  final String title;

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  String? _reason;
  String _details = '';
  bool _flagged = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await locator<ListingsRepository>().report(
        targetType: widget.targetType,
        targetId: widget.targetId,
        reason: _reason!,
        details: _details,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      showAppSnack(context, 'Thanks. Our team will review this report.');
    } catch (e, st) {
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'report');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(context).bottom + Space.xl),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SheetHeading(icon: AppIcons.flag, title: widget.title),
            const SizedBox(height: Space.md),
            RadioGroupLike(
              value: _reason,
              options: _reasons,
              onChanged: (v) => setState(() => _reason = v),
            ),
            const SizedBox(height: Space.md),
            AppTextField(
              label: 'Details (optional)',
              minLines: 2,
              maxLines: 4,
              maxLength: 500,
              moderated: true,
              onFlagChanged: (f) => setState(() => _flagged = f),
              onChanged: (v) => _details = v,
            ),
            if (_error != null) ...[const SizedBox(height: Space.md), InlineNotice(_error!)],
            const SizedBox(height: Space.lg),
            AppButton(label: 'Send report', loading: _busy, onPressed: (_reason == null || _flagged) ? null : _submit),
            const SizedBox(height: Space.sm),
            Text('Reports are private. The person you report is not told who reported them.', style: context.text.bodySmall?.copyWith(color: p.muted)),
          ],
        ),
      ),
    );
  }
}

/// Single choice list with large touch targets.
class RadioGroupLike extends StatelessWidget {
  const RadioGroupLike({super.key, required this.value, required this.options, required this.onChanged});
  final String? value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        for (final e in options.entries)
          Semantics(
            inMutuallyExclusiveGroup: true,
            checked: value == e.key,
            label: e.value,
            excludeSemantics: true,
            child: InkWell(
              borderRadius: Radii.rMd,
              onTap: () {
                Haptic.toggle();
                onChanged(e.key);
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: Row(children: [
                  Container(
                    height: 22,
                    width: 22,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: value == e.key ? p.primary : p.border, width: 2)),
                    alignment: Alignment.center,
                    child: value == e.key ? Container(height: 10, width: 10, decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle)) : null,
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(child: Text(e.value, style: context.text.bodyLarge)),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}
