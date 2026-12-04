import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kReleaseMode;
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// An error whose message is already safe and friendly to show.
class AppException implements Exception {
  const AppException(this.message);
  final String message;
  @override
  String toString() => message;
}

const _functionErrors = <String, String>{
  'email_taken': 'An account with this email already exists. Sign in instead.',
  'invalid_code': 'That code is not correct. Check it and try again.',
  'code_expired': 'That code has expired. Request a new one.',
  'too_many_attempts': 'Too many wrong codes. Request a new code to continue.',
  'rate_limited': 'Too many requests. Wait a little while and try again.',
  'cooldown': 'Wait a minute before requesting another code.',
  'username_taken': 'That username is taken. Try another.',
  'weak_password': 'Choose a stronger password.',
  'invalid_proof': 'Your email verification expired. Verify your email again.',
  'content_not_allowed': 'Some text contains language that is not allowed. Edit it and try again.',
  'invalid_request': 'Some details are missing or not valid. Check them and try again.',
  'invalid_mobile': 'Enter a valid Airtel or TNM mobile money number, for example 0999 123 456.',
  'invalid_operator': 'Choose your mobile money provider and try again.',
  'plan_unavailable': 'That plan is not available right now. Go back and choose a plan again.',
  'charge_failed': 'We could not start the payment. Check the number and try again.',
  'unauthorized': 'Sign in again to continue.',
};

/// Maps any thrown object to a short message that is safe to show to people.
String friendlyMessage(Object error) {
  _logRaw(error, null, 'friendlyMessage');
  if (error is AppException) return error.message;

  if (error is FunctionException) {
    final details = error.details;
    final code = details is Map ? details['error'] : null;
    if (code is String && _functionErrors.containsKey(code)) return _functionErrors[code]!;
    return 'Something went wrong on our side. Try again in a moment.';
  }

  if (error is AuthException) {
    final m = error.message.toLowerCase();
    final c = error.code ?? '';
    if (c == 'invalid_credentials' || m.contains('invalid login')) {
      return 'Email or password is not correct.';
    }
    // Email codes (sign up and password reset) come from Supabase Auth itself.
    if (c == 'otp_expired' || m.contains('token has expired') || m.contains('otp')) {
      return 'That code is not correct or has expired. Request a new one.';
    }
    if (c == 'weak_password' || m.contains('password should') || m.contains('weak')) {
      return 'Choose a stronger password.';
    }
    if (c == 'same_password') return 'Your new password must be different from your old one.';
    if (c == 'user_already_exists' || m.contains('already registered')) {
      return 'An account with this email already exists. Sign in instead.';
    }
    if (c == 'identity_already_exists' || c == 'email_exists') {
      return 'This email already has an account. Sign in with your password, or use the same Google account you signed up with.';
    }
    if (c == 'provider_disabled' || m.contains('provider is not enabled') || m.contains('unsupported provider')) {
      return 'Google sign in is not available right now. Use your email instead.';
    }
    if (c == 'bad_oauth_callback' || c == 'bad_oauth_state' || m.contains('access_denied') || m.contains('access denied')) {
      return 'Google sign in was cancelled. Try again when you are ready.';
    }
    if (c == 'oauth_provider_not_supported' || m.contains('nonce')) {
      return 'Google sign in could not be checked. Try again, or use your email.';
    }
    if (c == 'user_banned' || m.contains('banned')) return 'This account cannot sign in right now.';
    if (c == 'email_address_invalid') return 'That email address is not valid.';
    if (c == 'signup_disabled') return 'Sign ups are closed right now. Try again later.';
    if (m.contains('only request this after')) return 'Wait a minute before requesting another code.';
    if (c == 'over_email_send_rate_limit' || m.contains('email rate limit')) {
      return 'Too many emails were sent. Wait a while and try again.';
    }
    if (m.contains('rate limit') || error.statusCode == '429') {
      return 'Too many attempts. Wait a moment and try again.';
    }
    if (m.contains('network') || m.contains('socket')) return _offline;
    return 'We could not sign you in. Try again.';
  }

  if (error is PostgrestException) {
    final m = error.message.toLowerCase();
    if (m.contains('content_not_allowed')) return _functionErrors['content_not_allowed']!;
    if (m.contains('rate_limited')) return 'You are doing that too fast. Wait a moment and try again.';
    if (m.contains('recommend_requires_contact')) return 'Have a real chat with this person first, with messages from both of you, then you can recommend them.';
    if (m.contains('recommendations_disabled')) return 'This person has turned recommendations off.';
    if (m.contains('review_requires_contact')) return 'Chat with the seller first, with messages from both of you, then you can leave a review.';
    if (m.contains('listing_unavailable')) return 'This listing is no longer available.';
    if (m.contains('review_locked')) return 'A review cannot be moved to another seller.';
    if (m.contains('photo_limit')) return 'Free accounts can add 2 photos to a listing. Subscribe to add as many as you need.';
    if (m.contains('invalid_attachment')) return 'That attachment could not be sent. Try again.';
    if (m.contains('listing_limit')) return 'You have reached the free limit of 4 live listings. Choose a plan to post more, or mark a listing as sold or archive it to free a slot.';
    if (m.contains('own_listing')) return 'This is your own listing.';
    if (m.contains('linked_account')) return 'This is not available between accounts that look linked, for example accounts on the same phone or with the same number.';
    if (m.contains('account_suspended')) return 'Your account is suspended. Check your alerts for details and how to appeal.';
    if (m.contains('deal_requires_chat')) return 'You both need to message each other in the chat before you can mark this as sold to them.';
    if (m.contains('listing_not_active')) return 'This listing is not on sale right now.';
    if (m.contains('deal_not_found')) return 'This sale is no longer waiting for a decision.';
    if (m.contains('self_action')) return 'You cannot do that to yourself.';
    if (m.contains('review_requires_deal')) return 'You can review a seller after they mark a listing as sold to you and you confirm it.';
    if (m.contains('already_reviewed')) return 'You already reviewed this seller.';
    if (m.contains('review_pair_limit')) return 'You have reached the limit of reviews for this seller.';
    if (m.contains('duplicate_listing')) return 'You already have a live listing with this title and price.';
    if (m.contains('plan_required')) return 'Renew your plan to put this listing back on sale.';
    if (m.contains('appeal_not_available')) return 'This decision cannot be appealed.';
    if (m.contains('blocked') || error.code == '42501') return 'You cannot do that with this person right now.';
    if (m.contains('invalid_media_path')) return 'A photo could not be attached. Remove it and add it again.';
    if (error.code == '23505') {
      if (m.contains('reviews')) return 'You already reviewed this seller.';
      return _functionErrors['username_taken']!;
    }
    return 'Something went wrong. Try again in a moment.';
  }

  if (error is StorageException) return 'The file could not be uploaded. Check your connection and try again.';

  if (error is TimeoutException) return _offline;
  final s = error.runtimeType.toString();
  if (s.contains('ClientException') || s.contains('Socket')) return _offline;

  return 'Something went wrong. Try again in a moment.';
}

const _offline = 'You are offline. Check your connection and try again.';

/// Prints the real error to the console in debug runs, so the friendly message
/// never hides the cause.
void _logRaw(Object error, StackTrace? stack, String where) {
  if (kReleaseMode || error is AppException) return;
  final extra = switch (error) {
    PostgrestException e => ' [postgrest code=${e.code} details=${e.details} hint=${e.hint}]',
    AuthException e => ' [auth status=${e.statusCode} code=${e.code}]',
    FunctionException e => ' [function status=${e.status} details=${e.details}]',
    StorageException e => ' [storage status=${e.statusCode}]',
    _ => '',
  };
  debugPrint('[error] ($where) ${error.runtimeType}: $error$extra');
  if (stack != null) debugPrint('[error] stack:\n$stack');
}

/// Sends technical details to Sentry. Only ids go in tags, never personal data.
Future<void> reportError(Object error, StackTrace? stack, {String? where}) async {
  _logRaw(error, stack, where ?? 'reportError');
  if (error is AppException) return;
  if (error is AuthException && error.code == 'invalid_credentials') return;
  if (!Sentry.isEnabled) return;
  await Sentry.captureException(error, stackTrace: stack, withScope: (scope) {
    if (where != null) scope.setTag('where', where);
    final id = Supabase.instance.client.auth.currentUser?.id;
    if (id != null) scope.setUser(SentryUser(id: id));
  });
}

/// Set by the network status service so any failed request can ask it to re-check the connection.
void Function()? onNetworkFailure;

/// True for errors caused by having no connection, where an action can wait and retry.
bool isNetworkError(Object e) {
  final result = _looksLikeNetworkError(e);
  if (result) onNetworkFailure?.call();
  return result;
}

bool _looksLikeNetworkError(Object e) {
  if (e is TimeoutException) return true;
  if (e is AuthException) {
    final m = e.message.toLowerCase();
    return m.contains('socket') || m.contains('network') || m.contains('connection');
  }
  final s = e.runtimeType.toString();
  if (s.contains('ClientException') || s.contains('SocketException') || s.contains('HandshakeException')) return true;
  final text = e.toString().toLowerCase();
  return text.contains('failed host lookup') || text.contains('connection refused') || text.contains('network is unreachable') || text.contains('connection closed');
}
