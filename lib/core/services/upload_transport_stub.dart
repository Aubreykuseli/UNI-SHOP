import 'dart:typed_data';

import 'upload_service.dart';

/// Web: no chunked raw upload. Returning null makes [UploadService] use the SDK upload.
Future<int?> rawUpload({
  required Uri uri,
  required String jwt,
  required String anonKey,
  required Uint8List bytes,
  required String contentType,
  required int cacheSeconds,
  required bool upsert,
  void Function(int sent, int total)? onProgress,
  UploadToken? token,
}) async =>
    null;
