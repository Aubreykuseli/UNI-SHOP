import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../features/home/presentation/home_shell.dart';
import 'web_layout.dart';
import 'web_shell.dart';

/// Phones (and every native build) keep the bottom bar layout. On the web, windows 720px and wider
/// get the website layout with top bar and sidebars.
class AdaptiveShell extends StatelessWidget {
  const AdaptiveShell({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return const HomeShell();
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= WebBreakpoints.tablet ? const WebShell() : const HomeShell(),
    );
  }
}
