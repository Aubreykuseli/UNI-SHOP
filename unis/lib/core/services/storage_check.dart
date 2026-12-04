import 'package:http/http.dart' as http;

import '../utils/errors.dart';

/// Makes sure a file that was just uploaded can really be read back from storage, and that all of it is there.
/// Without this, an upload can report success while the server refuses to serve the file (a private bucket, a
/// missing policy) or keeps only part of it, and the photo then shows for a moment and turns blank.
///
/// It asks for the headers only (HEAD). It used to request "the first byte" of the file, which a download
/// network in between can store as if it were the whole file, so later loads returned one byte and the picture
/// went black. Where HEAD is not supported it downloads the file once, without any range, and compares the size.
///
/// Pass [expectedBytes] (the length that was uploaded) to catch a cut-off upload.
/// Network trouble (offline, timeout) is ignored here, only a clear answer from the server counts.
Future<void> ensureServed(Uri url, {String what = 'photo', int? expectedBytes}) async {
  final noCache = {'Cache-Control': 'no-cache'};
  http.Response? head;
  try {
    head = await http.head(url, headers: noCache).timeout(const Duration(seconds: 12));
  } catch (_) {
    head = null;
  }

  if (head != null && head.statusCode >= 200 && head.statusCode < 300) {
    final len = int.tryParse(head.headers['content-length'] ?? '');
    if (expectedBytes == null || len == null || len == expectedBytes) return;
    throw AppException('Your $what was only partly saved ($len of $expectedBytes bytes). Try again.');
  }

  // HEAD refused or failed: read the file itself once.
  final http.Response r;
  try {
    r = await http.get(url, headers: noCache).timeout(const Duration(seconds: 20));
  } catch (_) {
    return;
  }
  if (r.statusCode < 200 || r.statusCode >= 300) {
    throw AppException('Your $what uploaded, but the server would not give it back (code ${r.statusCode}). Try again. If it keeps happening, the storage bucket needs fixing.');
  }
  if (expectedBytes != null && r.bodyBytes.length != expectedBytes) {
    throw AppException('Your $what was only partly saved (${r.bodyBytes.length} of $expectedBytes bytes). Try again.');
  }
}
