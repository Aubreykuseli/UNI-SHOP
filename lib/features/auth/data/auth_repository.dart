import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/text_case.dart';

/// How a Google sign in ended.
enum GoogleOutcome {
  /// Signed in on this device (native account sheet). The session is already set.
  signedIn,

  /// Handed to the browser. The session arrives when the browser returns to the app or the website.
  redirected,

  /// The person closed the Google sheet or went back. Nothing to report.
  cancelled,
}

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

  // Google ----------------------------------------------------------------------------------

  GoogleSignIn? _google;

  /// Phones use Google's own account sheet when the client IDs are set. The website, and any phone without
  /// the IDs, use the browser flow.
  bool get _nativeGoogle {
    if (kIsWeb || AppConfig.googleWebClientId.isEmpty) return false;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => true,
      TargetPlatform.iOS => AppConfig.googleIosClientId.isNotEmpty,
      _ => false,
    };
  }

  GoogleSignIn get _googleClient => _google ??= GoogleSignIn(
        scopes: const ['email', 'profile'],
        clientId: defaultTargetPlatform == TargetPlatform.iOS ? AppConfig.googleIosClientId : null,
        serverClientId: AppConfig.googleWebClientId,
      );

  /// Signs in, or signs up when the Google account is new (the app then asks for the missing profile details).
  /// Never throws for a cancel. Any other failure is thrown for the caller to show with [friendlyMessage].
  Future<GoogleOutcome> signInWithGoogle() async {
    if (_nativeGoogle) {
      try {
        return await _nativeGoogleSignIn();
      } on PlatformException catch (e) {
        final code = e.code.toLowerCase();
        if (code.contains('cancel')) return GoogleOutcome.cancelled;
        if (code.contains('network')) throw const AppException('No internet connection. Check your network and try again.');
        // Anything else is a set up problem on this phone (wrong SHA-1, missing Play services). The browser flow
        // does not depend on any of that, so use it instead of leaving the person stuck.
        await reportError(e, StackTrace.current, where: 'google_native_fallback');
      }
    }
    await _browserGoogleSignIn();
    return GoogleOutcome.redirected;
  }

  Future<GoogleOutcome> _nativeGoogleSignIn() async {
    final google = _googleClient;
    // Forget the previous Google account so the account chooser always opens: people share phones and have
    // more than one Google account.
    try {
      await google.signOut();
    } catch (_) {}
    final account = await google.signIn();
    if (account == null) return GoogleOutcome.cancelled;
    final tokens = await account.authentication;
    final idToken = tokens.idToken;
    if (idToken == null) throw const AppException('Google did not return your sign in. Try again.');
    await _client.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: idToken, accessToken: tokens.accessToken);
    return GoogleOutcome.signedIn;
  }

  Future<void> _browserGoogleSignIn() async {
    final launched = await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kIsWeb ? Uri.base.origin : AppConfig.oauthRedirect,
      authScreenLaunchMode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      // Always show the account chooser instead of silently picking the last Google account.
      queryParams: const {'prompt': 'select_account'},
    );
    if (!launched) throw const AppException('We could not open the Google sign in page. Check your browser and try again.');
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
    // Also sign out of Google on this phone so the next sign in shows the account chooser.
    try {
      await _google?.signOut();
    } catch (_) {}
  }

  Future<bool> usernameAvailable(String username) async {
    final res = await _client.rpc('username_available', params: {'p_username': username.trim().toLowerCase()});
    return res == true;
  }
}
