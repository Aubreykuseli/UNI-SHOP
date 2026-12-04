import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';

/// Every picture from the network goes through this widget (profile photos, covers, listing photos,
/// chat photos). It behaves like [CachedNetworkImage] and adds what that widget lacks:
///  * when a picture fails to load (a dropped connection on mobile data, a busy server, a half-downloaded
///    file) it throws the bad copy away and tries again quickly, up to three times, while the loading
///    placeholder stays on screen, instead of leaving an empty or black box;
///  * after that it shows [errorWidget], and keeps trying quietly in the background (twice more, a few
///    seconds apart), so a picture that was only slow to arrive replaces the fallback by itself;
///  * it decodes the picture at the size it is shown (not at full size), which makes grids, avatars and
///    chat lists appear faster and use far less memory. Pass [memCacheWidth] to choose the size yourself.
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
  /// Quick retries while the placeholder is still showing.
  static const _fastRetries = 3;

  /// Slow retries after the fallback is already showing.
  static const _slowRetries = 2;

  int _attempt = 0;
  bool _retrying = false;
  Timer? _timer;

  @override
  void didUpdateWidget(NetImage old) {
    super.didUpdateWidget(old);
    if (old.imageUrl != widget.imageUrl || old.cacheKey != widget.cacheKey) {
      _timer?.cancel();
      _attempt = 0;
      _retrying = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _retry() async {
    if (_retrying || _attempt >= _fastRetries + _slowRetries) return;
    _retrying = true;
    try {
      await CachedNetworkImage.evictFromCache(widget.imageUrl, cacheKey: widget.cacheKey);
    } catch (_) {}
    if (!mounted) return;
    final delay = _attempt < _fastRetries ? Duration(milliseconds: 400 * (_attempt + 1)) : Duration(seconds: 5 * (_attempt - _fastRetries + 1));
    _timer = Timer(delay, () {
      if (!mounted) return;
      setState(() {
        _attempt++;
        _retrying = false;
      });
    });
  }

  Widget _image(int? decodeWidth) {
    return CachedNetworkImage(
      key: ValueKey('${widget.imageUrl}#$_attempt'),
      imageUrl: widget.imageUrl,
      cacheKey: widget.cacheKey,
      fit: widget.fit,
      memCacheWidth: decodeWidth,
      fadeInDuration: widget.fadeInDuration,
      placeholder: widget.placeholder,
      errorWidget: (context, url, error) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _retry());
        if (_attempt < _fastRetries) {
          // Keep showing the placeholder while the retry is pending, not the error picture.
          return widget.placeholder?.call(context, url) ?? const SizedBox.expand();
        }
        return widget.errorWidget?.call(context, url, error) ?? const SizedBox.expand();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.memCacheWidth != null) return _image(widget.memCacheWidth);
    return LayoutBuilder(builder: (context, box) {
      int? decode;
      if (box.maxWidth.isFinite && box.maxWidth > 0) {
        final px = box.maxWidth * MediaQuery.devicePixelRatioOf(context);
        // Rounded up to a step of 160 so small layout changes do not decode the same picture again.
        decode = ((px / 160).ceil() * 160).clamp(160, 1600).toInt();
      }
      return _image(decode);
    });
  }
}
