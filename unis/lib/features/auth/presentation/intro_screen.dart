import 'package:flutter/material.dart';

import '../../../core/services/auth_memory.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/app_scaffold.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/ui/motion.dart';
import 'community_proof.dart';

class _IntroPage {
  const _IntroPage(this.icon, this.title, this.body);
  final String icon;
  final String title;
  final String body;
}

const _pages = [
  _IntroPage(AppIcons.cap, 'Deals from your campus', 'Find books, gadgets, rooms and services from students at your own college and nearby ones.'),
  _IntroPage(AppIcons.message, 'Chat with sellers', 'Ask questions in the app, agree a meeting spot, then move to WhatsApp when you are ready.'),
  _IntroPage(AppIcons.shieldCheck, 'Verified sellers', 'A verified badge means the seller proved who they are. Look for it before you buy.'),
];

/// Shown once, the first time the app opens, before sign in: three swipeable screens with dots.
/// [onDone] runs when the person finishes or skips; [onGuest] lets them go straight to browsing.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onDone, required this.onGuest});

  final VoidCallback onDone;
  final VoidCallback onGuest;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final _controller = PageController();
  int _page = 0;

  bool get _last => _page == _pages.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish(VoidCallback then) async {
    await IntroSeen.mark();
    then();
  }

  void _next() {
    if (_last) {
      _finish(widget.onDone);
      return;
    }
    _controller.nextPage(
      duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppScaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.xl, Space.sm, Space.md, 0),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: _last ? 0 : 1,
                  child: TextButton(onPressed: _last ? null : () => _finish(widget.onDone), child: const Text('Skip')),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) {
                  Haptic.toggle();
                  setState(() => _page = i);
                },
                itemBuilder: (_, i) => _IntroPageView(page: _pages[i], active: i == _page),
              ),
            ),
            _Dots(count: _pages.length, current: _page),
            const SizedBox(height: Space.lg),
            const CommunityProofStrip(centered: true, avatarSize: 32),
            const SizedBox(height: Space.lg),
            ContentWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppButton(label: _last ? 'Get started' : 'Next', onPressed: _next),
                  const SizedBox(height: Space.xs),
                  TextButton(onPressed: () => _finish(widget.onGuest), child: const Text('Continue as guest')),
                ],
              ),
            ),
            const SizedBox(height: Space.lg),
          ],
        ),
      ),
    );
  }
}

class _IntroPageView extends StatelessWidget {
  const _IntroPageView({required this.page, required this.active});

  final _IntroPage page;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    return Center(
      child: SingleChildScrollView(
        child: ContentWidth(
          // A new key each time the page becomes active replays the staggered fade-in.
          child: Column(
            key: ValueKey(active),
            mainAxisSize: MainAxisSize.min,
            children: [
              Staggered(
                index: 0,
                child: Container(
                  width: 132,
                  height: 132,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.primary.withAlpha(24),
                    border: Border.all(color: p.primary.withAlpha(60)),
                  ),
                  child: AppIcon(page.icon, size: 56, color: p.primary, strokeWidth: 1.8),
                ),
              ),
              const SizedBox(height: Space.xxl),
              Staggered(index: 1, child: Semantics(header: true, child: Text(page.title, textAlign: TextAlign.center, style: t.displaySmall))),
              const SizedBox(height: Space.md),
              Staggered(index: 2, child: Text(page.body, textAlign: TextAlign.center, style: t.bodyLarge?.copyWith(color: p.muted, height: 1.5))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small page dots: the current one stretches into a pill in the accent colour.
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final still = context.reduceMotion;
    return Semantics(
      label: 'Page ${current + 1} of $count',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: still ? Duration.zero : const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == current ? 24 : 8,
              height: 8,
              decoration: BoxDecoration(color: i == current ? p.accent : p.border, borderRadius: BorderRadius.circular(4)),
            ),
        ],
      ),
    );
  }
}
