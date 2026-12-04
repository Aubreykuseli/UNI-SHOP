import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/tokens.dart';
import '../../core/ui/feedback.dart';
import '../../core/ui/icons.dart';
import '../../core/ui/sheets.dart';

/// Opens the share sheet for a listing: WhatsApp, Facebook, Instagram, Copy link and the phone's own share menu.
/// [text] is the full message ("Check out ... on UNI-SHOP: link"), [url] is just the link.
/// [onShared] is called once when the person picks any option (used for analytics).
Future<void> showShareSheet(
  BuildContext context, {
  required String title,
  required String text,
  required String url,
  VoidCallback? onShared,
}) {
  return showAppSheet<void>(
    context: context,
    builder: (sheetContext) => ShareOptions(asSheet: true, host: context, title: title, text: text, url: url, onShared: onShared),
  );
}

/// Official brand colours.
abstract final class _ShareBrand {
  static const whatsapp = Color(0xFF25D366);
  static const facebook = Color(0xFF1877F2);
  static const instagramPink = Color(0xFFE1306C);
  static const instagramGradient = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xFFFEDA75), Color(0xFFFA7E1E), Color(0xFFD62976), Color(0xFF962FBF), Color(0xFF4F5BD5)],
  );
}

/// The share buttons (WhatsApp, Facebook, Instagram, Copy link, and More on phones only). Inside the share sheet ([asSheet] true) it
/// adds the heading and closes the sheet after a choice. On the website listing page it sits directly on the page
/// ([asSheet] false) so every button is visible without opening anything first.
class ShareOptions extends StatelessWidget {
  const ShareOptions({super.key, required this.host, required this.title, required this.text, required this.url, this.onShared, this.asSheet = false});

  final bool asSheet;

  /// The screen that opened the sheet: messages are shown on it, because the sheet itself is gone by then.
  final BuildContext host;
  final String title;
  final String text;
  final String url;
  final VoidCallback? onShared;

  Future<void> _close(BuildContext context) async {
    onShared?.call();
    if (asSheet && context.mounted) Navigator.of(context).pop();
  }

  Future<void> _open(BuildContext context, Uri uri, String failMessage) async {
    await _close(context);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && host.mounted) showAppSnack(host, failMessage, isError: true);
    } catch (_) {
      if (host.mounted) showAppSnack(host, failMessage, isError: true);
    }
  }

  Future<void> _whatsapp(BuildContext context) =>
      _open(context, Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'), 'WhatsApp could not be opened on this device.');

  Future<void> _facebook(BuildContext context) => _open(
        context,
        Uri.parse('https://www.facebook.com/sharer/sharer.php?u=${Uri.encodeComponent(url)}&quote=${Uri.encodeComponent(text)}'),
        'Facebook could not be opened on this device.',
      );

  /// Instagram has no link share address for posts, so the link is copied and Instagram is opened:
  /// the person pastes it in a story, a post or a message.
  Future<void> _instagram(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: url));
    await _close(context);
    if (host.mounted) showAppSnack(host, 'Link copied. Paste it in your Instagram story, post or message.');
    try {
      await launchUrl(Uri.parse('https://www.instagram.com/'), mode: LaunchMode.externalApplication);
    } catch (_) {/* the link is already copied */}
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: url));
    Haptic.success();
    await _close(context);
    if (host.mounted) showAppSnack(host, 'Link copied.');
  }

  Future<void> _more(BuildContext context) async {
    await _close(context);
    await Share.share(text, subject: title);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final p = context.palette;
    // The phone's own share menu does not exist in a browser, so the website never shows More.
    final showMore = !kIsWeb;
    final options = Wrap(
              alignment: WrapAlignment.start,
              spacing: Space.lg,
              runSpacing: Space.lg,
              children: [
                _ShareOption(
                  label: 'WhatsApp',
                  badge: const _Badge(color: _ShareBrand.whatsapp, child: _WhatsAppGlyph()),
                  onTap: () => _whatsapp(context),
                ),
                _ShareOption(
                  label: 'Facebook',
                  badge: const _Badge(color: _ShareBrand.facebook, child: _FacebookGlyph()),
                  onTap: () => _facebook(context),
                ),
                _ShareOption(
                  label: 'Instagram',
                  badge: const _Badge(gradient: _ShareBrand.instagramGradient, child: _InstagramGlyph()),
                  onTap: () => _instagram(context),
                ),
                _ShareOption(
                  label: 'Copy link',
                  badge: _Badge(color: p.ink, child: AppIcon(AppIcons.copy, color: p.surface, size: AppIconSize.xl)),
                  onTap: () => _copy(context),
                ),
                // The phone's own share menu does not exist in a browser, so the website has no More button.
                if (showMore)
                  _ShareOption(
                    label: 'More',
                    badge: _Badge(color: p.border, child: AppIcon(AppIcons.more, color: p.ink, size: AppIconSize.xl)),
                    onTap: () => _more(context),
                  ),
              ],
            );
    if (!asSheet) return options;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Share this listing', style: t.titleLarge),
            const SizedBox(height: Space.xs),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodyMedium?.copyWith(color: p.muted)),
            const SizedBox(height: Space.lg),
            options,
          ],
        ),
      ),
    );
  }
}

class _ShareOption extends StatelessWidget {
  const _ShareOption({required this.label, required this.badge, required this.onTap});

  final String label;
  final Widget badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    return Semantics(
      button: true,
      label: 'Share on $label',
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: () {
          Haptic.tap();
          onTap();
        },
        child: SizedBox(
          width: 68,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                badge,
                const SizedBox(height: Space.xs),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: t.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A round button in a brand colour (or the Instagram gradient).
class _Badge extends StatelessWidget {
  const _Badge({this.color, this.gradient, required this.child});

  final Color? color;
  final Gradient? gradient;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color, gradient: gradient),
      child: child,
    );
  }
}

class _FacebookGlyph extends StatelessWidget {
  const _FacebookGlyph();

  @override
  Widget build(BuildContext context) => const Text(
        'f',
        style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, height: 1.0, fontFamilyFallback: ['Arial', 'Roboto']),
      );
}

class _WhatsAppGlyph extends StatelessWidget {
  const _WhatsAppGlyph();

  @override
  Widget build(BuildContext context) => const SizedBox(width: 30, height: 30, child: CustomPaint(painter: _WhatsAppPainter()));
}

class _InstagramGlyph extends StatelessWidget {
  const _InstagramGlyph();

  @override
  Widget build(BuildContext context) => const SizedBox(width: 28, height: 28, child: CustomPaint(painter: _InstagramPainter()));
}

/// White speech bubble outline with a tail and a phone handset inside.
class _WhatsAppPainter extends CustomPainter {
  const _WhatsAppPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final center = Offset(w / 2, w / 2);
    final r = w * 0.43;
    // Circle with a gap at the bottom left where the tail comes out.
    final bubble = Path()
      ..addArc(Rect.fromCircle(center: center, radius: r), 2.2, 2 * 3.14159265 - 0.65);
    canvas.drawPath(bubble, stroke);
    final tail = Path()
      ..moveTo(w * 0.17, w * 0.97)
      ..lineTo(w * 0.22, w * 0.72)
      ..moveTo(w * 0.17, w * 0.97)
      ..lineTo(w * 0.42, w * 0.9);
    canvas.drawPath(tail, stroke);
    // Phone handset.
    final fill = Paint()..color = Colors.white;
    final phone = Path()
      ..moveTo(w * 0.34, w * 0.30)
      ..quadraticBezierTo(w * 0.27, w * 0.34, w * 0.32, w * 0.46)
      ..quadraticBezierTo(w * 0.42, w * 0.66, w * 0.62, w * 0.72)
      ..quadraticBezierTo(w * 0.74, w * 0.75, w * 0.76, w * 0.68)
      ..lineTo(w * 0.70, w * 0.60)
      ..quadraticBezierTo(w * 0.66, w * 0.57, w * 0.61, w * 0.61)
      ..quadraticBezierTo(w * 0.52, w * 0.58, w * 0.42, w * 0.46)
      ..quadraticBezierTo(w * 0.44, w * 0.40, w * 0.42, w * 0.37)
      ..close();
    canvas.drawPath(phone, fill);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// White rounded square, a lens circle and the small flash dot.
class _InstagramPainter extends CustomPainter {
  const _InstagramPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.09;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.06, w * 0.06, w * 0.88, w * 0.88), Radius.circular(w * 0.27)), stroke);
    canvas.drawCircle(Offset(w / 2, w / 2), w * 0.21, stroke);
    canvas.drawCircle(Offset(w * 0.74, w * 0.26), w * 0.05, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
