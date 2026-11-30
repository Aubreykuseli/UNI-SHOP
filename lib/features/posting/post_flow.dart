import 'package:flutter/material.dart';

import '../../core/di/service_locator.dart';
import '../auth/presentation/auth_helpers.dart';
import '../auth/presentation/registration/registration_controller.dart';
import '../auth/presentation/registration/registration_screen.dart';
import 'post_wizard_screen.dart';

/// Whether the signed in person can already post.
bool get canPostListings => session.profile?.isSeller ?? false;

/// The one way every "Post a listing" button starts: asks guests to sign in, sends buyers to seller
/// setup, and opens the posting steps for sellers. Returns true when a listing was posted.
Future<bool> startPosting(BuildContext context) async {
  if (!await requireAuth(context, reason: 'Create an account to post products and services.')) return false;
  if (!context.mounted) return false;
  if (!canPostListings) {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RegistrationScreen(mode: WizardMode.sellerUpgrade)));
    return false;
  }
  final posted = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const PostWizardScreen()));
  return posted == true;
}
