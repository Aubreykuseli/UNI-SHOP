import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/skeleton.dart';
import '../../../core/utils/formatters.dart';
import '../../listings/listing_detail_screen.dart';
import '../data/hero_listing.dart';
import '../data/listings_repository.dart';
import '../../../core/ui/listing_placeholder.dart';

/// Solid dark colours for the details panel and the controls. Fixed in both themes so text on top
/// of a photo always has the same strong contrast.
const _panel = Color(0xFF111B29);
const _onPanel = Color(0xFFFFFFFF);
const _onPanelMuted = Color(0xFFC3CCD8);
const _verifiedOnPanel = Color(0xFF5FD38D);

/// Card height for a given width, shared with the loading placeholder so Home does not jump.
double heroHeightFor(double width) => (width * 1.1).clamp(300.0, 440.0);

const _slideTime = Duration(seconds: 5);
const _slideMove = Duration(milliseconds: 350);

/// Large trending carousel at the top of Home.
///
/// Autoplay runs every 5 seconds and stops while the person touches it, while Home is not on
/// screen ([active] false, or another page covering it), while the app is in the background, and
/// by default when the phone asks for reduced motion or a screen reader is on (the pause button
/// then shows "play" and the person can start it). Only the slide on screen loads its photo; when
/// it has finished, the next photo is fetched, so photos never load in parallel.
class HeroCarousel extends StatefulWidget {
  const HeroCarousel({super.key, required this.items, this.active = true});

  final List<HeroListing> items;

  /// False when Home is not the selected tab.
  final bool active;

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _progress = AnimationController(vsync: this, duration: _slideTime);
  late final PageController _pages;

  /// Absolute page. With more than one slide the list loops, so this starts well inside it.
  late int _page;

  bool? _userChoice; // null until the person presses pause or play
  int _pointers = 0;
  bool _appResumed = true;
  bool _tickersOn = true;
  bool _reduceMotion = false;
  bool _screenReader = false;
  int _cacheWidth = 1080;
  final Set<int> _prefetched = {};

  int get _count => widget.items.length;
  int get _index => _page % _count;

  bool get _playing => _userChoice ?? !(_reduceMotion || _screenReader);

  bool get _running => _count > 1 && widget.active && _tickersOn && _appResumed && _playing && _pointers == 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _page = _count > 1 ? _count * 500 : 0;
    _pages = PageController(initialPage: _page);
    _progress.addStatusListener((s) {
      if (s == AnimationStatus.completed) _goTo(_page + 1);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefetchNext());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mq = MediaQuery.of(context);
    _reduceMotion = mq.disableAnimations;
    _screenReader = mq.accessibleNavigation;
    _tickersOn = TickerMode.of(context);
    _cacheWidth = (mq.size.width * mq.devicePixelRatio).round().clamp(480, 1280);
    _sync();
  }

  @override
  void didUpdateWidget(HeroCarousel old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      _sync();
      if (widget.active) _prefetchNext();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progress.dispose();
    _pages.dispose();
    super.dispose();
  }

  /// Starts or stops the 5 second timer. Stopping keeps the progress, so it continues where it left off.
  void _sync() {
    if (_running) {
      if (!_progress.isAnimating && _progress.status != AnimationStatus.completed) _progress.forward();
    } else {
      _progress.stop();
    }
  }

  void _goTo(int page) {
    if (!mounted || !_pages.hasClients) return;
    if (_reduceMotion) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(page, duration: _slideMove, curve: Curves.easeOutCubic);
    }
  }

  void _onPageChanged(int page) {
    setState(() => _page = page);
    _progress.value = 0;
    _sync();
    _prefetchNext();
  }

  void _togglePlay() {
    Haptic.tap();
    setState(() => _userChoice = !_playing);
    _sync();
  }

  void _step(int by) {
    Haptic.tap();
    _goTo(_page + by);
  }

  void _open(HeroListing item) {
    Haptic.tap();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ListingDetailScreen(listingId: item.listing.id)));
  }

  ImageProvider? _provider(int index) {
    final path = widget.items[index].photoPath;
    if (path == null) return null;
    return CachedNetworkImageProvider(locator<ListingsRepository>().imageUrl(path), maxWidth: _cacheWidth);
  }

  /// Waits for the slide on screen to finish loading, then fetches the next slide's photo once.
  Future<void> _prefetchNext() async {
    if (!mounted || _count < 2 || !widget.active || !_tickersOn || !_appResumed) return;
    final from = _page;
    final current = _provider(from % _count);
    final nextIndex = (from + 1) % _count;
    final next = _provider(nextIndex);
    if (next == null || _prefetched.contains(nextIndex)) return;
    if (current != null) {
      await precacheImage(current, context, onError: (_, __) {});
    }
    if (!mounted || _page != from) return; // the person moved on; the new slide asks again
    _prefetched.add(nextIndex);
    await precacheImage(next, context, onError: (_, __) {});
  }

  @override
  Widget build(BuildContext context) {
    final n = _count;
    if (n == 0) return const SizedBox.shrink();
    final multi = n > 1;
    return LayoutBuilder(builder: (context, box) {
      final height = heroHeightFor(box.maxWidth);
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3)),
        child: Semantics(
        container: true,
        label: 'Trending products and services',
        child: SizedBox(
          height: height,
          child: Listener(
            onPointerDown: (_) {
              _pointers++;
              _sync();
            },
            onPointerUp: (_) {
              _pointers = math.max(0, _pointers - 1);
              _sync();
            },
            onPointerCancel: (_) {
              _pointers = math.max(0, _pointers - 1);
              _sync();
            },
            child: ClipRRect(
              borderRadius: Radii.rLg,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    controller: _pages,
                    itemCount: multi ? null : 1,
                    onPageChanged: _onPageChanged,
                    itemBuilder: (context, page) {
                      final i = page % n;
                      return _Slide(
                        item: widget.items[i],
                        position: i + 1,
                        total: n,
                        cacheWidth: _cacheWidth,
                        onOpen: () => _open(widget.items[i]),
                      );
                    },
                  ),
                  if (multi) ...[
                    Positioned(
                      left: Space.md,
                      right: Space.md,
                      top: Space.md,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _ProgressPill(progress: _progress, count: n, index: _index, playing: () => _playing),
                          const Spacer(),
                          _RoundButton(
                            tooltip: _playing ? 'Pause slideshow' : 'Play slideshow',
                            icon: _playing ? AppIcons.pause : AppIcons.play,
                            onPressed: _togglePlay,
                          ),
                        ],
                      ),
                    ),
                    Positioned.fill(
                      child: Align(
                        alignment: const Alignment(0, -0.2),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _RoundButton(tooltip: 'Previous slide', icon: AppIcons.chevronLeft, onPressed: () => _step(-1)),
                              _RoundButton(tooltip: 'Next slide', icon: AppIcons.chevronRight, onPressed: () => _step(1)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ));
    });
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.tooltip, required this.icon, required this.onPressed});

  final String tooltip;
  final String icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: _panel,
        foregroundColor: _onPanel,
        fixedSize: const Size(44, 44),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      icon: AppIcon(icon, size: 22, color: _onPanel),
    );
  }
}

/// One thin segment per slide. Done slides are full, the current one fills over 5 seconds.
class _ProgressPill extends StatelessWidget {
  const _ProgressPill({required this.progress, required this.count, required this.index, required this.playing});

  final Animation<double> progress;
  final int count;
  final int index;
  final bool Function() playing;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
        decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(999)),
        child: AnimatedBuilder(
          animation: progress,
          builder: (context, _) {
            // Paused before it ever started (reduced motion): show the current segment full, so the position is clear.
            final current = (playing() || progress.value > 0) ? progress.value : 1.0;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) const SizedBox(width: Space.xs),
                  _Segment(fill: i < index ? 1 : (i == index ? current : 0)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.fill});
  final double fill;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 4,
      decoration: BoxDecoration(color: _onPanel.withOpacity(0.3), borderRadius: BorderRadius.circular(2)),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: fill.clamp(0.0, 1.0),
        child: Container(decoration: BoxDecoration(color: _onPanel, borderRadius: BorderRadius.circular(2))),
      ),
    );
  }
}

class _Slide extends StatelessWidget {
  const _Slide({required this.item, required this.position, required this.total, required this.cacheWidth, required this.onOpen});

  final HeroListing item;
  final int position;
  final int total;
  final int cacheWidth;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final listing = item.listing;
    final isService = listing.type == 'service';
    final typeLabel = isService ? 'Service' : 'Product';
    final price = listing.price == null ? 'Price on request' : formatMwk(listing.price!);
    final path = item.photoPath;
    final verified = listing.sellerVerified;
    final sellerText = item.sellerName ?? (verified ? 'Verified seller' : null);

    final spoken = [
      typeLabel,
      listing.title,
      price,
      if (item.sellerName != null) 'seller ${item.sellerName}',
      if (verified) 'verified seller',
      if (item.campus != null) item.campus!,
      'slide $position of $total',
    ].join(', ');

    return Semantics(
      button: true,
      label: spoken,
      excludeSemantics: true,
      onTap: onOpen,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onOpen,
          child: Stack(
            fit: StackFit.expand,
            children: [
              path == null
                  ? const ListingImagePlaceholder()
                  : CachedNetworkImage(
                      imageUrl: locator<ListingsRepository>().imageUrl(path),
                      fit: BoxFit.cover,
                      memCacheWidth: cacheWidth,
                      fadeInDuration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
                      placeholder: (_, __) => const Skeleton(radius: 0),
                      errorWidget: (_, __, ___) => const ListingImagePlaceholder(),
                    ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: double.infinity,
                  color: _panel,
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 3),
                            decoration: BoxDecoration(color: Brand.orange, borderRadius: Radii.rSm),
                            child: Text(typeLabel, style: context.text.labelMedium?.copyWith(color: Brand.navy, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Text(
                              price,
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleMedium?.copyWith(color: Brand.orange, fontWeight: FontWeight.w800, fontSize: 18),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.sm),
                      Text(
                        listing.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleLarge?.copyWith(color: _onPanel, fontWeight: FontWeight.w800, height: 1.2),
                      ),
                      if (sellerText != null) ...[
                        const SizedBox(height: Space.sm),
                        Row(children: [
                          if (verified) ...[AppIcon(AppIcons.shieldCheck, size: 16, color: _verifiedOnPanel), const SizedBox(width: Space.xs)],
                          Expanded(
                            child: Text(sellerText, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodyMedium?.copyWith(color: _onPanel, fontWeight: FontWeight.w600)),
                          ),
                        ]),
                      ],
                      if (item.campus != null) ...[
                        const SizedBox(height: 2),
                        Row(children: [
                          AppIcon(AppIcons.mapPin, size: 15, color: _onPanelMuted),
                          const SizedBox(width: Space.xs),
                          Expanded(
                            child: Text(item.campus!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: _onPanelMuted)),
                          ),
                        ]),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Same size as the carousel, shown while trending listings load.
class HeroCarouselSkeleton extends StatelessWidget {
  const HeroCarouselSkeleton({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Skeleton(height: heroHeightFor(box.maxWidth), radius: Radii.lg),
      );
}
