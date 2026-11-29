import 'package:flutter/material.dart';

import '../../features/home/data/listings_repository.dart';
import '../theme/tokens.dart';
import 'feedback.dart';
import 'icons.dart';

/// "New listings" chip shown at the top of a list when fresh results arrived while the person was
/// reading further down. Tapping shows them and returns to the top. Put it in a [Stack] over the list.
class NewListingsPill extends StatelessWidget {
  const NewListingsPill({super.key, required this.feed, required this.onTap, this.label = 'New listings'});

  final ListingFeedController feed;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListenableBuilder(
      listenable: feed,
      builder: (context, _) {
        final show = feed.hasStaged && feed.holdUpdates;
        final instant = context.reduceMotion;
        return Align(
          alignment: Alignment.topCenter,
          child: IgnorePointer(
            ignoring: !show,
            child: AnimatedSlide(
              offset: show ? Offset.zero : const Offset(0, -2),
              duration: instant ? Duration.zero : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: show ? 1 : 0,
                duration: instant ? Duration.zero : const Duration(milliseconds: 180),
                child: Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: Semantics(
                    button: true,
                    label: '$label. Tap to show.',
                    excludeSemantics: true,
                    child: Material(
                      color: p.primary,
                      shape: const StadiumBorder(),
                      elevation: 2,
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () {
                          Haptic.tap();
                          onTap();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm + 2),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            AppIcon(AppIcons.arrowUp, size: 18, color: p.onPrimary),
                            const SizedBox(width: Space.sm),
                            Text(label, style: context.text.labelLarge?.copyWith(color: p.onPrimary)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
