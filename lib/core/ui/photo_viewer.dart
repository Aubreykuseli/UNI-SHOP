import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'icons.dart';
import 'net_image.dart';
import 'app_spinner.dart';

/// Opens a picture full screen, exactly as it was uploaded (never cropped), on a black background.
/// Pinch or scroll to zoom. An X in the top corner (or the Escape key, or the back button) closes it.
Future<void> showPhotoViewer(BuildContext context, {required String url, String? label}) {
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black,
    barrierDismissible: false,
    transitionDuration: const Duration(milliseconds: 160),
    reverseTransitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (_, __, ___) => _PhotoViewer(url: url, label: label),
    transitionsBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: child),
  ));
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.url, this.label});
  final String url;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop()},
      child: Focus(
        autofocus: true,
        child: Material(
          color: Colors.black,
          child: Stack(fit: StackFit.expand, children: [
            Semantics(
              image: true,
              label: label ?? 'Photo',
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 6,
                child: Center(
                  child: NetImage(
                    imageUrl: url,
                    fit: BoxFit.contain,
                    placeholder: (_, __) => Center(child: AppSpinner(color: Colors.white)),
                    errorWidget: (_, __, ___) => const Center(child: AppIcon(AppIcons.image, size: 40, color: Colors.white54)),
                  ),
                ),
              ),
            ),
            Positioned(
              top: top + 12,
              right: 12,
              child: Semantics(
                button: true,
                label: 'Close photo',
                excludeSemantics: true,
                child: Tooltip(
                  message: 'Close',
                  child: Material(
                    color: const Color(0xCC000000),
                    shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).maybePop(),
                      child: const SizedBox(width: 44, height: 44, child: Center(child: AppIcon(AppIcons.x, size: 22, color: Colors.white))),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Small round "enlarge" button that sits on top of a profile photo or cover photo.
class EnlargeButton extends StatelessWidget {
  const EnlargeButton({super.key, required this.onPressed, required this.tooltip, this.size = 34});
  final VoidCallback onPressed;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: const Color(0xB3000000),
          shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(width: size, height: size, child: Center(child: AppIcon(AppIcons.maximize, size: size * 0.5, color: Colors.white))),
          ),
        ),
      ),
    );
  }
}
