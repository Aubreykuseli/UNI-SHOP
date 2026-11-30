import '../../core/ui/app_scaffold.dart';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import 'chat_repository.dart';
import 'voice_player.dart';
import '../../core/ui/net_image.dart';

/// "Today", "Yesterday" or the date, for the chips between days.
String dayLabel(DateTime t, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final diff = today.difference(DateTime(t.year, t.month, t.day)).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return shortDate(t);
}

String fileSizeLabel(int? bytes) {
  if (bytes == null) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String voiceTime(Duration d) {
  final s = d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Short type label for a document ("PDF", "DOCX").
String fileTypeLabel(ChatMessage m) {
  final name = m.fileName ?? '';
  final dot = name.lastIndexOf('.');
  if (dot > 0 && dot < name.length - 1) return name.substring(dot + 1).toUpperCase();
  return 'FILE';
}

String messageStatusLabel(ChatMessage m) {
  if (m.failed) return 'Not sent. Tap to try again';
  if (m.pending) return 'Sending';
  if (m.readAt != null) return 'Read';
  if (m.deliveredAt != null) return 'Delivered';
  return 'Sent';
}

/// WhatsApp ticks: one grey tick is sent (the other person is offline), two grey ticks are delivered
/// (their app is open but they have not read it), two blue ticks are read.
class MessageTicks extends StatelessWidget {
  const MessageTicks({super.key, required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = message;
    final String icon;
    final Color color;
    if (m.failed) {
      icon = AppIcons.alert;
      color = p.error;
    } else if (m.pending) {
      icon = AppIcons.clock;
      color = p.muted;
    } else if (m.readAt != null) {
      icon = AppIcons.checkCheck;
      color = Brand.readTick;
    } else if (m.deliveredAt != null) {
      icon = AppIcons.checkCheck;
      color = p.muted;
    } else {
      icon = AppIcons.check;
      color = p.muted;
    }
    return Semantics(label: messageStatusLabel(m), child: ExcludeSemantics(child: AppIcon(icon, size: 15, color: color, strokeWidth: m.readAt != null ? 2.4 : 2)));
  }
}

class DayChip extends StatelessWidget {
  const DayChip(this.time, {super.key});
  final DateTime time;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 4),
          decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(999)),
          child: Text(dayLabel(time), style: context.text.labelMedium?.copyWith(color: p.muted)),
        ),
      ),
    );
  }
}

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.tightBelow,
    required this.repo,
    this.onRetry,
    this.onLongPress,
  });

  final ChatMessage message;
  final bool mine;
  final bool tightBelow;
  final ChatRepository repo;
  final VoidCallback? onRetry;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = message;
    final bg = mine ? p.primary : p.surfaceAlt;
    final fg = mine ? p.onPrimary : p.ink;
    final media = m.isImage;
    final label = '${mine ? 'You' : 'They'} sent ${m.isText ? m.body ?? '' : m.preview}, ${clockTime(m.createdAt)}${mine ? ', ${messageStatusLabel(m)}' : ''}';

    Widget content;
    if (m.isImage) {
      content = _ImageContent(message: m, repo: repo);
    } else if (m.isVoice) {
      content = _VoiceContent(message: m, repo: repo, mine: mine);
    } else if (m.isFile) {
      content = _FileContent(message: m, repo: repo, mine: mine);
    } else {
      content = Text(m.body ?? '', style: context.text.bodyLarge?.copyWith(color: fg));
    }

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(top: tightBelow ? 2 : Space.sm),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: math.min(MediaQuery.sizeOf(context).width * 0.8, 420)),
          child: Column(
            crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Semantics(
                container: true,
                label: m.isText ? label : null,
                excludeSemantics: m.isText,
                child: GestureDetector(
                  onTap: m.failed ? onRetry : null,
                  onLongPress: onLongPress,
                  child: Container(
                    padding: media ? const EdgeInsets.all(4) : const EdgeInsets.symmetric(horizontal: Space.md + 2, vertical: Space.sm + 2),
                    decoration: BoxDecoration(color: bg, borderRadius: Radii.rLg),
                    child: content,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(clockTime(m.createdAt), style: context.text.bodySmall?.copyWith(fontSize: 11)),
                  if (mine) ...[const SizedBox(width: 4), MessageTicks(message: m)],
                  if (m.failed) ...[
                    const SizedBox(width: 6),
                    Text('Not sent. Tap to try again', style: context.text.bodySmall?.copyWith(fontSize: 11, color: p.error, fontWeight: FontWeight.w700)),
                  ],
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImageContent extends StatelessWidget {
  const _ImageContent({required this.message, required this.repo});
  final ChatMessage message;
  final ChatRepository repo;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = message;
    Widget box(Widget child) => ClipRRect(borderRadius: Radii.rMd, child: SizedBox(width: 240, height: 240, child: child));

    if (m.localBytes != null && m.imagePath == null) {
      return Semantics(
        label: 'Photo, sending',
        child: box(Stack(fit: StackFit.expand, children: [
          Image.memory(m.localBytes!, fit: BoxFit.cover),
          if (m.pending) Container(color: Colors.black38, alignment: Alignment.center, child: const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white))),
        ])),
      );
    }
    final path = m.imagePath;
    if (path == null) return box(Container(color: p.border));
    return FutureBuilder<String?>(
      future: repo.signedUrl(path),
      builder: (context, snap) {
        final url = snap.data;
        return Semantics(
          button: url != null,
          label: 'Photo. Tap to open',
          child: box(
            url == null
                ? Container(color: p.border, alignment: Alignment.center, child: snap.connectionState == ConnectionState.done ? AppIcon(AppIcons.image, color: p.muted) : const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4)))
                : GestureDetector(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ImageViewerScreen(url: url))),
                    child: NetImage(
                      imageUrl: url,
                      cacheKey: path, // the signed address changes, the photo does not
                      fit: BoxFit.cover,
                      memCacheWidth: 720,
                      placeholder: (_, __) => Container(color: p.border),
                      errorWidget: (_, __, ___) => Container(color: p.border, alignment: Alignment.center, child: AppIcon(AppIcons.image, color: p.muted)),
                    ),
                  ),
          ),
        );
      },
    );
  }
}

/// Full screen photo with pinch to zoom.
class ImageViewerScreen extends StatelessWidget {
  const ImageViewerScreen({super.key, required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: const AppIcon(AppIcons.x, color: Colors.white)),
      ),
      body: Center(child: InteractiveViewer(maxScale: 5, child: NetImage(imageUrl: url, fit: BoxFit.contain))),
    );
  }
}

class _FileContent extends StatefulWidget {
  const _FileContent({required this.message, required this.repo, required this.mine});
  final ChatMessage message;
  final ChatRepository repo;
  final bool mine;

  @override
  State<_FileContent> createState() => _FileContentState();
}

class _FileContentState extends State<_FileContent> {
  bool _opening = false;

  Future<void> _open() async {
    final path = widget.message.filePath;
    if (path == null || _opening) return;
    Haptic.tap();
    setState(() => _opening = true);
    try {
      final url = await widget.repo.signedUrl(path);
      if (url == null) throw const AppException('This document is not available right now. Check your connection and try again.');
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) throw const AppException('No app on this phone can open this document.');
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = widget.message;
    final fg = widget.mine ? p.onPrimary : p.ink;
    final sub = widget.mine ? p.onPrimary.withOpacity(0.78) : p.muted;
    final busy = m.pending || _opening;
    return Semantics(
      button: true,
      label: 'Document ${m.fileName ?? ''}, ${fileTypeLabel(m)}, ${fileSizeLabel(m.fileSize)}. Tap to open',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: m.pending ? null : _open,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 200, minHeight: 48),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: fg.withOpacity(0.12), borderRadius: Radii.rSm),
              alignment: Alignment.center,
              child: busy ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg)) : AppIcon(AppIcons.fileText, color: fg),
            ),
            const SizedBox(width: Space.md),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(m.fileName ?? 'Document', maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleMedium?.copyWith(color: fg, fontSize: 14.5)),
                const SizedBox(height: 2),
                Text('${fileTypeLabel(m)}${m.fileSize == null ? '' : '  ${fileSizeLabel(m.fileSize)}'}', style: context.text.bodySmall?.copyWith(color: sub)),
              ]),
            ),
            const SizedBox(width: Space.sm),
            AppIcon(AppIcons.download, size: 20, color: sub),
          ]),
        ),
      ),
    );
  }
}

class _VoiceContent extends StatelessWidget {
  const _VoiceContent({required this.message, required this.repo, required this.mine});
  final ChatMessage message;
  final ChatRepository repo;
  final bool mine;

  static const _bars = 30;

  List<double> _shape() {
    final r = math.Random(message.id.hashCode);
    return List.generate(_bars, (i) => 0.22 + r.nextDouble() * 0.78);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = mine ? p.onPrimary : p.primary;
    final player = VoicePlayer.instance;
    final total = Duration(milliseconds: message.durationMs ?? 0);
    final shape = _shape();
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final current = player.isCurrent(message.id);
        final playing = current && player.playing;
        final loading = current && player.loading;
        final len = (current && player.total != null && player.total!.inMilliseconds > 0) ? player.total! : total;
        final pos = current ? player.position : Duration.zero;
        final progress = len.inMilliseconds == 0 ? 0.0 : (pos.inMilliseconds / len.inMilliseconds).clamp(0.0, 1.0);
        final shown = current && (playing || pos > Duration.zero) ? pos : len;
        final unavailable = message.pending || message.failed || message.filePath == null;
        return SizedBox(
          width: 230,
          child: Row(children: [
            Semantics(
              button: true,
              label: playing ? 'Pause voice message' : 'Play voice message, ${voiceTime(total)}',
              child: SizedBox(
                width: 44,
                height: 44,
                child: Material(
                  color: p.accent,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: unavailable
                        ? null
                        : () async {
                            Haptic.tap();
                            try {
                              await player.toggle(message.id, () => repo.signedUrl(message.filePath!));
                            } catch (_) {
                              if (context.mounted) showAppSnack(context, 'This voice message could not be played. Check your connection and try again.', isError: true);
                            }
                          },
                    child: Center(
                      child: (message.pending || loading)
                          ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.onAccent))
                          : AppIcon(playing ? AppIcons.pause : AppIcons.play, size: 20, color: p.onAccent, filled: true),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                LayoutBuilder(builder: (context, box) {
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: !current ? null : (d) => player.seek(message.id, len * (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0)),
                    onHorizontalDragUpdate: !current ? null : (d) => player.seek(message.id, len * (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0)),
                    child: SizedBox(
                      height: 30,
                      child: CustomPaint(size: Size(box.maxWidth, 30), painter: _WavePainter(shape, progress, fg)),
                    ),
                  );
                }),
                Row(children: [
                  Text(voiceTime(shown), style: context.text.bodySmall?.copyWith(color: mine ? p.onPrimary.withOpacity(0.8) : p.muted, fontSize: 11)),
                  const Spacer(),
                  if (current)
                    InkWell(
                      onTap: () {
                        Haptic.tap();
                        player.cycleSpeed();
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        child: Text('${player.speed == player.speed.roundToDouble() ? player.speed.round() : player.speed}x', style: context.text.labelMedium?.copyWith(color: mine ? p.onPrimary : p.ink, fontWeight: FontWeight.w800)),
                      ),
                    ),
                ]),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.shape, this.progress, this.color);
  final List<double> shape;
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final n = shape.length;
    final gap = 2.0;
    final w = (size.width - gap * (n - 1)) / n;
    final on = Paint()..color = color;
    final off = Paint()..color = color.withOpacity(0.38);
    for (var i = 0; i < n; i++) {
      final h = math.max(4.0, size.height * shape[i]);
      final x = i * (w + gap);
      final rect = RRect.fromRectAndRadius(Rect.fromLTWH(x, (size.height - h) / 2, w, h), const Radius.circular(2));
      canvas.drawRRect(rect, (i + 1) / n <= progress ? on : off);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.progress != progress || old.color != color || old.shape != shape;
}

/// The other person is typing: three dots in a bubble at the bottom of the thread, shaped like
/// their messages. The dots stay still (and fully visible) when the phone asks for reduced motion.
class TypingBubble extends StatefulWidget {
  const TypingBubble({super.key, this.label = 'typing'});

  /// Read out to screen readers.
  final String label;

  @override
  State<TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<TypingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final still = context.reduceMotion;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(top: Space.sm),
        child: Semantics(
          liveRegion: true,
          label: widget.label,
          child: ExcludeSemantics(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: Space.md + 2, vertical: Space.md + 2),
              decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: Radii.rLg),
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Opacity(
                        opacity: still ? 0.7 : _dot(_c.value, i),
                        child: Container(width: 8, height: 8, decoration: BoxDecoration(color: p.muted, shape: BoxShape.circle)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Each dot fades up and down a third of a cycle after the one before it.
  double _dot(double t, int i) {
    final x = (t - i * 0.2) % 1.0;
    final wave = x < 0.5 ? x * 2 : (1 - x) * 2; // 0 to 1 and back
    return 0.3 + 0.7 * wave;
  }
}
