import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'storage_check.dart';

/// Uploads one chat attachment and inserts its message. The storage path comes from the message id,
/// so running it again after a dropped connection can never create a second copy.
Future<void> sendChatMedia(
  SupabaseClient client, {
  required String id,
  required String conversationId,
  required String kind, // image | file | voice
  required Uint8List bytes,
  required String ext,
  required String contentType,
  String? fileName,
  int? durationMs,
}) async {
  final uid = client.auth.currentUser!.id;
  final path = '$conversationId/$uid/$id.$ext';
  try {
    await client.storage.from('chat').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, cacheControl: '3600', upsert: false),
        );
  } on StorageException catch (e) {
    final duplicate = e.statusCode == '409' || e.message.toLowerCase().contains('already exists') || e.message.toLowerCase().contains('duplicate');
    if (!duplicate) rethrow; // already uploaded by an earlier attempt
  }
  // Images and small documents are read back and their size compared, so a cut-off upload is caught before the
  // message is sent (a big file is not downloaded again just to check it).
  if (kind == 'image' || bytes.length <= 2 * 1024 * 1024) {
    final signed = await client.storage.from('chat').createSignedUrl(path, 120);
    await ensureServed(Uri.parse(signed), what: kind == 'image' ? 'photo' : 'file', expectedBytes: bytes.length);
  }
  try {
    await client.from('messages').insert({
      'id': id,
      'conversation_id': conversationId,
      'sender_id': uid,
      'kind': kind,
      if (kind == 'image') 'image_path': path else 'file_path': path,
      if (kind != 'image') 'file_name': fileName,
      'file_size': bytes.length,
      'file_mime': contentType,
      if (durationMs != null) 'duration_ms': durationMs,
    });
  } on PostgrestException catch (e) {
    if (e.code != '23505') rethrow; // the message already exists
  }
}
