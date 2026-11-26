import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/buttons.dart';
import '../../../core/ui/feedback.dart';
import '../../../core/ui/icons.dart';
import '../../../core/ui/layout.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/image_pipeline.dart';
import '../../../core/utils/validators.dart';
import '../../auth/data/profile_repository.dart';
import '../../auth/presentation/registration/user_avatar.dart';

/// Edit your own profile and privacy settings.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _repo = locator<ProfileRepository>();
  final _profile = session.profile!;
  late String _name = _profile.fullName ?? '';
  late String _bio = _profile.bio ?? '';
  late String _shop = _profile.sellerDisplayName ?? '';
  late bool _showUniversity = _profile.showUniversity;
  late bool _allowRecs = _profile.allowRecommendations;
  Uint8List? _avatar;
  Uint8List? _cover;
  final Set<String> _flags = {};
  bool _busy = false;
  bool _picking = false;
  String? _error;

  void _flag(String k, bool f) => setState(() => f ? _flags.add(k) : _flags.remove(k));

  Future<void> _pick({required bool cover}) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: AppIcon(AppIcons.camera, color: c.palette.ink), title: Text('Take a photo', style: c.text.titleMedium), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: AppIcon(AppIcons.image, color: c.palette.ink), title: Text('Choose from gallery', style: c.text.titleMedium), onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    setState(() => _picking = true);
    try {
      final bytes = cover
          ? await ImagePipeline.pick(source, maxEdge: 1280, targetBytes: 200 * 1024)
          : await ImagePipeline.pick(source, maxEdge: 512, targetBytes: 90 * 1024, camera: CameraDevice.front);
      if (bytes != null && mounted) setState(() => cover ? _cover = bytes : _avatar = bytes);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _repo.updateMine({
        'full_name': _name.trim(),
        'bio': _bio.trim().isEmpty ? null : _bio.trim(),
        if (_profile.isSeller) 'seller_display_name': _shop.trim().isEmpty ? null : _shop.trim(),
        'show_university': _showUniversity,
        'allow_recommendations': _allowRecs,
      });
      if (_avatar != null) await _repo.uploadAvatar(_avatar!);
      if (_cover != null) await _repo.uploadCover(_cover!);
      await session.refreshProfile();
      if (!mounted) return;
      Haptic.success();
      Navigator.of(context).pop();
      showAppSnack(context, 'Profile updated.');
    } catch (e, st) {
      Haptic.error();
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'edit_profile');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final coverUrl = _repo.avatarUrl(_profile.coverPath);
    return Scaffold(
      appBar: AppBar(
        title: Text('Edit profile', style: context.text.titleLarge),
        leading: IconButton(tooltip: 'Back', onPressed: _busy ? null : () => Navigator.of(context).pop(), icon: AppIcon(AppIcons.arrowLeft, color: p.ink)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: ContentWidth(
            maxWidth: 560,
            child: Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: Space.lg),
                Text('Cover photo', style: context.text.titleMedium),
                const SizedBox(height: Space.sm),
                Semantics(
                  button: true,
                  label: 'Change cover photo',
                  child: InkWell(
                    borderRadius: Radii.rMd,
                    onTap: _picking ? null : () => _pick(cover: true),
                    child: ClipRRect(
                      borderRadius: Radii.rMd,
                      child: AspectRatio(
                        aspectRatio: 2.6,
                        child: _cover != null
                            ? Image.memory(_cover!, fit: BoxFit.cover)
                            : coverUrl != null
                                ? Image.network(coverUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: p.surfaceAlt))
                                : Container(color: p.surfaceAlt, alignment: Alignment.center, child: AppIcon(AppIcons.image, size: 32, color: p.muted)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: Space.xl),
                Row(children: [
                  UserAvatar(name: _name, path: _profile.avatarPath, bytes: _avatar, size: 76),
                  const SizedBox(width: Space.lg),
                  Expanded(child: AppButton(label: 'Change photo', variant: AppButtonVariant.outlined, expand: false, loading: _picking, leading: AppIcon(AppIcons.camera, size: 18, color: p.ink), onPressed: () => _pick(cover: false))),
                ]),
                const SizedBox(height: Space.xl),
                AppTextField(
                  label: 'Full name',
                  icon: AppIcons.user,
                  initialValue: _name,
                  textCapitalization: TextCapitalization.words,
                  validator: Validators.fullName,
                  moderated: true,
                  onFlagChanged: (f) => _flag('name', f),
                  onChanged: (v) => _name = v,
                ),
                const SizedBox(height: Space.lg),
                AppTextField(
                  label: 'Bio',
                  initialValue: _bio,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 300,
                  textCapitalization: TextCapitalization.sentences,
                  validator: Validators.bio,
                  moderated: true,
                  onFlagChanged: (f) => _flag('bio', f),
                  onChanged: (v) => _bio = v,
                ),
                if (_profile.isSeller) ...[
                  const SizedBox(height: Space.lg),
                  AppTextField(
                    label: 'Shop or display name',
                    icon: AppIcons.store,
                    initialValue: _shop,
                    maxLength: 40,
                    validator: (v) => Validators.required(v, 'A display name'),
                    moderated: true,
                    onFlagChanged: (f) => _flag('shop', f),
                    onChanged: (v) => _shop = v,
                  ),
                ],
                const SizedBox(height: Space.xl),
                Text('Privacy', style: context.text.titleLarge),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Show my university and campus', style: context.text.titleMedium),
                  subtitle: Text('Anyone viewing your profile can see where you study. Your listings still appear in your campus feed.', style: context.text.bodySmall),
                  value: _showUniversity,
                  onChanged: (v) {
                    Haptic.toggle();
                    setState(() => _showUniversity = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Allow recommendations', style: context.text.titleMedium),
                  subtitle: Text('People you have chatted with can recommend you. Turning this off hides the button.', style: context.text.bodySmall),
                  value: _allowRecs,
                  onChanged: (v) {
                    Haptic.toggle();
                    setState(() => _allowRecs = v);
                  },
                ),
                Text('Your phone number and email are never shown on your public profile.', style: context.text.bodySmall),
                if (_error != null) ...[const SizedBox(height: Space.lg), InlineNotice(_error!)],
                const SizedBox(height: Space.xl),
                AppButton(label: 'Save changes', loading: _busy, onPressed: _flags.isNotEmpty ? null : _save),
                const SizedBox(height: Space.xl),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
