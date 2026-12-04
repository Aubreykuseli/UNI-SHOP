import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/di/service_locator.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/layout.dart';
import '../../core/ui/powered_by.dart';

/// Follows the light or dark theme. Shows the transparent logo mark with the app name,
/// so it reads on both backgrounds.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
  late final Animation<double> _fade = CurvedAnimation(parent: _c, curve: Curves.easeOut);
  late final Animation<double> _scale = Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Decode both logo files now so the mark is ready on the first frame, not part way through the fade.
    precacheImage(const AssetImage('assets/images/logo_mark.png'), context, onError: (e, _) => debugPrint('Splash: logo_mark.png failed: $e'));
    precacheImage(const AssetImage('assets/images/logo_mark_dark.png'), context, onError: (e, _) => debugPrint('Splash: logo_mark_dark.png failed: $e'));
    if (context.reduceMotion) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  Future<void> _run() async {
    await Future.wait([
      Future<void>.delayed(const Duration(milliseconds: 2200)),
      session.whenReady(),
    ]);
    if (mounted) widget.onDone();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final markHeight = (width * 0.34).clamp(110.0, 190.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: p.bg,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: FadeTransition(
                    opacity: _fade,
                    child: ScaleTransition(
                      scale: _scale,
                      child: BrandLockup(stacked: true, markHeight: markHeight, fontSize: (markHeight * 0.34).clamp(34.0, 60.0)),
                    ),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: Space.xl),
                child: PoweredBy(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
