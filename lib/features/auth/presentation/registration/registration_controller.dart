import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../../core/config/app_config.dart';
import '../../../../core/session/session_controller.dart';
import '../../../../core/utils/errors.dart';
import '../../../../core/utils/image_pipeline.dart';
import '../../../../core/utils/validators.dart';
import '../../data/auth_repository.dart';
import '../../data/models.dart';
import '../../data/profile_repository.dart';

enum WizardMode { email, social, sellerUpgrade }

enum WizardStep { details, about, identity, password, verify, university, profile, sellerDetails, verification }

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
  String? _signUpEmail;
  String? _verifiedPassword;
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
          WizardStep.about,
          WizardStep.identity,
          WizardStep.password,
          WizardStep.verify,
          WizardStep.university,
          WizardStep.profile,
          if (seller) WizardStep.sellerDetails,
          if (seller) WizardStep.verification,
        ];
      case WizardMode.social:
        return [
          WizardStep.details,
          WizardStep.about,
          WizardStep.identity,
          WizardStep.university,
          WizardStep.profile,
          if (seller) WizardStep.sellerDetails,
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

  /// First call for an email creates the account and emails the code; later calls resend it.
  Future<void> sendCode() async {
    if (_signUpEmail == email) {
      await auth.resendSignUpCode(email);
    } else {
      await auth.startSignUp(email: email, password: password, fullName: fullName.trim());
      _signUpEmail = email;
    }
    codeSentTo = email;
    resendAvailableAt = DateTime.now().add(const Duration(seconds: AppConfig.resendCooldownSeconds));
    notifyListeners();
  }

  Future<void> verifyCode() async {
    await auth.verifySignUpCode(email: email, code: code, password: password);
    _verifiedPassword = password;
    emailVerified = true;
    notifyListeners();
  }

  // Step submission ---------------------------------------------------------

  /// Runs the async work a step needs before moving on. Returns false to stay.
  Future<bool> submitStep(WizardStep s) async {
    switch (s) {
      case WizardStep.identity:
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

  /// Google sign up: start the profile photo from the person's Google photo, so they only confirm it. They can
  /// replace or remove it on the photo step. Best effort: any failure just leaves the photo empty (initials).
  Future<void> importGooglePhoto() async {
    if (mode != WizardMode.social || avatar != null) return;
    final meta = session.user?.userMetadata;
    final url = (meta?['avatar_url'] ?? meta?['picture']) as String?;
    final uri = url == null ? null : Uri.tryParse(url);
    // Only Google's own picture host, over https: the address comes from the sign in token, but never fetch
    // anything else.
    if (uri == null || uri.scheme != 'https' || !(uri.host.endsWith('googleusercontent.com'))) return;
    try {
      // Ask for a larger version than the default 96 pixel thumbnail.
      final big = url!.replaceFirst(RegExp(r'=s\d+-c$'), '=s512-c');
      final res = await http.get(Uri.parse(big)).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty || res.bodyBytes.length > 5 * 1024 * 1024) return;
      final processed = await ImagePipeline.process(res.bodyBytes);
      if (avatar == null) {
        avatar = processed;
        notifyListeners();
      }
    } catch (_) {/* initials are fine */}
  }

  bool get hasVerificationPhotos => idImage != null && selfie != null;

  /// Creates or completes the account. Returns notices about optional uploads
  /// that failed; the account itself is already saved at that point.
  Future<List<String>> finalize() async {
    final warnings = <String>[];
    final phoneE164 = Validators.normalizePhone(phone) ?? phone;

    switch (mode) {
      case WizardMode.email:
      case WizardMode.social:
        if (mode == WizardMode.email) {
          // The email code already created and signed in the account. Save the profile the same
          // way social sign in does.
          if (!session.signedIn) throw const AppException('Your email verification expired. Verify your email again.');
          if (password != _verifiedPassword) await auth.changePassword(password);
        }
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
