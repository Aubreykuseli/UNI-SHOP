import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';
import '../utils/moderation.dart';
import 'icons.dart';

class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.initialValue,
    this.icon,
    this.hint,
    this.helper,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.autofillHints,
    this.maxLength,
    this.minLines,
    this.maxLines = 1,
    this.enabled = true,
    this.moderated = false,
    this.onFlagChanged,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.autofocus = false,
    this.controller,
    this.fieldKey,
  });

  final String label;
  final String? initialValue;
  final String? icon;
  final String? hint;
  final String? helper;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;
  final int? maxLength;
  final int? minLines;
  final int maxLines;
  final bool enabled;

  /// Runs the content filter live and reports flagged state so the surrounding
  /// screen can disable its submit button.
  final bool moderated;
  final ValueChanged<bool>? onFlagChanged;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final bool autofocus;
  final TextEditingController? controller;

  /// Lets a parent re-run this field's validator (for example a confirm field).
  final GlobalKey<FormFieldState<String>>? fieldKey;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _localHidden = widget.obscure;
  bool _flagged = false;

  @override
  void initState() {
    super.initState();
    if (widget.moderated && Moderation.isFlagged(widget.initialValue)) {
      _flagged = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onFlagChanged?.call(true));
    }
  }

  void _changed(String v) {
    if (widget.moderated) {
      final flagged = Moderation.isFlagged(v);
      if (flagged != _flagged) {
        setState(() => _flagged = flagged);
        widget.onFlagChanged?.call(flagged);
      }
    }
    widget.onChanged?.call(v);
  }

  @override
  Widget build(BuildContext context) {
    final group = PasswordVisibilityGroup.maybeOf(context);
    final hidden = widget.obscure && (group?.value ?? _localHidden);
    final p = context.palette;
    // Tall multi-line boxes: a centred prefix icon floats in the middle of the box, so the icon is
    // drawn separately and pinned beside the first line instead.
    final topIcon = widget.icon != null && !widget.obscure && (widget.maxLines > 1 || (widget.minLines ?? 1) > 1);
    final field = TextFormField(
      key: widget.fieldKey,
      controller: widget.controller,
      initialValue: widget.controller == null ? widget.initialValue : null,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      obscureText: hidden,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      textCapitalization: widget.textCapitalization,
      inputFormatters: widget.inputFormatters,
      autofillHints: widget.autofillHints,
      maxLength: widget.maxLength,
      minLines: widget.minLines,
      maxLines: widget.obscure ? 1 : widget.maxLines,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: _changed,
      onFieldSubmitted: widget.onSubmitted,
      validator: (v) {
        if (widget.moderated && Moderation.isFlagged(v)) return Moderation.message;
        return widget.validator?.call(v);
      },
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        helperText: widget.helper,
        helperMaxLines: 3,
        counterText: '',
        contentPadding: topIcon ? const EdgeInsets.fromLTRB(48, 16, Space.lg, 16) : null,
        prefixIcon: widget.icon == null || topIcon
            ? null
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.md + 2),
                child: AppIcon(widget.icon!, size: 20, color: p.muted),
              ),
        prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        suffixIcon: widget.obscure
            ? IconButton(
                tooltip: hidden ? 'Show password' : 'Hide password',
                onPressed: () {
                  // Inside a group, one toggle shows or hides every password field on the screen.
                  if (group != null) {
                    group.value = !group.value;
                  } else {
                    setState(() => _localHidden = !_localHidden);
                  }
                },
                icon: AppIcon(hidden ? AppIcons.eye : AppIcons.eyeOff, size: 20, color: p.muted),
              )
            : null,
      ),
    );
    if (!topIcon) return field;
    return Stack(children: [
      field,
      Positioned(
        left: Space.md + 2,
        top: 18,
        child: IgnorePointer(child: AppIcon(widget.icon!, size: 20, color: p.muted)),
      ),
    ]);
  }
}

/// Wrap a screen's form in this so the eye button on any password field shows or hides
/// every password field in it together (password and confirm password).
class PasswordVisibilityGroup extends StatefulWidget {
  const PasswordVisibilityGroup({super.key, required this.child});

  final Widget child;

  static ValueNotifier<bool>? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_PasswordScope>()?.notifier;

  @override
  State<PasswordVisibilityGroup> createState() => _PasswordVisibilityGroupState();
}

class _PasswordVisibilityGroupState extends State<PasswordVisibilityGroup> {
  final _hidden = ValueNotifier<bool>(true);

  @override
  void dispose() {
    _hidden.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PasswordScope(notifier: _hidden, child: widget.child);
}

class _PasswordScope extends InheritedNotifier<ValueNotifier<bool>> {
  const _PasswordScope({required ValueNotifier<bool> notifier, required super.child}) : super(notifier: notifier);
}
