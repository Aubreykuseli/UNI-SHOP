import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/icons.dart';
import '../home/data/listings_repository.dart';

/// Auto-advancing carousel that pauses on touch, with a tappable thumbnail strip
/// and a full-screen zoomable viewer.
class ListingGallery extends StatefulWidget {
  const ListingGallery({super.key, required this.images, required this.thumbs});
  final List<String> images;
  final List<String> thumbs;

  @override
  State<ListingGallery> createState() => _ListingGalleryState();
}

class _ListingGalleryState extends State<ListingGallery> {
  final _page = PageController();
  Timer? _timer;
  int _index = 0;
  bool _touching = false;
  bool _fullscreen = false;
  final _repo = locator<ListingsRepository>();

  @override
  void initState() {
    super.initState();
    if (widget.images.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (_touching || _fullscreen || !mounted || !_page.hasClients || context.reduceMotion) return;
        _page.animateToPage((_index + 1) % widget.images.length, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  Widget _image(int i, {BoxFit fit = BoxFit.cover}) {
    final p = context.palette;
    final thumbUrl = i < widget.thumbs.length ? _repo.imageUrl(widget.thumbs[i]) : null;
    return CachedNetworkImage(
      imageUrl: _repo.imageUrl(widget.images[i]),
      fit: fit,
      fadeInDuration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
      placeholder: (_, __) => thumbUrl == null
          ? Container(color: p.surfaceAlt)
          : ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 12, sigmaY: 12), child: CachedNetworkImage(imageUrl: thumbUrl, fit: fit)),
      errorWidget: (_, __, ___) => Container(color: p.surfaceAlt, alignment: Alignment.center, child: AppIcon(AppIcons.image, size: 36, color: p.muted)),
    );
  }

  Future<void> _openFull() async {
    _fullscreen = true;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _FullScreenGallery(images: widget.images, initial: _index, repo: _repo),
    ));
    _fullscreen = false;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (widget.images.isEmpty) {
      return AspectRatio(aspectRatio: 1, child: Container(color: p.surfaceAlt, alignment: Alignment.center, child: AppIcon(AppIcons.image, size: 48, color: p.muted)));
    }
    return Column(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Stack(
            children: [
              Listener(
                onPointerDown: (_) => _touching = true,
                onPointerUp: (_) => _touching = false,
                onPointerCancel: (_) => _touching = false,
                child: PageView.builder(
                  controller: _page,
                  itemCount: widget.images.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (_, i) => Semantics(
                    button: true,
                    label: 'Photo ${i + 1} of ${widget.images.length}. Tap to view full screen.',
                    child: GestureDetector(onTap: _openFull, child: _image(i)),
                  ),
                ),
              ),
              Positioned(
                right: Space.md,
                bottom: Space.md,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 4),
                  decoration: BoxDecoration(color: p.ink.withOpacity(0.78), borderRadius: Radii.rSm),
                  child: Text('${_index + 1} / ${widget.images.length}', style: context.text.labelMedium?.copyWith(color: p.bg)),
                ),
              ),
            ],
          ),
        ),
        if (widget.images.length > 1)
          SizedBox(
            height: 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
              itemCount: widget.images.length,
              separatorBuilder: (_, __) => const SizedBox(width: Space.sm),
              itemBuilder: (_, i) => Semantics(
                button: true,
                selected: i == _index,
                label: 'Show photo ${i + 1}',
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: Radii.rSm,
                  onTap: () => _page.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                  child: Container(
                    width: 56,
                    decoration: BoxDecoration(borderRadius: Radii.rSm, border: Border.all(color: i == _index ? p.accent : p.border, width: i == _index ? 2.5 : 1)),
                    clipBehavior: Clip.antiAlias,
                    child: i < widget.thumbs.length ? CachedNetworkImage(imageUrl: _repo.imageUrl(widget.thumbs[i]), fit: BoxFit.cover) : Container(color: p.surfaceAlt),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _FullScreenGallery extends StatefulWidget {
  const _FullScreenGallery({required this.images, required this.initial, required this.repo});
  final List<String> images;
  final int initial;
  final ListingsRepository repo;

  @override
  State<_FullScreenGallery> createState() => _FullScreenGalleryState();
}

class _FullScreenGalleryState extends State<_FullScreenGallery> {
  late final PageController _c = PageController(initialPage: widget.initial);
  late int _i = widget.initial;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_i + 1} / ${widget.images.length}', style: context.text.labelLarge?.copyWith(color: Colors.white)),
        leading: IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: const AppIcon(AppIcons.x, color: Colors.white)),
      ),
      body: PageView.builder(
        controller: _c,
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() => _i = i),
        itemBuilder: (_, i) => InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: Center(child: CachedNetworkImage(imageUrl: widget.repo.imageUrl(widget.images[i]), fit: BoxFit.contain, placeholder: (_, __) => const CircularProgressIndicator())),
        ),
      ),
    );
  }
}
