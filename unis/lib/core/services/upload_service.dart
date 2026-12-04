import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import 'upload_transport_stub.dart' if (dart.library.io) 'upload_transport_io.dart';

class UploadCancelled implements Exception {
  const UploadCancelled();
}

/// Lets a screen cancel an upload that is already on the wire.
class UploadToken {
  bool cancelled = false;
  void Function()? onCancel;

  void cancel() {
    cancelled = true;
    try {
      onCancel?.call();
    } catch (_) {}
  }
}

/// Uploads a file to Supabase Storage. On Android and iOS it sends the file in small chunks
/// so the screen can show real byte progress. On the web, or if the server does not accept a
/// raw body, it uses the SDK upload (no byte progress, the bar jumps to done).
class UploadService {
  UploadService(this._client);
  final SupabaseClient _client;

  Future<void> upload({
    required String bucket,
    required String path,
    required Uint8List bytes,
    String contentType = 'image/jpeg',
    int cacheSeconds = 31536000,
    bool upsert = true,
    void Function(int sent, int total)? onProgress,
    UploadToken? token,
  }) async {
    if (token?.cancelled == true) throw const UploadCancelled();
    final encoded = path.split('/').map(Uri.encodeComponent).join('/');
    final uri = Uri.parse('${AppConfig.supabaseUrl}/storage/v1/object/$bucket/$encoded');
    final jwt = _client.auth.currentSession?.accessToken ?? AppConfig.supabaseAnonKey;

    final status = await rawUpload(
      uri: uri,
      jwt: jwt,
      anonKey: AppConfig.supabaseAnonKey,
      bytes: bytes,
      contentType: contentType,
      cacheSeconds: cacheSeconds,
      upsert: upsert,
      onProgress: onProgress,
      token: token,
    );

    // null means raw upload is not available here (web). 400 and 415 mean the server wants the SDK format.
    if (status == null || status == 400 || status == 415) {
      if (token?.cancelled == true) throw const UploadCancelled();
      await _client.storage.from(bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, cacheControl: '$cacheSeconds', upsert: upsert),
          );
      onProgress?.call(bytes.length, bytes.length);
      return;
    }
    if (status >= 300) {
      throw StorageException('Upload failed', statusCode: '$status');
    }
  }
}
