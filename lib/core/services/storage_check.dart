import 'package:http/http.dart' as http;

import '../utils/errors.dart';

/// Makes sure a file that was just uploaded can really be read back from storage.
/// Without this, an upload can report success while the server refuses to serve the file
/// (for example a private bucket or a missing policy), and the photo then silently vanishes.
/// Network trouble (offline, timeout) is ignored here, only a clear refusal from the server counts.
Future<void> ensureServed(Uri url, {String what = 'photo'}) async {
  final http.Response r;
  try {
    r = await http.get(url, headers: {'Range': 'bytes=0-0'}).timeout(const Duration(seconds: 12));
  } catch (_) {
    return;
  }
  if (r.statusCode >= 200 && r.statusCode < 300) return;
  throw AppException('Your $what uploaded, but the server would not give it back (code ${r.statusCode}). Please try again. If it keeps happening, the storage bucket needs fixing.');
}
