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
  'cooldown': 'Please wait a minute before requesting another code.',
  'username_taken': 'That username is taken. Try another.',
  'weak_password': 'Choose a stronger password with 8 or more characters, upper and lower case letters and a number.',
  'invalid_proof': 'Your email verification expired. Verify your email again.',
  'content_not_allowed': 'Some text contains language that is not allowed. Edit it and try again.',
  'invalid_request': 'Some details are missing or not valid. Check them and try again.',
  'charge_failed': 'We could not start the payment. Check the number and try again.',
  'unauthorized': 'Please sign in again to continue.',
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
    if (error.code == 'invalid_credentials' || m.contains('invalid login')) {
      return 'Email or password is not correct.';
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
    if (m.contains('recommend_requires_contact')) return 'Chat with this person first, then you can recommend them.';
    if (m.contains('recommendations_disabled')) return 'This person has turned recommendations off.';
    if (m.contains('review_requires_contact')) return 'Message the seller first, then you can leave a review.';
    if (m.contains('listing_unavailable')) return 'This listing is no longer available.';
    if (m.contains('own_listing')) return 'This is your own listing.';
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

const _offline = 'No connection. Check your internet and try again.';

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

/// True for errors caused by having no connection, where an action can wait and retry.
bool isNetworkError(Object e) {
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
