import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/utils/errors.dart';
import '../../auth/data/profile_repository.dart';
import '../../auth/presentation/registration/verification_panel.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  Uint8List? _id;
  Uint8List? _selfie;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await locator<ProfileRepository>().submitVerification(idImage: _id!, selfie: _selfie!);
      await session.refreshProfile();
      if (!mounted) return;
      showAppSnack(context, 'Submitted. We will notify you when it is reviewed.');
      Navigator.of(context).pop();
    } catch (e, st) {
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'verification_submit');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
          icon: AppIcon(AppIcons.arrowLeft, color: p.ink),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: Space.sm),
                const AuthLogo(height: 96),
                const SizedBox(height: Space.lg),
                const ScreenHeading(
                  'Verify your identity',
                  centered: true,
                  subtitle: 'Add your ID and a selfie. A verified badge shows on your listings, chats and profile.',
                ),
                const SizedBox(height: Space.xl),
                VerificationPanel(
                  idImage: _id,
                  selfie: _selfie,
                  onId: (b) => setState(() => _id = b),
                  onSelfie: (b) => setState(() => _selfie = b),
                ),
                const SizedBox(height: Space.xl),
                if (_error != null) ...[InlineNotice(_error!), const SizedBox(height: Space.lg)],
                AppButton(
                  label: 'Submit for review',
                  loading: _busy,
                  onPressed: (_id != null && _selfie != null) ? _submit : null,
                ),
                const SizedBox(height: Space.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
