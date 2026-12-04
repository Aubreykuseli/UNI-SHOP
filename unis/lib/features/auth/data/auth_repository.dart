import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/text_case.dart';

/// Talks to Supabase Auth. Sign up and password reset use Supabase's own email codes: Supabase
/// makes the 6-digit code, emails it with the SMTP settings saved in the dashboard, expires it and
/// rate limits it. The app only sends the person's answers back.
class AuthRepository {
  AuthRepository(this._client);
  final SupabaseClient _client;

  // Sign up -------------------------------------------------------------------------------

  /// Creates the account (not usable until the email is confirmed) and emails a 6-digit code.
  Future<void> startSignUp({required String email, required String password, required String fullName}) async {
    final e = email.trim().toLowerCase();
    final free = await _client.rpc('signup_email_available', params: {'p_email': e});
    if (free != true) throw const AppException('An account with this email already exists. Sign in instead.');
    // A session at this point is a leftover from an earlier, abandoned attempt in this same wizard.
    if (_client.auth.currentSession != null) await _client.auth.signOut();
    try {
      final res = await _client.auth.signUp(email: e, password: password, data: {'full_name': properName(fullName)});
      if (res.session != null) {
        await _client.auth.signOut();
        throw const AppException('Email confirmation is switched off on the server. Ask the admin to turn on "Confirm email".');
      }
    } on AuthException catch (err) {
      if (err.code != 'user_already_exists') rethrow;
      await resendSignUpCode(e);
    }
  }

  Future<void> resendSignUpCode(String email) => _client.auth.resend(type: OtpType.signup, email: email.trim().toLowerCase());

  /// Confirms the email with the code. This also signs the person in, so the rest of the wizard
  /// runs with a real session. Sets the password they typed (it can change after the code was sent).
  Future<void> verifySignUpCode({required String email, required String code, required String password}) async {
    final res = await _client.auth.verifyOTP(type: OtpType.signup, email: email.trim().toLowerCase(), token: code.trim());
    if (res.session == null) throw const AppException('That code is not correct or has expired. Request a new one.');
    await changePassword(password);
  }

  /// Sets the password of the signed in person. A password equal to the current one is fine.
  Future<void> changePassword(String password) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
    } on AuthException catch (err) {
      if (err.code != 'same_password') rethrow;
    }
  }

  // Password reset ------------------------------------------------------------------------

  /// Emails a 6-digit code. Supabase answers the same way whether or not the email has an account.
  Future<void> sendResetCode(String email) => _client.auth.resetPasswordForEmail(email.trim().toLowerCase());

  /// Checks the code. On success the person holds a short lived recovery session, used only to
  /// set the new password.
  Future<void> verifyResetCode(String email, String code) async {
    final res = await _client.auth.verifyOTP(type: OtpType.recovery, email: email.trim().toLowerCase(), token: code.trim());
    if (res.session == null) throw const AppException('That code is not correct or has expired. Request a new one.');
  }

  // Sign in -------------------------------------------------------------------------------

  Future<void> signIn({required String email, required String password}) async {
    await _client.auth.signInWithPassword(email: email.trim().toLowerCase(), password: password);
  }

  Future<void> signInWithOAuth(OAuthProvider provider) async {
    await _client.auth.signInWithOAuth(
      provider,
      redirectTo: kIsWeb ? Uri.base.origin : AppConfig.oauthRedirect,
      authScreenLaunchMode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
    );
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<bool> usernameAvailable(String username) async {
    final res = await _client.rpc('username_available', params: {'p_username': username.trim().toLowerCase()});
    return res == true;
  }
}
