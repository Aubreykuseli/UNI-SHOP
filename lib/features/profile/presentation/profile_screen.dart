import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/icons.dart';
import 'profile_tab.dart';
import '../../../core/ui/app_scaffold.dart';

/// The profile page, opened from the avatar in the top bar.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    session.addListener(_check);
  }

  void _check() {
    // Signing out from here returns to the root, which shows the sign in screen.
    if (!session.signedIn && mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  void dispose() {
    session.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AppScaffold(
      appBar: AppBar(
        title: Text('Profile', style: context.text.titleLarge),
        centerTitle: false,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: AppIcon(AppIcons.arrowLeft, color: p.ink),
        ),
      ),
      body: const ProfileTab(),
    );
  }
}
