import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'upload_service.dart';

/// Android and iOS: POSTs the bytes in 16 KB chunks and reports real progress.
/// Returns the HTTP status code.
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
}) async {
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await http.postUrl(uri);
    token?.onCancel = () {
      try {
        req.abort();
      } catch (_) {}
    };
    req.headers
      ..set('Authorization', 'Bearer $jwt')
      ..set('apikey', anonKey)
      ..set('Content-Type', contentType)
      ..set('cache-control', 'max-age=$cacheSeconds')
      ..set('x-upsert', upsert ? 'true' : 'false');
    req.contentLength = bytes.length;

    const chunk = 16 * 1024;
    for (var i = 0; i < bytes.length; i += chunk) {
      if (token?.cancelled == true) throw const UploadCancelled();
      final end = min(i + chunk, bytes.length);
      req.add(Uint8List.sublistView(bytes, i, end));
      await req.flush();
      onProgress?.call(end, bytes.length);
    }
    final res = await req.close();
    await res.drain<void>();
    return res.statusCode;
  } on SocketException {
    if (token?.cancelled == true) throw const UploadCancelled();
    rethrow;
  } on HttpException {
    if (token?.cancelled == true) throw const UploadCancelled();
    rethrow;
  } finally {
    http.close(force: true);
  }
}
