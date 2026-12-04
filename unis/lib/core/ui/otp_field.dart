import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_config.dart';
import '../theme/tokens.dart';

/// Six digit code input. One real text field sits on top of six display boxes,
/// so paste, autofill and the number pad all work.
class OtpField extends StatefulWidget {
  const OtpField({super.key, required this.onChanged, this.errorText, this.autofocus = true, this.enabled = true});

  final ValueChanged<String> onChanged;
  final String? errorText;
  final bool autofocus;
  final bool enabled;

  @override
  State<OtpField> createState() => _OtpFieldState();
}

class _OtpFieldState extends State<OtpField> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = _controller.text;
    const length = AppConfig.codeLength;
    final hasError = widget.errorText != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: 'Verification code, $length digits',
          textField: true,
          child: Stack(
            children: [
              Row(
                children: List.generate(length, (i) {
                  final filled = i < text.length;
                  final active = _focus.hasFocus && i == text.length.clamp(0, length - 1);
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i == length - 1 ? 0 : Space.sm),
                      child: Container(
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: Radii.rMd,
                          border: Border.all(
                            color: hasError ? p.error : (active ? p.primary : p.border),
                            width: active || hasError ? 2 : 1,
                          ),
                        ),
                        child: Text(filled ? text[i] : '', style: context.text.headlineSmall),
                      ),
                    ),
                  );
                }),
              ),
              Positioned.fill(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  autofocus: widget.autofocus,
                  enabled: widget.enabled,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(length)],
                  style: const TextStyle(color: Colors.transparent),
                  cursorColor: Colors.transparent,
                  showCursor: false,
                  enableInteractiveSelection: false,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    counterText: '',
                  ),
                  onChanged: widget.onChanged,
                ),
              ),
            ],
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: Space.sm),
          Text(widget.errorText!, style: context.text.bodySmall?.copyWith(color: p.error, fontWeight: FontWeight.w700)),
        ],
      ],
    );
  }
}
