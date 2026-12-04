import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/utils/moderation.dart';
import 'chat_bubbles.dart';
import 'voice_recorder.dart';
import '../../core/ui/sheets.dart';

/// The message box: emoji, text, attach and camera, and one round button that is the microphone when
/// the box is empty and Send when there is text, like WhatsApp. Tapping the microphone starts a voice
/// note; the bar then shows the time and live level, with Delete and Send.
class ChatComposer extends StatefulWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.emojiOpen,
    required this.onToggleEmoji,
    required this.onTextChanged,
    required this.onSend,
    required this.onCamera,
    required this.onGallery,
    required this.onDocument,
    required this.onVoice,
    required this.onRecordingChanged,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool emojiOpen;
  final VoidCallback onToggleEmoji;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onSend;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final VoidCallback onDocument;
  final ValueChanged<RecordedVoice> onVoice;
  final ValueChanged<bool> onRecordingChanged;

  @override
  State<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends State<ChatComposer> {
  final _recorder = VoiceRecorder();
  StreamSubscription<double>? _levelSub;
  Timer? _tick;
  bool _recording = false;
  Duration _elapsed = Duration.zero;
  final List<double> _levels = [];

  bool get _hasText => widget.controller.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _tick?.cancel();
    _levelSub?.cancel();
    if (_recording) widget.onRecordingChanged(false);
    _recorder.cancel().then((_) => _recorder.dispose());
    super.dispose();
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  Future<void> _startRecording() async {
    Haptic.toggle();
    final result = await _recorder.start();
    if (!mounted) return;
    if (result == VoiceStart.denied) {
      showAppSnack(context, 'Allow microphone access in your phone settings to send voice messages.', isError: true);
      return;
    }
    if (result == VoiceStart.failed) {
      showAppSnack(context, 'We could not start recording. Try again.', isError: true);
      return;
    }
    widget.focusNode.unfocus();
    setState(() {
      _recording = true;
      _elapsed = Duration.zero;
      _levels.clear();
    });
    widget.onRecordingChanged(true);
    _levelSub = _recorder.levels().listen((v) {
      if (!mounted) return;
      setState(() {
        _levels.add(v);
        if (_levels.length > 40) _levels.removeAt(0);
      });
    });
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final e = _recorder.elapsed;
      setState(() => _elapsed = e);
      if (e >= VoiceRecorder.maxDuration) _finish(send: true);
    });
  }

  Future<void> _finish({required bool send}) async {
    if (!_recording) return;
    Haptic.tap();
    _tick?.cancel();
    await _levelSub?.cancel();
    setState(() => _recording = false);
    widget.onRecordingChanged(false);
    if (!send) {
      await _recorder.cancel();
      return;
    }
    final voice = await _recorder.finish();
    if (!mounted) return;
    if (voice == null) {
      showAppSnack(context, 'That voice message was too short. Tap the microphone and speak, then tap Send.', isError: true);
      return;
    }
    widget.onVoice(voice);
  }

  Future<void> _attach() async {
    widget.focusNode.unfocus();
    final choice = await showAppSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.xl, Space.sm, Space.xl, Space.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (kIsWeb) ...[const SheetHeading(icon: AppIcons.paperclip, title: 'Attach'), const SizedBox(height: Space.lg)],
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _AttachOption(icon: AppIcons.camera, label: 'Camera', onTap: () => Navigator.pop(c, 'camera')),
              _AttachOption(icon: AppIcons.image, label: 'Photos', onTap: () => Navigator.pop(c, 'gallery')),
              _AttachOption(icon: AppIcons.fileText, label: 'Document', onTap: () => Navigator.pop(c, 'document')),
            ]),
          ]),
        ),
      ),
    );
    switch (choice) {
      case 'camera':
        widget.onCamera();
      case 'gallery':
        widget.onGallery();
      case 'document':
        widget.onDocument();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final flagged = Moderation.isFlagged(widget.controller.text);
    return Container(
      decoration: BoxDecoration(color: p.bg, border: Border(top: BorderSide(color: p.border))),
      padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.sm, Space.sm),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (flagged)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.sm),
            child: Align(alignment: Alignment.centerLeft, child: Text(Moderation.message, style: context.text.bodySmall?.copyWith(color: p.error, fontWeight: FontWeight.w700))),
          ),
        _recording ? _recordingBar(context) : _inputBar(context, flagged),
      ]),
    );
  }

  Widget _inputBar(BuildContext context, bool flagged) {
    final p = context.palette;
    final sendMode = _hasText;
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(
        child: Container(
          decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(26)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            IconButton(
              tooltip: widget.emojiOpen ? 'Show keyboard' : 'Emojis',
              onPressed: () {
                Haptic.tap();
                widget.onToggleEmoji();
              },
              icon: AppIcon(widget.emojiOpen ? AppIcons.keyboard : AppIcons.smile, color: p.muted),
            ),
            Expanded(
              child: TextField(
                controller: widget.controller,
                focusNode: widget.focusNode,
                minLines: 1,
                maxLines: 5,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                onChanged: widget.onTextChanged,
                decoration: const InputDecoration(
                  hintText: 'Message',
                  counterText: '',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            IconButton(tooltip: 'Attach a photo, document or file', onPressed: _attach, icon: AppIcon(AppIcons.paperclip, color: p.muted)),
            if (!sendMode) IconButton(tooltip: 'Take a photo', onPressed: widget.onCamera, icon: AppIcon(AppIcons.camera, color: p.muted)),
          ]),
        ),
      ),
      const SizedBox(width: Space.sm),
      _RoundAction(
        tooltip: sendMode ? 'Send' : 'Record a voice message',
        icon: sendMode ? AppIcons.send : AppIcons.mic,
        onPressed: sendMode ? (flagged ? null : () { Haptic.tap(); widget.onSend(); }) : _startRecording,
      ),
    ]);
  }

  Widget _recordingBar(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: false,
      label: 'Recording voice message, ${voiceTime(_elapsed)}',
      child: Row(children: [
        IconButton(tooltip: 'Delete recording', onPressed: () => _finish(send: false), icon: AppIcon(AppIcons.trash, color: p.error)),
        Container(width: 10, height: 10, decoration: BoxDecoration(color: p.error, shape: BoxShape.circle)),
        const SizedBox(width: Space.sm),
        Text(voiceTime(_elapsed), style: context.text.titleMedium),
        const SizedBox(width: Space.md),
        Expanded(
          child: SizedBox(
            height: 36,
            child: CustomPaint(painter: _LevelPainter(_levels, p.accent), size: Size.infinite),
          ),
        ),
        const SizedBox(width: Space.sm),
        _RoundAction(tooltip: 'Send voice message', icon: AppIcons.send, onPressed: () => _finish(send: true)),
      ]),
    );
  }
}

/// The round Send / microphone button. The icon always contrasts with its circle in light and dark mode,
/// including when the button is disabled (then it is a muted icon on a neutral circle, never navy on navy).
class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.tooltip, required this.icon, required this.onPressed});

  final String tooltip;
  final String icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onPressed != null;
    return SizedBox(
      width: 48,
      height: 48,
      child: IconButton.filled(
        tooltip: tooltip,
        style: IconButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          disabledBackgroundColor: p.surfaceAlt,
          disabledForegroundColor: p.muted,
          padding: EdgeInsets.zero,
        ),
        onPressed: onPressed,
        icon: AppIcon(icon, color: enabled ? p.onAccent : p.muted),
      ),
    );
  }
}

class _AttachOption extends StatelessWidget {
  const _AttachOption({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: () {
          Haptic.tap();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.all(Space.sm),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.surfaceAlt, border: Border.all(color: p.border)),
              alignment: Alignment.center,
              child: AppIcon(icon, color: p.ink),
            ),
            const SizedBox(height: Space.sm),
            Text(label, style: context.text.labelMedium),
          ]),
        ),
      ),
    );
  }
}

class _LevelPainter extends CustomPainter {
  _LevelPainter(this.levels, this.color);
  final List<double> levels;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 40;
    const gap = 2.0;
    final w = (size.width - gap * (bars - 1)) / bars;
    final paint = Paint()..color = color;
    final faint = Paint()..color = color.withOpacity(0.3);
    final start = bars - levels.length;
    for (var i = 0; i < bars; i++) {
      final idx = i - start;
      final v = idx >= 0 ? levels[idx] : 0.0;
      final h = 4 + v * (size.height - 4);
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(i * (w + gap), (size.height - h) / 2, w, h), const Radius.circular(2));
      canvas.drawRRect(r, idx >= 0 ? paint : faint);
    }
  }

  @override
  bool shouldRepaint(_LevelPainter old) => true;
}
