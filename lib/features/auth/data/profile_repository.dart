import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/storage_check.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/image_pipeline.dart';
import 'models.dart';
import '../../../core/utils/text_case.dart';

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
    required Gender gender,
    required DateTime dateOfBirth,
    required String collegeId,
    required String campusId,
    required AppRole role,
    String? bio,
    SellerDetails? seller,
  }) async {
    final rows = await _client.from('profiles').update({
      'username': username.trim().toLowerCase(),
      'full_name': properName(fullName),
      'phone': phone,
      'gender': gender.wire,
      'date_of_birth': dateOnly(dateOfBirth),
      'college_id': collegeId,
      'campus_id': campusId,
      'role': role.name,
      'bio': (bio ?? '').trim().isEmpty ? null : bio!.trim(),
      if (seller != null) ...seller.toProfileMap(),
      'profile_completed': true,
    }).eq('id', _uid).select('id');
    if ((rows as List).isEmpty) throw const AppException('Your profile could not be saved. Sign in again, then try again.');
  }

  /// A buyer becomes a seller. The same account keeps buying.
  Future<void> becomeSeller(SellerDetails seller) async {
    final rows = await _client.from('profiles').update({'role': 'seller', ...seller.toProfileMap()}).eq('id', _uid).select('id');
    if ((rows as List).isEmpty) throw const AppException('Your account could not be updated. Sign in again, then try again.');
  }

  /// Uploads to the avatars bucket and proves the whole file can be read back, trying up to three times.
  Future<void> _putVerified(String path, Uint8List bytes, String what) async {
    Object? last;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await _client.storage.from('avatars').uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: ImageKind.sniff(bytes).mime, cacheControl: '0', upsert: true),
            );
        await ensureServed(Uri.parse(avatarUrl(path)!), what: what, expectedBytes: bytes.length);
        return;
      } catch (e) {
        last = e;
        if (attempt < 2) await Future<void>.delayed(Duration(seconds: 1 << attempt));
      }
    }
    throw last!;
  }

  Future<void> uploadAvatar(Uint8List bytes) async {
    final path = '$_uid/avatar_${DateTime.now().millisecondsSinceEpoch}.${ImageKind.sniff(bytes).ext}';
    await _putVerified(path, bytes, 'profile photo');
    final rows = await _client.from('profiles').update({'avatar_path': path}).eq('id', _uid).select('id');
    if ((rows as List).isEmpty) throw const AppException('Your profile photo could not be saved. Try again.');
  }

  /// ID and selfie go to a private bucket. A database trigger marks the
  /// profile as pending and a reviewer decides from the Supabase dashboard.
  Future<void> submitVerification({required Uint8List idImage, required Uint8List selfie}) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final idKind = ImageKind.sniff(idImage);
    final selfieKind = ImageKind.sniff(selfie);
    final idPath = '$_uid/id_$ts.${idKind.ext}';
    final selfiePath = '$_uid/selfie_$ts.${selfieKind.ext}';
    final storage = _client.storage.from('verification');
    await storage.uploadBinary(idPath, idImage, fileOptions: FileOptions(contentType: idKind.mime, cacheControl: '0', upsert: false));
    await storage.uploadBinary(selfiePath, selfie, fileOptions: FileOptions(contentType: selfieKind.mime, cacheControl: '0', upsert: false));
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

  Future<List<BlockedUser>> blockedUsers() async {
    final rows = await _client.rpc('my_blocked_users') as List;
    return rows.map((r) => BlockedUser.fromMap(Map<String, dynamic>.from(r as Map))).toList();
  }

  Future<void> setRecommend(String userId, bool on) async {
    if (on) {
      await _client.from('recommendations').insert({'recommender_id': _uid, 'recommended_id': userId});
    } else {
      await _client.from('recommendations').delete().eq('recommender_id', _uid).eq('recommended_id', userId);
    }
  }

  /// Saves changes to my profile. A write that the server accepts but applies to no row (an expired
  /// session or a blocked update) used to look like success and then the old values came back on the next
  /// refresh. It is now reported.
  Future<void> updateMine(Map<String, dynamic> values) async {
    final rows = await _client.from('profiles').update(values).eq('id', _uid).select('id');
    if ((rows as List).isEmpty) throw const AppException('Your changes were not saved. Sign in again, then try again.');
  }

  Future<void> uploadCover(Uint8List bytes) async {
    final path = '$_uid/cover_${DateTime.now().millisecondsSinceEpoch}.${ImageKind.sniff(bytes).ext}';
    await _putVerified(path, bytes, 'cover photo');
    final rows = await _client.from('profiles').update({'cover_path': path}).eq('id', _uid).select('id');
    if ((rows as List).isEmpty) throw const AppException('Your cover photo could not be saved. Try again.');
  }

  /// Removes my profile photo: the profile shows initials again. The file is deleted from storage afterwards;
  /// if that fails the photo is already gone from the profile, so it is not reported.
  Future<void> removeAvatar() => _removePhoto(column: 'avatar_path', what: 'profile photo');

  /// Removes my cover photo.
  Future<void> removeCover() => _removePhoto(column: 'cover_path', what: 'cover photo');

  Future<void> _removePhoto({required String column, required String what}) async {
    final row = await _client.from('profiles').select(column).eq('id', _uid).maybeSingle();
    final path = row?[column] as String?;
    final rows = await _client.from('profiles').update({column: null}).eq('id', _uid).select('id');
    if ((rows as List).isEmpty) throw AppException('Your $what could not be removed. Try again.');
    if (path != null && path.isNotEmpty && path.startsWith('$_uid/')) {
      try {
        await _client.storage.from('avatars').remove([path]);
      } catch (_) {/* the profile no longer points at it */}
    }
  }

  Future<void> deleteDeviceToken(String token) async {
    await _client.from('device_tokens').delete().eq('token', token);
  }
}
