import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';

/// Every picture from the network goes through this widget (profile photos, covers, listing photos,
/// chat photos). It behaves like [CachedNetworkImage] and adds what that widget lacks:
///  * when a picture fails to load (a dropped connection on mobile data, a half-downloaded file) it throws
///    the bad copy away and tries again, up to three times, instead of leaving an empty or black box;
///  * once the retries are used up it shows [errorWidget], and tapping nothing is needed: the next time the
///    screen is rebuilt it tries again from scratch.
class NetImage extends StatefulWidget {
  const NetImage({
    super.key,
    required this.imageUrl,
    this.fit,
    this.cacheKey,
    this.memCacheWidth,
    this.fadeInDuration = const Duration(milliseconds: 180),
    this.placeholder,
    this.errorWidget,
  });

  final String imageUrl;
  final BoxFit? fit;
  final String? cacheKey;
  final int? memCacheWidth;
  final Duration fadeInDuration;
  final Widget Function(BuildContext, String)? placeholder;
  final Widget Function(BuildContext, String, Object)? errorWidget;

  @override
  State<NetImage> createState() => _NetImageState();
}

class _NetImageState extends State<NetImage> {
  static const _maxRetries = 3;
  int _attempt = 0;
  bool _retrying = false;

  @override
  void didUpdateWidget(NetImage old) {
    super.didUpdateWidget(old);
    if (old.imageUrl != widget.imageUrl || old.cacheKey != widget.cacheKey) {
      _attempt = 0;
      _retrying = false;
    }
  }

  Future<void> _retry() async {
    if (_retrying || _attempt >= _maxRetries) return;
    _retrying = true;
    try {
      await CachedNetworkImage.evictFromCache(widget.imageUrl, cacheKey: widget.cacheKey);
    } catch (_) {}
    await Future<void>.delayed(Duration(milliseconds: 600 * (_attempt + 1)));
    if (!mounted) return;
    setState(() {
      _attempt++;
      _retrying = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      key: ValueKey('${widget.imageUrl}#$_attempt'),
      imageUrl: widget.imageUrl,
      cacheKey: widget.cacheKey,
      fit: widget.fit,
      memCacheWidth: widget.memCacheWidth,
      fadeInDuration: widget.fadeInDuration,
      placeholder: widget.placeholder,
      errorWidget: (context, url, error) {
        if (_attempt < _maxRetries) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _retry());
          // Keep showing the placeholder while the retry is pending, not the error picture.
          return widget.placeholder?.call(context, url) ?? const SizedBox.expand();
        }
        return widget.errorWidget?.call(context, url, error) ?? const SizedBox.expand();
      },
    );
  }
}
