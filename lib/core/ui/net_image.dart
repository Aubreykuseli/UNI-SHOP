import 'package:flutter/widgets.dart';

/// Every picture from the network goes through this widget (profile photos, covers, listing photos,
/// chat photos). Pictures are shown exactly as they were uploaded:
///  * no disk cache and no resizing or shrinking on the way in (a plain network image);
///  * a picture that fails to load is simply requested again (up to three times, a moment apart)
///    while the placeholder stays on screen, then [errorWidget] is shown.
class NetImage extends StatefulWidget {
  const NetImage({
    super.key,
    required this.imageUrl,
    this.fit,
    this.fadeInDuration = const Duration(milliseconds: 180),
    this.placeholder,
    this.errorWidget,
  });

  final String imageUrl;
  final BoxFit? fit;
  final Duration fadeInDuration;
  final Widget Function(BuildContext, String)? placeholder;
  final Widget Function(BuildContext, String, Object)? errorWidget;

  @override
  State<NetImage> createState() => _NetImageState();
}

class _NetImageState extends State<NetImage> {
  static const _retries = 3;

  int _attempt = 0;
  bool _scheduled = false;

  @override
  void didUpdateWidget(NetImage old) {
    super.didUpdateWidget(old);
    if (old.imageUrl != widget.imageUrl) {
      _attempt = 0;
      _scheduled = false;
    }
  }

  void _scheduleRetry() {
    if (_scheduled || _attempt >= _retries) return;
    _scheduled = true;
    Future<void>.delayed(Duration(milliseconds: 500 * (_attempt + 1)), () {
      if (!mounted) return;
      setState(() {
        _attempt++;
        _scheduled = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.imageUrl;
    return Image.network(
      url,
      key: ValueKey('$url#$_attempt'),
      fit: widget.fit,
      gaplessPlayback: false,
      frameBuilder: (context, child, frame, sync) {
        if (frame == null) return widget.placeholder?.call(context, url) ?? const SizedBox.expand();
        if (sync || widget.fadeInDuration == Duration.zero) return child;
        return AnimatedOpacity(opacity: 1, duration: widget.fadeInDuration, child: child);
      },
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return widget.placeholder?.call(context, url) ?? const SizedBox.expand();
      },
      errorBuilder: (context, error, stack) {
        if (_attempt < _retries) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleRetry());
          return widget.placeholder?.call(context, url) ?? const SizedBox.expand();
        }
        return widget.errorWidget?.call(context, url, error) ?? const SizedBox.expand();
      },
    );
  }
}
