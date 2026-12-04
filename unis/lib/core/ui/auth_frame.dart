import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'icons.dart';
import '../../features/auth/presentation/community_proof.dart';

/// Wraps an auth or onboarding screen body. On the website at a wide window it becomes a split screen:
/// a brand panel on the left (logo, one clear promise, three reasons to join) and the form on the right.
/// On phones, native apps and narrow windows it returns [child] untouched, so the app keeps its own layout.
class AuthFrame extends StatelessWidget {
  const AuthFrame({
    super.key,
    required this.child,
    this.headline = 'Buy and sell on your campus, with people you can trust.',
    this.subline = 'The student marketplace for Malawi. Find what you need, sell what you do not.',
  });

  final Widget child;
  final String headline;
  final String subline;

  /// Below this width the split layout would squeeze the form, so the normal single column is used.
  static const double minSplitWidth = 960;

  static bool splitFor(BuildContext context) => kIsWeb && MediaQuery.sizeOf(context).width >= minSplitWidth;

  @override
  Widget build(BuildContext context) {
    if (!splitFor(context)) return _AuthBackdrop(child: child, footer: const _PhoneProof());
    final width = MediaQuery.sizeOf(context).width;
    // The brand panel takes 44% of the window, never narrower than 440 or wider than 720.
    final panelWidth = (width * 0.44).clamp(440.0, 720.0);
    return Row(
      children: [
        SizedBox(width: panelWidth, child: _BrandPanel(headline: headline, subline: subline)),
        Expanded(child: _AuthBackdrop(child: child)),
      ],
    );
  }
}

/// A very soft brand glow behind the form, tuned separately for light and dark so both look finished:
/// light gets a faint orange and navy wash on white, dark gets a deeper blue pool with a warm corner.
class _AuthBackdrop extends StatelessWidget {
  const _AuthBackdrop({required this.child, this.footer});

  final Widget child;

  /// Sits under the screen (phones and narrow windows), e.g. the community strip.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = context.palette;
    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: p.bg)),
        Positioned(
          top: -180,
          right: -140,
          child: IgnorePointer(
            child: Container(
              width: 420,
              height: 420,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [Brand.orange.withAlpha(dark ? 34 : 24), Brand.orange.withAlpha(0)]),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -200,
          left: -160,
          child: IgnorePointer(
            child: Container(
              width: 460,
              height: 460,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [(dark ? const Color(0xFF2F6FB5) : Brand.navy).withAlpha(dark ? 40 : 16), Colors.transparent]),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Column(children: [
            Expanded(child: child),
            if (footer != null) footer!,
          ]),
        ),
      ],
    );
  }
}

/// The community strip under auth and onboarding screens on phones. Hidden while the keyboard is open or the
/// window is short, so it never squeezes a form.
class _PhoneProof extends StatelessWidget {
  const _PhoneProof();

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.viewInsets.bottom > 0 || mq.size.height < 620) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: const Padding(
        padding: EdgeInsets.fromLTRB(Space.xl, Space.xs, Space.xl, Space.md),
        child: CommunityProofStrip(centered: true, avatarSize: 30),
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.headline, required this.subline});

  final String headline;
  final String subline;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    const onNavy = Colors.white;
    final soft = Colors.white.withAlpha(190);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = context.palette;
    return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark ? const [Color(0xFF16263A), Color(0xFF0F1B2B), Color(0xFF0A121D)] : const [Color(0xFF223D5C), Brand.navy, Color(0xFF14263A)],
          ),
          // In dark mode the panel meets a dark form, so a hairline keeps the seam clean.
          border: dark ? Border(right: BorderSide(color: p.border)) : null,
        ),
        child: Stack(
          children: [
            // The photo (drop a file at assets/images/auth_side.jpg). If it is missing or fails to load, the navy
            // gradient behind it simply shows, so the page never has a hole.
            Positioned.fill(
              child: Image.asset(
                'assets/images/auth_side.jpg',
                fit: BoxFit.cover,
                alignment: Alignment.center,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
            // Navy wash over the photo: light at the top so the picture reads, strong at the bottom and behind
            // the text so every word stays easy to read on any photo.
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x99223D5C), Color(0xCC1E3550), Color(0xF214263A)],
                    stops: [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),
            // One soft orange glow in the lower corner: the only decoration.
            Positioned(
              right: -140,
              bottom: -160,
              child: IgnorePointer(
                child: Container(
                  width: 460,
                  height: 460,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [Brand.orange.withAlpha(70), Brand.orange.withAlpha(0)]),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(builder: (context, box) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(56, 40, 56, 40),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight - 80),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const _Lockup(),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  headline,
                                  style: t.displaySmall?.copyWith(color: onNavy, fontWeight: AppType.heavy, height: 1.15, letterSpacing: -0.6),
                                ),
                                const SizedBox(height: 16),
                                Text(subline, style: t.bodyLarge?.copyWith(color: soft, height: 1.5)),
                                const SizedBox(height: 32),
                                const _RotatingPoints(),
                                const SizedBox(height: 28),
                                const CommunityProofStrip(onDark: true, avatarSize: 40),
                              ],
                            ),
                          ),
                        ),
                        // Keeps the message block vertically centred now that the footer line is gone.
                        const SizedBox.shrink(),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
    );
  }
}

/// The logo on the navy panel: always the light artwork, "Uni-" in white and "Shop" in the brand orange.
class _Lockup extends StatelessWidget {
  const _Lockup();

  @override
  Widget build(BuildContext context) {
    const mark = 40.0;
    final base = (context.text.headlineSmall ?? const TextStyle()).copyWith(fontSize: AppType.brand, fontWeight: AppType.heavy, height: 1.1, letterSpacing: -0.4);
    return Semantics(
      label: 'UNI-SHOP',
      header: true,
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Image.asset(
          'assets/images/logo_mark_dark.png',
          height: mark,
          width: mark * 720 / 431,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, __, ___) => const SizedBox(height: mark, width: mark * 720 / 431),
        ),
        const SizedBox(width: 10),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: 'Uni-', style: base.copyWith(color: Colors.white)),
            TextSpan(text: 'Shop', style: base.copyWith(color: Brand.orange)),
          ]),
          maxLines: 1,
          softWrap: false,
        ),
      ]),
    );
  }
}

class _PanelMessage {
  const _PanelMessage(this.icon, this.title, this.body);
  final String icon;
  final String title;
  final String body;
}

/// Cycles through three short messages (campus deals, chat with sellers, verified sellers) with small dots.
/// Rotates every five seconds, pauses while the pointer is over it, stays still when reduced motion is on,
/// and the dots can always be clicked.
class _RotatingPoints extends StatefulWidget {
  const _RotatingPoints();

  @override
  State<_RotatingPoints> createState() => _RotatingPointsState();
}

class _RotatingPointsState extends State<_RotatingPoints> {
  static const _messages = [
    _PanelMessage(AppIcons.tag, 'Campus deals', 'Browse listings from students at your own college and nearby ones.'),
    _PanelMessage(AppIcons.message, 'Chat with sellers', 'Chat in the app or move to WhatsApp when you are ready to meet.'),
    _PanelMessage(AppIcons.shieldCheck, 'Verified sellers', 'Look for the verified badge before you buy or book a service.'),
  ];

  Timer? _timer;
  int _index = 0;
  bool _hover = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (!context.reduceMotion) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!_hover && mounted) setState(() => _index = (_index + 1) % _messages.length);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _messages[_index];
    final still = context.reduceMotion;
    return MouseRegion(
      onEnter: (_) => _hover = true,
      onExit: (_) => _hover = false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSize(
            duration: still ? Duration.zero : const Duration(milliseconds: 240),
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: still ? Duration.zero : const Duration(milliseconds: 420),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(anim), child: child),
              ),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topLeft,
                children: [...previous, if (current != null) current],
              ),
              child: KeyedSubtree(
                key: ValueKey(_index),
                child: _Point(icon: m.icon, title: m.title, body: m.body),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var i = 0; i < _messages.length; i++)
                Semantics(
                  button: true,
                  selected: i == _index,
                  label: _messages[i].title,
                  excludeSemantics: true,
                  child: InkResponse(
                    radius: 16,
                    onTap: () => setState(() => _index = i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                      child: AnimatedContainer(
                        duration: still ? Duration.zero : const Duration(milliseconds: 240),
                        width: i == _index ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == _index ? Brand.orange : Colors.white.withAlpha(90),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.body});

  final String icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final radius = BorderRadius.circular(16);
    // Frosted glass: the photo behind is blurred a little and tinted, so the text stays crisp on top of it.
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white.withAlpha(26), borderRadius: radius, border: Border.all(color: Colors.white.withAlpha(46))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(12)),
                child: AppIcon(icon, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.titleMedium?.copyWith(color: Colors.white, fontWeight: AppType.strong)),
                    const SizedBox(height: 2),
                    Text(body, style: t.bodyMedium?.copyWith(color: Colors.white.withAlpha(200), height: 1.45)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
