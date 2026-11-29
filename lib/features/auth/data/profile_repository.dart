import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/storage_check.dart';
import '../../../core/utils/errors.dart';
import 'models.dart';

class ProfileRepository {
  ProfileRepository(this._client);
  final SupabaseClient _client;

  String get _uid => _client.auth.currentUser!.id;

  Future<Profile?> fetchMine() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await _client
        .from('profiles')
        .select('*, colleges(name, short_name), campuses(name)')
        .eq('id', uid)
        .maybeSingle();
    return row == null ? null : Profile.fromMap(row);
  }

  String? avatarUrl(String? path) =>
      path == null || path.isEmpty ? null : _client.storage.from('avatars').getPublicUrl(path);

  /// Finishes a profile for someone who signed in with Google.
  Future<void> completeProfile({
    required String username,
    required String fullName,
    required String phone,
    required String collegeId,
    required String campusId,
    required AppRole role,
    String? bio,
    SellerDetails? seller,
  }) async {
    await _client.from('profiles').update({
      'username': username.trim().toLowerCase(),
      'full_name': fullName.trim(),
      'phone': phone,
      'college_id': collegeId,
      'campus_id': campusId,
      'role': role.name,
      'bio': (bio ?? '').trim().isEmpty ? null : bio!.trim(),
      if (seller != null) ...seller.toProfileMap(),
      'profile_completed': true,
    }).eq('id', _uid);
  }

  /// A buyer becomes a seller. The same account keeps buying.
  Future<void> becomeSeller(SellerDetails seller) async {
    await _client.from('profiles').update({'role': 'seller', ...seller.toProfileMap()}).eq('id', _uid);
  }

  Future<void> uploadAvatar(Uint8List bytes) async {
    final path = '$_uid/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _client.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg', cacheControl: '31536000', upsert: true),
        );
    await ensureServed(Uri.parse(avatarUrl(path)!), what: 'profile photo');
    final rows = await _client.from('profiles').update({'avatar_path': path}).eq('id', _uid).select('id');
    if ((rows as List).isEmpty) throw const AppException('Your profile photo could not be saved. Please try again.');
  }

  /// ID and selfie go to a private bucket. A database trigger marks the
  /// profile as pending and a reviewer decides from the Supabase dashboard.
  Future<void> submitVerification({required Uint8List idImage, required Uint8List selfie}) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final idPath = '$_uid/id_$ts.jpg';
    final selfiePath = '$_uid/selfie_$ts.jpg';
    const opts = FileOptions(contentType: 'image/jpeg', cacheControl: '0', upsert: false);
    final storage = _client.storage.from('verification');
    await storage.uploadBinary(idPath, idImage, fileOptions: opts);
    await storage.uploadBinary(selfiePath, selfie, fileOptions: opts);
    await _client.from('verification_requests').insert({
      'user_id': _uid,
      'id_image_path': idPath,
      'selfie_path': selfiePath,
    });
  }

  Future<void> saveDeviceToken(String token, String platform) async {
    await _client.from('device_tokens').upsert(
      {'user_id': _uid, 'token': token, 'platform': platform, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      onConflict: 'token',
    );
  }

  // Public profiles and recommendations -------------------------------------------------

  Future<PublicProfile?> publicProfile(String userId) async {
    final res = await _client.rpc('public_profile', params: {'p_user': userId});
    return res == null ? null : PublicProfile(Map<String, dynamic>.from(res as Map));
  }

  Future<List<Recommender>> recommenders(String userId, {DateTime? after}) async {
    final rows = await _client.rpc('profile_recommendations', params: {
      'p_user': userId,
      'p_after': after?.toUtc().toIso8601String(),
      'p_limit': 20,
    }) as List;
    return rows.map((r) => Recommender.fromMap(r as Map<String, dynamic>)).toList();
  }

  /// WhatsApp number and meeting spot a seller shares. Null when it is not a seller.
  Future<({String? whatsapp, String? meetingArea})?> contact(String userId) async {
    final res = await _client.rpc('get_profile_contact', params: {'p_user': userId});
    if (res == null) return null;
    final m = Map<String, dynamic>.from(res as Map);
    return (whatsapp: m['whatsapp'] as String?, meetingArea: m['meeting_area'] as String?);
  }

  Future<void> setRecommend(String userId, bool on) async {
    if (on) {
      await _client.from('recommendations').insert({'recommender_id': _uid, 'recommended_id': userId});
    } else {
      await _client.from('recommendations').delete().eq('recommender_id', _uid).eq('recommended_id', userId);
    }
  }

  Future<void> updateMine(Map<String, dynamic> values) async {
    await _client.from('profiles').update(values).eq('id', _uid);
  }

  Future<void> uploadCover(Uint8List bytes) async {
    final path = '$_uid/cover_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _client.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg', cacheControl: '31536000', upsert: true),
        );
    await ensureServed(Uri.parse(avatarUrl(path)!), what: 'cover photo');
    final rows = await _client.from('profiles').update({'cover_path': path}).eq('id', _uid).select('id');
    if ((rows as List).isEmpty) throw const AppException('Your cover photo could not be saved. Please try again.');
  }

  Future<void> deleteDeviceToken(String token) async {
    await _client.from('device_tokens').delete().eq('token', token);
  }
}
