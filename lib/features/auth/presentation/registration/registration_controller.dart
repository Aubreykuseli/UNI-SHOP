import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/session/session_controller.dart';
import '../../../../core/utils/errors.dart';
import '../../../../core/utils/validators.dart';
import '../../data/auth_repository.dart';
import '../../data/models.dart';
import '../../data/profile_repository.dart';

enum WizardMode { email, social, sellerUpgrade }

enum WizardStep { details, password, verify, university, profile, sellerDetails, verification }

/// Holds every answer so going back never loses state. The account is only
/// created in [finalize], on the last step.
class RegistrationController extends ChangeNotifier {
  RegistrationController({
    required this.mode,
    required this.auth,
    required this.profiles,
    required this.session,
  }) {
    final existing = session.profile;
    if (existing != null) {
      fullName = existing.fullName ?? '';
      username = existing.username ?? '';
      phone = existing.phone ?? '';
      gender = existing.gender;
      dateOfBirth = existing.dateOfBirth;
    }
    if (mode == WizardMode.sellerUpgrade) role = AppRole.seller;
  }

  final WizardMode mode;
  final AuthRepository auth;
  final ProfileRepository profiles;
  final SessionController session;

  // Answers
  String fullName = '';
  String email = '';
  String phone = '';
  Gender? gender;
  DateTime? dateOfBirth;
  String username = '';
  String password = '';
  String confirmPassword = '';
  String code = '';
  String? proof;
  bool emailVerified = false;
  String? codeSentTo;
  DateTime? resendAvailableAt;
  College? college;
  Campus? campus;
  AppRole? role;
  String bio = '';
  Uint8List? avatar;
  String sellerName = '';
  String sellerWhatsapp = '';
  String sellerArea = '';
  final Set<String> sellerCategoryIds = {};
  Uint8List? idImage;
  Uint8List? selfie;

  // Flow state
  int index = 0;
  bool forward = true;
  bool busy = false;
  String? _checkedUsername;
  final Set<String> _flags = {};

  bool get hasFlags => _flags.isNotEmpty;

  void setFlag(String key, bool flagged) {
    final changed = flagged ? _flags.add(key) : _flags.remove(key);
    if (changed) notifyListeners();
  }

  List<WizardStep> get steps {
    final seller = role == AppRole.seller;
    switch (mode) {
      case WizardMode.email:
        return [
          WizardStep.details,
          WizardStep.password,
          WizardStep.verify,
          WizardStep.university,
          WizardStep.profile,
          if (seller) WizardStep.verification,
        ];
      case WizardMode.social:
        return [
          WizardStep.details,
          WizardStep.university,
          WizardStep.profile,
          if (seller) WizardStep.verification,
        ];
      case WizardMode.sellerUpgrade:
        return [WizardStep.sellerDetails, WizardStep.verification];
    }
  }

  WizardStep get step => steps[index.clamp(0, steps.length - 1)];
  bool get isLast => index >= steps.length - 1;
  bool get isFirst => index == 0;

  void notify() => notifyListeners();

  void setEmail(String v) {
    final next = v.trim().toLowerCase();
    if (next != email) {
      email = next;
      emailVerified = false;
      proof = null;
      codeSentTo = null;
      code = '';
    }
  }

  void setBusy(bool v) {
    busy = v;
    notifyListeners();
  }

  void goNext() {
    if (isLast) return;
    forward = true;
    index++;
    notifyListeners();
  }

  void goBack() {
    if (isFirst) return;
    forward = false;
    index--;
    notifyListeners();
  }

  // Email code -------------------------------------------------------------

  Future<void> sendCode() async {
    await auth.sendCode(email, CodePurpose.signup);
    codeSentTo = email;
    resendAvailableAt = DateTime.now().add(const Duration(seconds: AppConfig.resendCooldownSeconds));
    notifyListeners();
  }

  Future<void> verifyCode() async {
    proof = await auth.verifyCode(email, CodePurpose.signup, code);
    emailVerified = true;
    notifyListeners();
  }

  // Step submission ---------------------------------------------------------

  /// Runs the async work a step needs before moving on. Returns false to stay.
  Future<bool> submitStep(WizardStep s) async {
    switch (s) {
      case WizardStep.details:
        final u = username.trim().toLowerCase();
        if (u != _checkedUsername) {
          final free = await auth.usernameAvailable(u);
          if (!free && u != session.profile?.username) {
            throw const AppException('That username is taken. Try another.');
          }
          _checkedUsername = u;
        }
        return true;
      case WizardStep.verify:
        if (!emailVerified) {
          if (code.length != AppConfig.codeLength) {
            throw const AppException('Enter the 6-digit code from your email.');
          }
          await verifyCode();
        }
        return true;
      default:
        return true;
    }
  }

  SellerDetails? get sellerDetails => role == AppRole.seller
      ? SellerDetails(
          displayName: sellerName.trim(),
          whatsapp: Validators.normalizePhone(sellerWhatsapp) ?? '',
          meetingArea: sellerArea,
          categoryIds: sellerCategoryIds.toList(),
        )
      : null;

  bool get hasVerificationPhotos => idImage != null && selfie != null;

  /// Creates or completes the account. Returns notices about optional uploads
  /// that failed; the account itself is already saved at that point.
  Future<List<String>> finalize() async {
    final warnings = <String>[];
    final phoneE164 = Validators.normalizePhone(phone) ?? phone;

    switch (mode) {
      case WizardMode.email:
        await auth.register(RegistrationPayload(
          email: email,
          proof: proof!,
          password: password,
          fullName: fullName.trim(),
          username: username.trim().toLowerCase(),
          phone: phoneE164,
          gender: gender!,
          dateOfBirth: dateOfBirth!,
          collegeId: college!.id,
          campusId: campus!.id,
          role: role!,
          bio: bio,
          seller: sellerDetails,
        ));
        await auth.signIn(email: email, password: password);
      case WizardMode.social:
        await profiles.completeProfile(
          username: username,
          fullName: fullName,
          phone: phoneE164,
          gender: gender!,
          dateOfBirth: dateOfBirth!,
          collegeId: college!.id,
          campusId: campus!.id,
          role: role!,
          bio: bio,
          seller: sellerDetails,
        );
      case WizardMode.sellerUpgrade:
        await profiles.becomeSeller(sellerDetails!);
    }

    if (avatar != null && mode != WizardMode.sellerUpgrade) {
      try {
        await profiles.uploadAvatar(avatar!);
      } catch (_) {
        warnings.add('Your profile photo could not be uploaded. You can add it later from your profile.');
      }
    }
    if (role == AppRole.seller && hasVerificationPhotos) {
      try {
        await profiles.submitVerification(idImage: idImage!, selfie: selfie!);
      } catch (_) {
        warnings.add('Your verification photos could not be uploaded. You can try again from the home screen.');
      }
    }
    await session.refreshProfile();
    return warnings;
  }
}
