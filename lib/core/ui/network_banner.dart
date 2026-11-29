import 'package:flutter/material.dart';

import '../di/service_locator.dart';
import '../services/network_status.dart';
import '../theme/tokens.dart';
import 'icons.dart';

/// Thin strip under the top bar: "You are offline" while there is no connection, then a short
/// green "Back online". Announced to screen readers. Takes no space when everything is fine.
class NetworkBanner extends StatelessWidget {
  const NetworkBanner({super.key, this.safeTop = false});

  /// Keep clear of the status bar (for screens that have no app bar above this strip).
  final bool safeTop;

  static const _offline = Color(0xFF2D3748);
  static const _back = Color(0xFF1B7A46);

  @override
  Widget build(BuildContext context) {
    if (!locator.isRegistered<NetworkStatus>()) return const SizedBox.shrink();
    final net = locator<NetworkStatus>();
    return ListenableBuilder(
      listenable: net,
      builder: (context, _) {
        final offline = !net.online;
        final back = net.showBackOnline;
        final visible = offline || back;
        final reduce = MediaQuery.of(context).disableAnimations;
        return AnimatedSize(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !visible
              ? const SizedBox(width: double.infinity)
              : Semantics(
                  liveRegion: true,
                  container: true,
                  label: offline ? 'You are offline. Showing saved data.' : 'Back online',
                  child: ExcludeSemantics(
                    child: Container(
                      width: double.infinity,
                      color: offline ? _offline : _back,
                      padding: EdgeInsets.fromLTRB(Space.lg, (safeTop ? MediaQuery.paddingOf(context).top : 0) + 6, Space.lg, 6),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        AppIcon(offline ? AppIcons.wifiOff : AppIcons.check, size: 15, color: Colors.white),
                        const SizedBox(width: Space.sm),
                        Flexible(
                          child: Text(
                            offline ? 'You are offline. Showing saved data.' : 'Back online',
                            style: context.text.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
