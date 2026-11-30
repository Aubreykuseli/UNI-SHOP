import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_config.dart';
import 'models.dart';

enum CodePurpose { signup, reset }

class RegistrationPayload {
  const RegistrationPayload({
    required this.email,
    required this.proof,
    required this.password,
    required this.fullName,
    required this.username,
    required this.phone,
    required this.gender,
    required this.dateOfBirth,
    required this.collegeId,
    required this.campusId,
    required this.role,
    this.bio,
    this.seller,
  });

  final String email;
  final String proof;
  final String password;
  final String fullName;
  final String username;
  final String phone;
  final Gender gender;
  final DateTime dateOfBirth;
  final String collegeId;
  final String campusId;
  final AppRole role;
  final String? bio;
  final SellerDetails? seller;

  Map<String, dynamic> toJson() => {
        'gender': gender.wire,
        'dateOfBirth': dateOnly(dateOfBirth),
        'email': email,
        'proof': proof,
        'password': password,
        'fullName': fullName,
        'username': username,
        'phone': phone,
        'collegeId': collegeId,
        'campusId': campusId,
        'role': role.name,
        'bio': (bio ?? '').trim().isEmpty ? null : bio!.trim(),
        if (seller != null)
          'seller': {
            'displayName': seller!.displayName,
            'whatsapp': seller!.whatsapp,
            'meetingArea': seller!.meetingArea,
            'categoryIds': seller!.categoryIds,
          },
      };
}

/// Talks to Supabase Auth and the auth edge functions. Codes are generated,
/// hashed, expired and rate limited on the server; the client never sees a hash.
class AuthRepository {
  AuthRepository(this._client);
  final SupabaseClient _client;

  Future<void> sendCode(String email, CodePurpose purpose) async {
    await _client.functions.invoke('auth-send-code', body: {'email': email.trim().toLowerCase(), 'purpose': purpose.name});
  }

  /// Returns a one-time proof token to pair with the next step.
  Future<String> verifyCode(String email, CodePurpose purpose, String code) async {
    final res = await _client.functions.invoke(
      'auth-verify-code',
      body: {'email': email.trim().toLowerCase(), 'purpose': purpose.name, 'code': code},
    );
    final data = res.data;
    if (data is Map && data['proof'] is String) return data['proof'] as String;
    throw const FormatException('Missing proof');
  }

  Future<void> register(RegistrationPayload payload) async {
    await _client.functions.invoke('auth-register', body: payload.toJson());
  }

  Future<void> resetPassword({required String email, required String proof, required String newPassword}) async {
    await _client.functions.invoke(
      'auth-reset-password',
      body: {'email': email.trim().toLowerCase(), 'proof': proof, 'password': newPassword},
    );
  }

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
