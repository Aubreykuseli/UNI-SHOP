import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/tokens.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/icons.dart';
import '../../../../core/utils/errors.dart';
import '../../../../core/utils/image_pipeline.dart';
import '../../../../core/ui/sheets.dart';
import '../../../../core/ui/app_spinner.dart';

/// Capture or upload a government ID and a selfie. Used by the sign up wizard,
/// the seller upgrade flow and the standalone verification screen.
class VerificationPanel extends StatefulWidget {
  const VerificationPanel({super.key, required this.idImage, required this.selfie, required this.onId, required this.onSelfie});

  final Uint8List? idImage;
  final Uint8List? selfie;
  final ValueChanged<Uint8List> onId;
  final ValueChanged<Uint8List> onSelfie;

  @override
  State<VerificationPanel> createState() => _VerificationPanelState();
}

class _VerificationPanelState extends State<VerificationPanel> {
  bool _busy = false;

  Future<void> _pick({required bool isId}) async {
    final source = await showAppSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.md), child: SheetHeading(icon: isId ? AppIcons.idCard : AppIcons.camera, title: isId ? 'Add your ID photo' : 'Add a selfie')),
            ListTile(
              leading: AppIcon(AppIcons.camera, color: c.palette.ink),
              title: Text(isId ? 'Take a photo of your ID' : 'Take a selfie', style: c.text.titleMedium),
              onTap: () => Navigator.pop(c, ImageSource.camera),
            ),
            ListTile(
              leading: AppIcon(AppIcons.image, color: c.palette.ink),
              title: Text('Choose from gallery', style: c.text.titleMedium),
              onTap: () => Navigator.pop(c, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await ImagePipeline.pick(
        source,
        maxEdge: 1600,
        targetBytes: 450 * 1024,
        camera: isId ? CameraDevice.rear : CameraDevice.front,
      );
      if (bytes == null || !mounted) return;
      isId ? widget.onId(bytes) : widget.onSelfie(bytes);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Slot(
          title: 'Government ID',
          hint: 'National ID, passport or driver licence. All four corners visible.',
          icon: AppIcons.idCard,
          image: widget.idImage,
          busy: _busy,
          onTap: () => _pick(isId: true),
        ),
        const SizedBox(height: Space.lg),
        _Slot(
          title: 'Selfie',
          hint: 'Face the camera in good light. No hats or sunglasses.',
          icon: AppIcons.user,
          image: widget.selfie,
          busy: _busy,
          onTap: () => _pick(isId: false),
        ),
        const SizedBox(height: Space.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(AppIcons.lock, size: 18, color: context.palette.muted),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                'These photos are stored privately. Only you and the review team can see them.',
                style: context.text.bodySmall,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({required this.title, required this.hint, required this.icon, required this.image, required this.busy, required this.onTap});

  final String title;
  final String hint;
  final String icon;
  final Uint8List? image;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final done = image != null;
    return Semantics(
      button: true,
      label: done ? '$title added. Tap to replace.' : 'Add $title',
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: Radii.rMd,
        child: Container(
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(
            borderRadius: Radii.rMd,
            border: Border.all(color: done ? p.success : p.border, width: done ? 1.5 : 1),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: Radii.rSm,
                child: Container(
                  width: 76,
                  height: 76,
                  color: p.surfaceAlt,
                  alignment: Alignment.center,
                  child: done ? Image.memory(image!, fit: BoxFit.cover, width: 76, height: 76) : AppIcon(icon, size: 28, color: p.primary),
                ),
              ),
              const SizedBox(width: Space.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleMedium),
                    const SizedBox(height: 2),
                    Text(done ? 'Added. Tap to replace.' : hint, style: context.text.bodySmall),
                  ],
                ),
              ),
              if (busy)
                AppSpinner(size: 20)
              else
                AppIcon(done ? AppIcons.check : AppIcons.upload, size: 20, color: done ? p.success : p.muted),
            ],
          ),
        ),
      ),
    );
  }
}
