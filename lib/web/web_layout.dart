import 'package:flutter/material.dart';

import '../core/theme/tokens.dart';

import '../features/home/data/listings_repository.dart';

/// Sizes used by the web layout.
abstract final class WebBreakpoints {
  /// Below this width the phone layout (bottom bar) is used, even on the web.
  static const double tablet = 720;

  /// From this width the right sidebar and the full top links appear.
  static const double desktop = 1100;

  /// The whole shell is centered and never wider than this.
  static const double maxShellWidth = 1680;

  static const double leftWide = 264 * kWebCompact;
  static const double leftRail = 76 * kWebCompact;
  static const double right = 320 * kWebCompact;
  static const double navHeight = 68 * kWebCompact;
}

enum WebTier { tablet, desktop }

/// Placed above the pages inside the web shell. Screens use [embedded] to drop their own top bar
/// (the shell already has one) and to add the site footer.
class WebEmbed extends InheritedWidget {
  const WebEmbed({super.key, required this.tier, required super.child});

  final WebTier tier;

  static WebTier? tierOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<WebEmbed>()?.tier;

  static bool embedded(BuildContext context) => tierOf(context) != null;

  @override
  bool updateShouldNotify(WebEmbed oldWidget) => oldWidget.tier != tier;
}

/// What the top bar, sidebars and footer can ask the shell to do.
class WebActions {
  const WebActions({
    required this.select,
    required this.post,
    required this.open,
    required this.openAuthed,
    required this.search,
  });

  /// Shows a main tab: 0 Home, 1 Browse, 3 Messages, 4 Sellers. Asks guests to sign in where needed.
  final Future<void> Function(int tab) select;

  /// Starts the posting flow.
  final Future<void> Function() post;

  /// Closes pages on top of the current tab and opens [page] in the content area.
  final void Function(Widget page) open;

  /// Same as [open] but asks guests to sign in first, with [reason].
  final Future<void> Function(Widget page, String reason) openAuthed;

  /// Opens search results for [filters].
  final void Function(ListingFilters filters, {String? title, bool autofocus}) search;
}
