import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/ui/app_text_field.dart';
import '../../../../core/ui/buttons.dart';
import '../../../../core/ui/feedback.dart';
import '../../../../core/ui/icons.dart';
import '../../../../core/ui/otp_field.dart';
import '../../../../core/ui/skeleton.dart';
import '../../../../core/utils/errors.dart';
import '../../../../core/utils/image_pipeline.dart';
import '../../../../core/utils/validators.dart';
import '../../data/catalog_repository.dart';
import '../../data/models.dart';
import 'password_strength_meter.dart';
import 'pickers.dart';
import 'registration_controller.dart';
import 'registration_widgets.dart';
import 'user_avatar.dart';
import 'verification_panel.dart';
import '../../../../core/ui/sheets.dart';
import '../../../../core/ui/app_spinner.dart';

class _StepShell extends StatelessWidget {
  const _StepShell({required this.formKey, required this.children});

  final GlobalKey<FormState> formKey;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Form(
        key: formKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );
}

const _gap = SizedBox(height: Space.lg);

// 1. Account details ---------------------------------------------------------
class DetailsStep extends StatefulWidget {
  const DetailsStep({super.key, required this.c, required this.formKey});
  final RegistrationController c;
  final GlobalKey<FormState> formKey;

  @override
  State<DetailsStep> createState() => _DetailsStepState();
}

class _DetailsStepState extends State<DetailsStep> {
  RegistrationController get c => widget.c;
  GlobalKey<FormState> get formKey => widget.formKey;

  @override
  Widget build(BuildContext context) {
    return _StepShell(formKey: formKey, children: [
      AppTextField(
        label: 'Full name',
        icon: AppIcons.user,
        initialValue: c.fullName,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.name],
        validator: Validators.fullName,
        moderated: true,
        onFlagChanged: (f) => c.setFlag('fullName', f),
        onChanged: (v) => c.fullName = v,
      ),
      if (c.mode == WizardMode.email) ...[
        _gap,
        AppTextField(
          label: 'Email',
          icon: AppIcons.mail,
          initialValue: c.email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          validator: Validators.email,
          onChanged: c.setEmail,
        ),
      ],
    ]);
  }
}

// 1b. How they will use the app, and their phone --------------------------------
class AboutStep extends StatefulWidget {
  const AboutStep({super.key, required this.c, required this.formKey});
  final RegistrationController c;
  final GlobalKey<FormState> formKey;

  @override
  State<AboutStep> createState() => _AboutStepState();
}

class _AboutStepState extends State<AboutStep> {
  RegistrationController get c => widget.c;

  @override
  Widget build(BuildContext context) {
    return _StepShell(formKey: widget.formKey, children: [
      // Choose the path first: it decides which steps come next.
      FormField<AppRole>(
        initialValue: c.role,
        validator: (_) => c.role == null ? 'Choose how you will use UNI-SHOP.' : null,
        builder: (state) => RolePicker(
          value: c.role,
          errorText: state.errorText,
          onChanged: (r) {
            setState(() => c.role = r);
            c.notify();
            state.didChange(r);
          },
        ),
      ),
      const SizedBox(height: Space.lg),
      AppTextField(
        label: 'Phone number',
        icon: AppIcons.phone,
        initialValue: c.phone,
        hint: '0888 123 456',
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.telephoneNumber],
        validator: Validators.phone,
        onChanged: (v) => c.phone = v,
      ),
    ]);
  }
}

// 1c. Gender, birth date and username ------------------------------------------
class IdentityStep extends StatefulWidget {
  const IdentityStep({super.key, required this.c, required this.formKey});
  final RegistrationController c;
  final GlobalKey<FormState> formKey;

  @override
  State<IdentityStep> createState() => _IdentityStepState();
}

class _IdentityStepState extends State<IdentityStep> {
  RegistrationController get c => widget.c;

  @override
  Widget build(BuildContext context) {
    return _StepShell(formKey: widget.formKey, children: [
      GenderField(value: c.gender, onSelected: (g) => setState(() => c.gender = g)),
      _gap,
      BirthDateField(value: c.dateOfBirth, onSelected: (d) => setState(() => c.dateOfBirth = d)),
      _gap,
      AppTextField(
        label: 'Username',
        icon: AppIcons.user,
        initialValue: c.username,
        helper: '3 to 20 letters, numbers or underscores.',
        textInputAction: TextInputAction.done,
        validator: Validators.username,
        moderated: true,
        maxLength: 20,
        onFlagChanged: (f) => c.setFlag('username', f),
        onChanged: (v) => c.username = v.trim().toLowerCase(),
      ),
    ]);
  }
}

// 2. Password and confirmation ------------------------------------------------
class PasswordStep extends StatefulWidget {
  const PasswordStep({super.key, required this.c, required this.formKey});
  final RegistrationController c;
  final GlobalKey<FormState> formKey;

  @override
  State<PasswordStep> createState() => _PasswordStepState();
}

class _PasswordStepState extends State<PasswordStep> {
  final _confirmKey = GlobalKey<FormFieldState<String>>();

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return PasswordVisibilityGroup(
      child: AutofillGroup(
      child: _StepShell(formKey: widget.formKey, children: [
        AppTextField(
          label: 'Password',
          icon: AppIcons.lock,
          initialValue: c.password,
          obscure: true,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          validator: Validators.password,
          onChanged: (v) {
            setState(() => c.password = v);
            // Re-check the confirmation as the password changes, but only once it has been typed.
            if (c.confirmPassword.isNotEmpty) _confirmKey.currentState?.validate();
          },
        ),
        const SizedBox(height: Space.md),
        PasswordStrengthMeter(password: c.password),
        _gap,
        AppTextField(
          fieldKey: _confirmKey,
          label: 'Confirm password',
          icon: AppIcons.lock,
          initialValue: c.confirmPassword,
          obscure: true,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.newPassword],
          validator: (v) => Validators.confirmPassword(v, c.password),
          onChanged: (v) => c.confirmPassword = v,
        ),
      ]),
      ),
    );
  }
}

// 3. Email verification ------------------------------------------------------
class VerifyStep extends StatefulWidget {
  const VerifyStep({super.key, required this.c, required this.formKey});
  final RegistrationController c;
  final GlobalKey<FormState> formKey;

  @override
  State<VerifyStep> createState() => _VerifyStepState();
}

class _VerifyStepState extends State<VerifyStep> {
  Timer? _ticker;
  String? _error;
  bool _sending = false;

  RegistrationController get c => widget.c;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    if (!c.emailVerified && c.codeSentTo != c.email) _send();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await c.sendCode();
    } catch (e, st) {
      if (mounted) setState(() => _error = friendlyMessage(e));
      reportError(e, st, where: 'signup_send_code');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  int get _remaining {
    final at = c.resendAvailableAt;
    if (at == null) return 0;
    final s = at.difference(DateTime.now()).inSeconds + 1;
    return s < 0 ? 0 : s;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (c.emailVerified) {
      return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        AppIcon(AppIcons.shieldCheck, color: p.success),
        const SizedBox(width: Space.md),
        Flexible(child: Text('${c.email} is verified.', textAlign: TextAlign.center, style: context.text.titleMedium)),
      ]);
    }
    return _StepShell(formKey: widget.formKey, children: [
      SizedBox(
        width: double.infinity,
        child: Text(
          _sending ? 'Sending a code to ${c.email}...' : 'We sent a 6-digit code to ${c.email}. It expires in 10 minutes.',
          textAlign: TextAlign.center,
          style: context.text.bodyLarge?.copyWith(color: p.muted),
        ),
      ),
      const SizedBox(height: Space.xl),
      OtpField(onChanged: (v) => c.code = v, errorText: _error, enabled: !c.busy),
      const SizedBox(height: Space.md),
      Center(
        child: TextButton(
          onPressed: (_remaining > 0 || _sending || c.busy) ? null : _send,
          child: Text(_remaining > 0 ? 'Resend code in ${_remaining}s' : 'Resend code'),
        ),
      ),
    ]);
  }
}

// 5. University and campus ---------------------------------------------------
class UniversityStep extends StatefulWidget {
  const UniversityStep({super.key, required this.c, required this.formKey});
  final RegistrationController c;
  final GlobalKey<FormState> formKey;

  @override
  State<UniversityStep> createState() => _UniversityStepState();
}

class _UniversityStepState extends State<UniversityStep> {
  late Future<List<College>> _future = locator<CatalogRepository>().colleges();

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return FutureBuilder<List<College>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Column(children: [Skeleton(height: 56), SizedBox(height: Space.lg), Skeleton(height: 56)]);
        }
        if (snap.hasError || (snap.data ?? []).isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const InlineNotice('We could not load the list of colleges. Check your connection and try again.'),
              const SizedBox(height: Space.lg),
              AppButton(
                label: 'Try again',
                variant: AppButtonVariant.outlined,
                expand: false,
                onPressed: () => setState(() { _future = locator<CatalogRepository>().colleges(refresh: true); }),
              ),
            ],
          );
        }
        final colleges = snap.data!;
        return _StepShell(formKey: widget.formKey, children: [
          FormField<bool>(
            validator: (_) {
              if (c.college == null) return 'Choose your university or college.';
              if (c.campus == null) return 'Choose your campus.';
              return null;
            },
            builder: (state) => CollegePicker(
              colleges: colleges,
              selectedCollege: c.college,
              selectedCampus: c.campus,
              errorText: state.errorText,
              onCollege: (x) {
                setState(() {
                  if (c.college?.id != x.id) c.campus = null;
                  c.college = x;
                  if (x.campuses.length == 1) c.campus = x.campuses.first;
                });
                state.didChange(true);
              },
              onCampus: (x) {
                setState(() => c.campus = x);
                state.didChange(true);
              },
            ),
          ),
        ]);
      },
    );
  }
}

// 6. Profile details ---------------------------------------------------------
class ProfileStep extends StatefulWidget {
  const ProfileStep({super.key, required this.c, required this.formKey, this.onSkip});
  final RegistrationController c;
  final GlobalKey<FormState> formKey;

  /// Moves on without a photo or bio ("Skip for now").
  final VoidCallback? onSkip;

  @override
  State<ProfileStep> createState() => _ProfileStepState();
}

class _ProfileStepState extends State<ProfileStep> {
  bool _picking = false;

  RegistrationController get c => widget.c;

  Future<void> _pickPhoto() async {
    final source = await showAppSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.md), child: SheetHeading(icon: AppIcons.camera, title: 'Add a photo')),
          ListTile(
            leading: AppIcon(AppIcons.camera, color: ctx.palette.ink),
            title: Text('Take a photo', style: ctx.text.titleMedium),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: AppIcon(AppIcons.image, color: ctx.palette.ink),
            title: Text('Choose from gallery', style: ctx.text.titleMedium),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (source == null) return;
    setState(() => _picking = true);
    try {
      final bytes = await ImagePipeline.pick(source, maxEdge: 512, targetBytes: 90 * 1024, camera: CameraDevice.front);
      if (bytes != null) setState(() => c.avatar = bytes);
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.text;
    final hasPhoto = c.avatar != null;
    final first = c.fullName.trim().split(RegExp(r'\s+')).first;
    final nothingYet = !hasPhoto && c.bio.trim().isEmpty;
    return _StepShell(formKey: widget.formKey, children: [
      // Live preview: the circle updates the moment a photo is chosen.
      Center(
        child: Semantics(
          button: true,
          label: hasPhoto ? 'Change profile photo' : 'Add profile photo',
          excludeSemantics: true,
          child: GestureDetector(
            onTap: _picking ? null : _pickPhoto,
            child: SizedBox(
              width: 148,
              height: 148,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: hasPhoto ? p.primary : p.border, width: 3)),
                      child: AnimatedSwitcher(
                        duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 260),
                        transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(anim), child: child)),
                        child: UserAvatar(key: ValueKey(c.avatar?.length ?? 0), name: c.fullName, bytes: c.avatar, size: 132),
                      ),
                    ),
                  ),
                  if (_picking) const Positioned.fill(child: Center(child: AppSpinner())),
                  Positioned(
                    right: 2,
                    bottom: 2,
                    child: Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.accent, border: Border.all(color: p.bg, width: 3)),
                      child: AppIcon(hasPhoto ? AppIcons.pencil : AppIcons.camera, size: 20, color: p.onAccent),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: Space.lg),
      Center(
        child: Text(
          hasPhoto ? (first.isEmpty ? 'Looking good!' : 'Looking good, $first!') : 'People trust sellers and buyers with a real photo.',
          textAlign: TextAlign.center,
          style: t.bodyMedium?.copyWith(color: p.muted),
        ),
      ),
      const SizedBox(height: Space.md),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        AppButton(
          label: hasPhoto ? 'Change photo' : 'Add photo',
          variant: AppButtonVariant.outlined,
          expand: false,
          compact: true,
          loading: _picking,
          leading: AppIcon(AppIcons.camera, size: 18, color: p.ink),
          onPressed: _pickPhoto,
        ),
        if (hasPhoto) ...[
          const SizedBox(width: Space.sm),
          TextButton(onPressed: () => setState(() => c.avatar = null), child: const Text('Remove')),
        ],
      ]),
      const SizedBox(height: Space.xl),
      AppTextField(
        label: 'Bio (optional)',
        icon: AppIcons.user,
        initialValue: c.bio,
        minLines: 2,
        maxLines: 4,
        maxLength: 300,
        textCapitalization: TextCapitalization.sentences,
        validator: Validators.bio,
        moderated: true,
        onFlagChanged: (f) => c.setFlag('bio', f),
        onChanged: (v) {
          final before = c.bio.trim().isEmpty;
          c.bio = v;
          if (before != v.trim().isEmpty) setState(() {});
        },
      ),
      if (nothingYet && widget.onSkip != null) ...[
        const SizedBox(height: Space.md),
        Center(
          child: TextButton(
            onPressed: widget.onSkip,
            child: const Text('Skip for now'),
          ),
        ),
      ],
    ]);
  }
}

class RoleCard extends StatelessWidget {
  const RoleCard({required this.icon, required this.title, required this.body, required this.selected, required this.onTap});

  final String icon;
  final String title;
  final String body;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $body',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rMd,
        onTap: () {
          Haptic.toggle();
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            borderRadius: Radii.rMd,
            border: Border.all(color: selected ? p.primary : p.border, width: selected ? 2 : 1),
            color: selected ? p.surfaceAlt : Colors.transparent,
          ),
          child: Row(children: [
            AppIcon(icon, size: 26, color: selected ? p.primary : p.muted),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: context.text.titleMedium),
                const SizedBox(height: 2),
                Text(body, style: context.text.bodySmall),
              ]),
            ),
            if (selected) AppIcon(AppIcons.check, size: 22, color: p.primary),
          ]),
        ),
      ),
    );
  }
}

// Seller fields ---------------------------------------------------------------
class SellerFields extends StatefulWidget {
  const SellerFields({super.key, required this.c});
  final RegistrationController c;

  @override
  State<SellerFields> createState() => _SellerFieldsState();
}

class _SellerFieldsState extends State<SellerFields> {
  late Future<List<Category>> _future = locator<CatalogRepository>().categories();

  RegistrationController get c => widget.c;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AppTextField(
        label: 'Shop or display name',
        icon: AppIcons.store,
        initialValue: c.sellerName,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        validator: (v) => Validators.required(v, 'A display name'),
        moderated: true,
        maxLength: 40,
        onFlagChanged: (f) => c.setFlag('sellerName', f),
        onChanged: (v) => c.sellerName = v,
      ),
      _gap,
      AppTextField(
        label: 'WhatsApp number',
        icon: AppIcons.phone,
        initialValue: c.sellerWhatsapp,
        hint: '0888 123 456',
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        validator: Validators.phone,
        onChanged: (v) => c.sellerWhatsapp = v,
      ),
      _gap,
      AppTextField(
        label: 'Usual meeting spot (optional)',
        icon: AppIcons.mapPin,
        initialValue: c.sellerArea,
        helper: 'For example, the library entrance or a hostel gate.',
        textInputAction: TextInputAction.done,
        moderated: true,
        maxLength: 80,
        onFlagChanged: (f) => c.setFlag('sellerArea', f),
        onChanged: (v) => c.sellerArea = v,
      ),
      _gap,
      Text('What will you sell?', style: context.text.titleMedium),
      const SizedBox(height: Space.sm),
      FutureBuilder<List<Category>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Skeleton(height: 96);
          if (snap.hasError || (snap.data ?? []).isEmpty) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const InlineNotice('We could not load categories. Check your connection and try again.'),
              const SizedBox(height: Space.md),
              AppButton(
                label: 'Try again',
                variant: AppButtonVariant.outlined,
                expand: false,
                onPressed: () => setState(() { _future = locator<CatalogRepository>().categories(refresh: true); }),
              ),
            ]);
          }
          return FormField<Set<String>>(
            initialValue: c.sellerCategoryIds,
            validator: (_) => c.sellerCategoryIds.isEmpty ? 'Choose at least one category.' : null,
            builder: (state) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final cat in snap.data!)
                    _ChoiceChip(
                      label: cat.name,
                      selected: c.sellerCategoryIds.contains(cat.id),
                      onTap: () {
                        setState(() {
                          c.sellerCategoryIds.contains(cat.id)
                              ? c.sellerCategoryIds.remove(cat.id)
                              : c.sellerCategoryIds.add(cat.id);
                        });
                        state.didChange(c.sellerCategoryIds);
                      },
                    ),
                ],
              ),
              if (state.hasError)
                Padding(
                  padding: const EdgeInsets.only(top: Space.sm),
                  child: Text(state.errorText!, style: context.text.bodySmall?.copyWith(color: p.error, fontWeight: FontWeight.w700)),
                ),
            ]),
          );
        },
      ),
    ]);
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.rSm,
        onTap: () {
          Haptic.toggle();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
            decoration: BoxDecoration(
              borderRadius: Radii.rSm,
              color: selected ? p.primary : Colors.transparent,
              border: Border.all(color: selected ? p.primary : p.border),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (selected) ...[AppIcon(AppIcons.check, size: 16, color: p.onPrimary), const SizedBox(width: Space.xs + 2)],
              Text(label, style: context.text.labelMedium?.copyWith(color: selected ? p.onPrimary : p.ink)),
            ]),
          ),
        ),
      ),
    );
  }
}

// Seller upgrade: details only ---------------------------------------------
class SellerDetailsStep extends StatelessWidget {
  const SellerDetailsStep({super.key, required this.c, required this.formKey});
  final RegistrationController c;
  final GlobalKey<FormState> formKey;

  @override
  Widget build(BuildContext context) => _StepShell(formKey: formKey, children: [SellerFields(c: c)]);
}

// 7. ID and face verification --------------------------------------------------
class VerificationStep extends StatefulWidget {
  const VerificationStep({super.key, required this.c, required this.formKey});
  final RegistrationController c;
  final GlobalKey<FormState> formKey;

  @override
  State<VerificationStep> createState() => _VerificationStepState();
}

class _VerificationStepState extends State<VerificationStep> {
  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return _StepShell(formKey: widget.formKey, children: [
      VerificationPanel(
        idImage: c.idImage,
        selfie: c.selfie,
        onId: (b) => setState(() => c.idImage = b),
        onSelfie: (b) => setState(() => c.selfie = b),
      ),
    ]);
  }
}
