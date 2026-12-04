import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../../core/ui/web_back.dart';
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
import '../../../core/ui/app_scaffold.dart';
import '../../../core/config/app_config.dart';
import '../../../core/ui/skeleton.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient, UserAttributes;
import '../../auth/data/auth_repository.dart';
import '../../auth/data/catalog_repository.dart';
import '../../auth/data/models.dart';
import '../../auth/presentation/registration/password_strength_meter.dart';
import '../../auth/presentation/registration/pickers.dart';
import '../../auth/presentation/registration/registration_controller.dart';
import '../../auth/presentation/registration/verification_panel.dart';
import '../../auth/presentation/registration/wizard_steps.dart';
import '../../../core/ui/sheets.dart';
import '../../../core/ui/app_spinner.dart';
import '../../../core/utils/text_case.dart';

/// Edit your own profile and privacy settings.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> with SingleTickerProviderStateMixin {
  static const _tabNames = ['Profile', 'Account', 'Selling', 'Privacy'];
  // One form per tab so each tab validates on its own and the screen can jump to the one with a problem.
  final _formKeys = List.generate(_tabNames.length, (_) => GlobalKey<FormState>());
  late final TabController _tabs = TabController(length: _tabNames.length, vsync: this);
  final _repo = locator<ProfileRepository>();
  final _profile = session.profile!;
  final _client = locator<SupabaseClient>();
  late String _name = _profile.fullName ?? '';
  late String _bio = _profile.bio ?? '';
  late String _username = _profile.username ?? '';
  late String _phone = _profile.phone ?? '';
  late Gender? _gender = _profile.gender;
  late DateTime? _dob = _profile.dateOfBirth;
  late final String _origEmail = _client.auth.currentUser?.email ?? '';
  late String _email = _origEmail;
  String _password = '';
  String _confirm = '';
  final _confirmKey = GlobalKey<FormFieldState<String>>();
  late Future<List<College>> _colleges = locator<CatalogRepository>().colleges();
  College? _college;
  Campus? _campus;
  bool _collegeInit = false;
  late final RegistrationController _c = RegistrationController(
    mode: WizardMode.social,
    auth: locator<AuthRepository>(),
    profiles: _repo,
    session: session,
  )
    ..role = _profile.role
    ..sellerName = _profile.sellerDisplayName ?? ''
    ..sellerWhatsapp = _profile.sellerWhatsapp ?? ''
    ..sellerArea = _profile.sellerMeetingArea ?? ''
    ..sellerCategoryIds.addAll(_profile.sellerCategoryIds);
  late bool _showUniversity = _profile.showUniversity;
  late bool _allowRecs = _profile.allowRecommendations;
  Uint8List? _avatar;
  Uint8List? _cover;

  /// The saved photo was removed on this screen (the screen keeps the profile it opened with).
  bool _avatarRemoved = false;
  bool _coverRemoved = false;
  final Set<String> _flags = {};
  bool _busy = false;
  bool _picking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (mounted) setState(() {});
    });
    _tabs.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _c.dispose();
    super.dispose();
  }

  void _initCollege(List<College> all) {
    if (_collegeInit) return;
    _collegeInit = true;
    for (final x in all) {
      if (x.id == _profile.collegeId) {
        _college = x;
        for (final k in x.campuses) {
          if (k.id == _profile.campusId) _campus = k;
        }
      }
    }
  }

  void _flag(String k, bool f) => setState(() => f ? _flags.add(k) : _flags.remove(k));

  /// True when there is a photo to remove: a new one chosen on this screen or a saved one.
  bool _hasPhoto({required bool cover}) => cover
      ? (_cover != null || (_profile.coverPath != null && !_coverRemoved))
      : (_avatar != null || (_profile.avatarPath != null && !_avatarRemoved));

  Future<void> _pick({required bool cover}) async {
    final hasPhoto = _hasPhoto(cover: cover);
    final choice = await showAppSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.md), child: SheetHeading(icon: AppIcons.camera, title: cover ? 'Cover photo' : 'Profile photo')),
          ListTile(leading: AppIcon(AppIcons.camera, color: c.palette.ink), title: Text('Take a photo', style: c.text.titleMedium), onTap: () => Navigator.pop(c, 'camera')),
          ListTile(leading: AppIcon(AppIcons.image, color: c.palette.ink), title: Text('Choose from gallery', style: c.text.titleMedium), onTap: () => Navigator.pop(c, 'gallery')),
          if (hasPhoto)
            ListTile(
              leading: AppIcon(AppIcons.trash, color: c.palette.error),
              title: Text(cover ? 'Remove cover photo' : 'Remove profile photo', style: c.text.titleMedium?.copyWith(color: c.palette.error)),
              onTap: () => Navigator.pop(c, 'remove'),
            ),
        ]),
      ),
    );
    if (choice == null) return;
    if (choice == 'remove') {
      await _removePhoto(cover: cover);
      return;
    }
    final source = choice == 'camera' ? ImageSource.camera : ImageSource.gallery;
    setState(() => _picking = true);
    try {
      final bytes = cover
          ? await ImagePipeline.pick(source, maxEdge: 1280, targetBytes: 200 * 1024)
          : await ImagePipeline.pick(source, maxEdge: 512, targetBytes: 90 * 1024, camera: CameraDevice.front);
      if (bytes != null && mounted) {
        setState(() {
          if (cover) {
            _cover = bytes;
            _coverRemoved = false;
          } else {
            _avatar = bytes;
            _avatarRemoved = false;
          }
        });
      }
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  /// Removes the photo. One that was only chosen on this screen is just dropped; a saved one is removed on the
  /// server right away (the profile then shows initials, or the plain cover colour).
  Future<void> _removePhoto({required bool cover}) async {
    final saved = cover ? (_profile.coverPath != null && !_coverRemoved) : (_profile.avatarPath != null && !_avatarRemoved);
    if (!saved) {
      setState(() => cover ? _cover = null : _avatar = null);
      return;
    }
    setState(() => _picking = true);
    try {
      if (cover) {
        await _repo.removeCover();
      } else {
        await _repo.removeAvatar();
      }
      await session.refreshProfile();
      if (!mounted) return;
      Haptic.success();
      setState(() {
        if (cover) {
          _cover = null;
          _coverRemoved = true;
        } else {
          _avatar = null;
          _avatarRemoved = true;
        }
      });
      showAppSnack(context, cover ? 'Cover photo removed.' : 'Profile photo removed.');
    } catch (e, st) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
      reportError(e, st, where: 'remove_photo');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    int? firstBad;
    for (var i = 0; i < _formKeys.length; i++) {
      final ok = _formKeys[i].currentState?.validate() ?? true;
      if (!ok) firstBad ??= i;
    }
    if (firstBad != null) {
      _tabs.animateTo(firstBad);
      setState(() => _error = 'Fix the highlighted fields in the ${_tabNames[firstBad!]} tab.');
      Haptic.error();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final username = _username.trim().toLowerCase();
      if (username != _profile.username) {
        final free = await locator<AuthRepository>().usernameAvailable(username);
        if (!free) throw const AppException('That username is taken. Try another.');
      }
      final seller = _c.role == AppRole.seller;
      await _repo.updateMine({
        'full_name': properName(_name),
        'username': username,
        'phone': Validators.normalizePhone(_phone) ?? _phone,
        'gender': _gender!.wire,
        'date_of_birth': dateOnly(_dob!),
        'college_id': _college!.id,
        'campus_id': _campus!.id,
        'bio': _bio.trim().isEmpty ? null : _bio.trim(),
        'role': (_c.role ?? _profile.role ?? AppRole.buyer).name,
        if (seller) ...?_c.sellerDetails?.toProfileMap(),
        'show_university': _showUniversity,
        'allow_recommendations': _allowRecs,
      });
      if (_avatar != null) await _repo.uploadAvatar(_avatar!);
      if (_cover != null) await _repo.uploadCover(_cover!);
      var verifyFailed = false;
      if (_c.role == AppRole.seller && _canVerify && _c.hasVerificationPhotos) {
        try {
          await _repo.submitVerification(idImage: _c.idImage!, selfie: _c.selfie!);
        } catch (e, st) {
          verifyFailed = true;
          reportError(e, st, where: 'edit_profile_verification');
        }
      }
      final newEmail = _email.trim().toLowerCase();
      final emailChanged = newEmail.isNotEmpty && newEmail != _origEmail.toLowerCase();
      if (emailChanged) await _client.auth.updateUser(UserAttributes(email: newEmail));
      if (_password.isNotEmpty) await _client.auth.updateUser(UserAttributes(password: _password));
      await session.refreshProfile();
      if (!mounted) return;
      Haptic.success();
      // Stay on this screen: the saved photos now come from the server copy.
      setState(() {
        if (_avatar != null) _avatar = null;
        if (_cover != null) _cover = null;
        _error = null;
      });
      showAppSnack(context, verifyFailed ? 'Profile updated, but your verification photos could not be uploaded. Try again from your profile.' : emailChanged ? 'Profile updated. Check $newEmail to confirm your new email.' : 'Profile updated.');
    } catch (e, st) {
      Haptic.error();
      // The text fields may already be saved even though a photo or the email step failed. Reload so the
      // screens show what the server really has instead of the old copy.
      session.refreshProfileQuietly();
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'edit_profile');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _canVerify =>
      _profile.verification == VerificationStatus.notVerified || _profile.verification == VerificationStatus.rejected;

  Widget _universityFields() {
    return FutureBuilder<List<College>>(
      future: _colleges,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Column(children: [Skeleton(height: 56), SizedBox(height: Space.lg), Skeleton(height: 56)]);
        }
        if (snap.hasError || (snap.data ?? []).isEmpty) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const InlineNotice('We could not load the list of colleges. Check your connection and try again.'),
            const SizedBox(height: Space.lg),
            AppButton(
              label: 'Try again',
              variant: AppButtonVariant.outlined,
              expand: false,
              onPressed: () => setState(() { _colleges = locator<CatalogRepository>().colleges(refresh: true); }),
            ),
          ]);
        }
        final colleges = snap.data!;
        _initCollege(colleges);
        return Column(children: [
          SelectField<College>(
            label: 'University or college',
            icon: AppIcons.cap,
            value: _college,
            display: (x) => x.label,
            emptyError: 'Choose your university or college.',
            onOpen: (ctx) => showSearchSheet<College>(ctx, title: 'University or college', items: colleges, labelOf: (x) => x.label, selected: _college),
            onSelected: (x) => setState(() {
              if (_college?.id != x.id) _campus = null;
              _college = x;
              if (x.campuses.length == 1) _campus = x.campuses.first;
            }),
          ),
          const SizedBox(height: Space.lg),
          SelectField<Campus>(
            key: ValueKey('campus-${_college?.id}-${_campus?.id}'),
            label: 'Campus',
            icon: AppIcons.mapPin,
            value: _campus,
            display: (x) => x.city == null ? x.name : '${x.name}, ${x.city}',
            enabled: _college != null,
            emptyError: _college == null ? 'Choose a university first.' : 'Choose your campus.',
            onOpen: (ctx) => showSearchSheet<Campus>(ctx, title: 'Campus', items: _college!.campuses, labelOf: (x) => x.name, subtitleOf: (x) => x.city, selected: _campus),
            onSelected: (x) => setState(() { _campus = x; }),
          ),
        ]);
      },
    );
  }

  /// Cover photo and profile picture at full width, the same layout as the public profile.
  /// Each has a camera button to change it.
  Widget _header(BuildContext context) {
    final p = context.palette;
    final coverUrl = _coverRemoved ? null : _repo.avatarUrl(_profile.coverPath);
    const avatarSize = 88.0;
    const overhang = 48.0;
    return LayoutBuilder(builder: (context, box) {
      // Same height rule as the public profile: on the website it stops growing at 170.
      final coverH = kIsWeb ? math.min(box.maxWidth / 2.6, 170.0) : box.maxWidth / 2.6;
      return SizedBox(
        width: double.infinity,
        height: coverH + overhang,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: coverH,
            child: _cover != null
                ? Image.memory(_cover!, fit: BoxFit.cover)
                : coverUrl != null
                    ? Image.network(coverUrl, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: p.surfaceAlt))
                    : Container(color: p.surfaceAlt),
          ),
          Positioned(
            right: Space.md,
            top: coverH - 40 - Space.md,
            child: _CameraButton(label: 'Change cover photo', size: 40, busy: _picking, onTap: () => _pick(cover: true)),
          ),
          Positioned(
            left: Space.lg,
            top: coverH - 40,
            child: SizedBox(
              width: avatarSize + 8,
              height: avatarSize + 8,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: 0,
                  top: 0,
                  child: Container(
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.bg, width: 4)),
                    child: UserAvatar(name: _name, path: _avatarRemoved ? null : _profile.avatarPath, bytes: _avatar, size: avatarSize),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: _CameraButton(label: 'Change profile photo', size: 34, busy: _picking, onTap: () => _pick(cover: false)),
                ),
              ]),
            ),
          ),
        ]),
      );
    });
  }

  Widget _tab(int i, List<Widget> children) {
    return Offstage(
      offstage: _tabs.index != i,
      // Full width, lined up with the photo at the top, so the fields fill the page on the website too.
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        child: Form(
          key: _formKeys[i],
          child: Padding(
            padding: const EdgeInsets.only(top: Space.lg, bottom: Space.xl),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
          ),
        ),
      ),
    );
  }

  Widget _profileTab() => _tab(0, [
        _Group(title: 'Basic info', children: [
          AppTextField(
            label: 'Full name',
            icon: AppIcons.user,
            initialValue: _name,
            textCapitalization: TextCapitalization.words,
            validator: Validators.fullName,
            moderated: true,
            onFlagChanged: (f) => _flag('name', f),
            onChanged: (v) => setState(() => _name = v),
          ),
          const SizedBox(height: Space.lg),
          GenderField(value: _gender, onSelected: (g) => setState(() => _gender = g)),
          const SizedBox(height: Space.lg),
          BirthDateField(value: _dob, onSelected: (d) => setState(() => _dob = d)),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Username',
            icon: AppIcons.user,
            initialValue: _username,
            helper: '3 to 20 letters, numbers or underscores.',
            validator: Validators.username,
            moderated: true,
            maxLength: 20,
            onFlagChanged: (f) => _flag('username', f),
            onChanged: (v) => _username = v.trim().toLowerCase(),
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Bio (optional)',
            icon: AppIcons.user,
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
        ]),
        const SizedBox(height: Space.lg),
        _Group(title: 'Where you study', children: [_universityFields()]),
      ]);

  Widget _accountTab() => _tab(1, [
        _Group(title: 'Contact', children: [
          AppTextField(
            label: 'Email',
            icon: AppIcons.mail,
            initialValue: _email,
            keyboardType: TextInputType.emailAddress,
            helper: 'Changing it sends a confirmation link to the new address.',
            validator: Validators.email,
            onChanged: (v) => _email = v,
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Phone number',
            icon: AppIcons.phone,
            initialValue: _phone,
            hint: '0888 123 456',
            keyboardType: TextInputType.phone,
            validator: Validators.phone,
            onChanged: (v) => _phone = v,
          ),
        ]),
        const SizedBox(height: Space.lg),
        _Group(
          title: 'Change password',
          subtitle: 'Leave blank to keep your current password.',
          children: [
            PasswordVisibilityGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AppTextField(
                  label: 'New password',
                  icon: AppIcons.lock,
                  obscure: true,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (v) => (v == null || v.isEmpty) ? null : Validators.password(v),
                  onChanged: (v) {
                    setState(() => _password = v);
                    if (_confirm.isNotEmpty) _confirmKey.currentState?.validate();
                  },
                ),
                if (_password.isNotEmpty) ...[
                  const SizedBox(height: Space.md),
                  PasswordStrengthMeter(password: _password),
                ],
                const SizedBox(height: Space.lg),
                AppTextField(
                  fieldKey: _confirmKey,
                  label: 'Confirm new password',
                  icon: AppIcons.lock,
                  obscure: true,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (v) => _password.isEmpty ? null : Validators.confirmPassword(v, _password),
                  onChanged: (v) => _confirm = v,
                ),
              ]),
            ),
          ],
        ),
      ]);

  Widget _sellingTab() => _tab(2, [
        _Group(title: 'I want to', children: [
          RoleCard(
            icon: AppIcons.bag,
            title: 'Buy',
            body: _profile.isSeller ? 'Sellers can always buy too.' : 'Browse listings, message sellers and save favourites.',
            selected: _c.role == AppRole.buyer,
            onTap: () {
              if (_profile.isSeller) return;
              setState(() => _c.role = AppRole.buyer);
            },
          ),
          const SizedBox(height: Space.md),
          RoleCard(
            icon: AppIcons.store,
            title: 'Sell',
            body: 'Post products and services. Your first ${AppConfig.freeListingLimit} listings are free. You can still buy.',
            selected: _c.role == AppRole.seller,
            onTap: () => setState(() => _c.role = AppRole.seller),
          ),
        ]),
        if (_c.role == AppRole.seller) ...[
          const SizedBox(height: Space.lg),
          _Group(title: 'Seller details', children: [SellerFields(c: _c)]),
          if (_canVerify) ...[
            const SizedBox(height: Space.lg),
            _Group(
              title: 'Verify your identity',
              subtitle: 'Optional. Verified sellers get a badge that builds trust with buyers. Add both photos to submit for review.',
              children: [
                VerificationPanel(
                  idImage: _c.idImage,
                  selfie: _c.selfie,
                  onId: (b) => setState(() => _c.idImage = b),
                  onSelfie: (b) => setState(() => _c.selfie = b),
                ),
              ],
            ),
          ],
        ],
      ]);

  Widget _privacyTab() => _tab(3, [
        _Group(title: 'Who sees what', children: [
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
            subtitle: Text('Anyone can recommend you. Turning this off hides the button.', style: context.text.bodySmall),
            value: _allowRecs,
            onChanged: (v) {
              Haptic.toggle();
              setState(() => _allowRecs = v);
            },
          ),
          const SizedBox(height: Space.sm),
          Text('Your phone number and email are never shown on your public profile.', style: context.text.bodySmall),
        ]),
      ]);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // On the website the button sits at the end of the page instead of pinned to the bottom of the window.
    final saveBar = Container(
            decoration: BoxDecoration(color: p.bg, border: kIsWeb ? null : Border(top: BorderSide(color: p.border))),
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.md),
            child: Align(
              alignment: Alignment.topCenter,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_error != null) ...[InlineNotice(_error!), const SizedBox(height: Space.md)],
                AppButton(label: 'Save changes', loading: _busy, onPressed: (_flags.isNotEmpty || _c.hasFlags) ? null : _save),
              ]),
            ),
          );
    return AppScaffold(
      appBar: AppBar(
        title: Text('Edit profile', style: context.text.titleLarge),
        automaticallyImplyLeading: false,
        leading: appBarBackTo(context, label: 'Back to profile', onPressed: _busy ? null : () => Navigator.of(context).pop()),
      ),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Expanded(
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverToBoxAdapter(child: _header(context)),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _TabBarDelegate(
                    background: p.bg,
                    border: p.border,
                    bar: TabBar(
                      controller: _tabs,
                      labelColor: p.ink,
                      unselectedLabelColor: p.muted,
                      indicatorColor: p.primary,
                      dividerColor: Colors.transparent,
                      labelStyle: context.text.labelLarge,
                      unselectedLabelStyle: context.text.labelLarge,
                      onTap: (_) => Haptic.toggle(),
                      tabs: [for (final n in _tabNames) Tab(text: n)],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _profileTab(),
                    _accountTab(),
                    _sellingTab(),
                    _privacyTab(),
                  ]),
                ),
                if (kIsWeb) SliverToBoxAdapter(child: saveBar),
              ],
            ),
          ),
          if (!kIsWeb) saveBar,
        ]),
      ),
    );
  }
}

/// A titled card that groups related fields inside a tab.
class _Group extends StatelessWidget {
  const _Group({required this.title, this.subtitle, required this.children});

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(borderRadius: Radii.rMd, border: Border.all(color: p.border), color: p.surface),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: context.text.titleMedium),
        if (subtitle != null) ...[const SizedBox(height: Space.xs), Text(subtitle!, style: context.text.bodySmall)],
        const SizedBox(height: Space.md),
        ...children,
      ]),
    );
  }
}

/// Round camera button laid over the cover photo or the profile picture.
class _CameraButton extends StatelessWidget {
  const _CameraButton({required this.label, required this.size, required this.onTap, this.busy = false});

  final String label;
  final double size;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: busy ? null : onTap,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: p.surface, border: Border.all(color: p.border)),
          child: busy
              ? AppSpinner(size: size * 0.45)
              : AppIcon(AppIcons.camera, size: size * 0.5, color: p.ink),
        ),
      ),
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  _TabBarDelegate({required this.bar, required this.background, required this.border});

  final TabBar bar;
  final Color background;
  final Color border;

  @override
  double get minExtent => kTextTabBarHeight + 1;
  @override
  double get maxExtent => kTextTabBarHeight + 1;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => Container(
        decoration: BoxDecoration(color: background, border: Border(bottom: BorderSide(color: border))),
        child: bar,
      );

  @override
  bool shouldRebuild(covariant _TabBarDelegate old) => true;
}
