import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/ui/icons.dart';
import '../../auth/data/models.dart';
import 'verification_screen.dart';

/// True when the signed in seller still needs to verify (never verified, or last attempt rejected).
bool needsVerification(Profile? profile) =>
    profile != null &&
    profile.isSeller &&
    (profile.verification == VerificationStatus.notVerified || profile.verification == VerificationStatus.rejected);

/// The "Get your verified badge" card. Used on the phone home screen and in the website left sidebar.
/// [onTap] lets the website open the page inside its content area; by default it pushes a route.
class VerifyCta extends StatelessWidget {
  const VerifyCta({super.key, required this.rejected, this.onTap});

  final bool rejected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: 'Verify your identity',
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: onTap ?? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const VerificationScreen())),
        child: Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.accent, width: 1.5)),
          child: Row(children: [
            AppIcon(AppIcons.shieldCheck, size: 28, color: p.link),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rejected ? 'Verification not approved' : 'Get your verified badge', style: context.text.titleMedium),
                const SizedBox(height: 2),
                Text(rejected ? 'Submit clearer photos to try again.' : 'Verified sellers earn more trust and more messages.', style: context.text.bodySmall),
              ]),
            ),
            AppIcon(AppIcons.chevronRight, color: p.muted),
          ]),
        ),
      ),
    );
  }
}
