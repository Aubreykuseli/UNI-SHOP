import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, defaultTargetPlatform, kIsWeb, kReleaseMode;
import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// Prints one line per Supabase request in debug runs, plus the real cause when one fails.
/// Nothing is printed in release builds. Authorization headers and bodies of successful
/// requests are never printed.
class LoggingHttpClient extends http.BaseClient {
  LoggingHttpClient([http.Client? inner]) : _inner = inner ?? http.Client();

  final http.Client _inner;

  static String _short(Uri u) {
    final path = u.path.length > 70 ? '${u.path.substring(0, 70)}...' : u.path;
    return '${u.host}$path${u.hasQuery ? '?...' : ''}';
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (kReleaseMode) return _inner.send(request);
    final sw = Stopwatch()..start();
    final tag = '${request.method} ${_short(request.url)}';
    try {
      final res = await _inner.send(request);
      if (res.statusCode < 400) {
        debugPrint('[net] OK   $tag -> ${res.statusCode} (${sw.elapsedMilliseconds} ms)');
        return res;
      }
      // Read the error body so it can be shown, then hand an identical response back.
      final bytes = await res.stream.toBytes();
      var body = String.fromCharCodes(bytes);
      if (body.length > 600) body = '${body.substring(0, 600)}...';
      debugPrint('[net] FAIL $tag -> ${res.statusCode} ${res.reasonPhrase ?? ''} (${sw.elapsedMilliseconds} ms)\n[net]      body: $body');
      return http.StreamedResponse(
        http.ByteStream.fromBytes(bytes),
        res.statusCode,
        contentLength: bytes.length,
        request: res.request,
        headers: res.headers,
        isRedirect: res.isRedirect,
        persistentConnection: res.persistentConnection,
        reasonPhrase: res.reasonPhrase,
      );
    } catch (e) {
      debugPrint('[net] FAIL $tag after ${sw.elapsedMilliseconds} ms\n[net]      ${e.runtimeType}: $e\n[net]      ${_hint(e)}');
      rethrow;
    }
  }

  static String _hint(Object e) {
    final t = e.toString().toLowerCase();
    if (t.contains('failed host lookup') || t.contains('nodename nor servname')) {
      return 'Hint: DNS could not find the server. Check DNS/VPN/proxy, or that the project URL is right.';
    }
    if (t.contains('failed to fetch') || t.contains('xmlhttprequest')) {
      return 'Hint (web): the browser blocked or could not reach the server. Usual causes: the network or '
          'ISP blocks *.supabase.co, a VPN/ad blocker/antivirus, CORS, or the Supabase project is paused.';
    }
    if (t.contains('handshake') || t.contains('certificate')) {
      return 'Hint: TLS problem. Check the device date/time and any antivirus HTTPS scanning.';
    }
    if (t.contains('timeout')) return 'Hint: the server did not answer in time. Slow or blocked connection.';
    if (t.contains('connection refused') || t.contains('connection closed') || t.contains('network is unreachable')) {
      return 'Hint: the connection was refused or dropped. Firewall or unstable network.';
    }
    return 'Hint: see the error above.';
  }
}

/// Runs once at startup in debug runs and prints whether the Supabase project is reachable,
/// so a "network error" can be told apart from a blocked network or a paused project.
abstract final class NetworkDiagnostics {
  static Future<void> run() async {
    if (kReleaseMode) return;
    final client = LoggingHttpClient();
    final base = AppConfig.supabaseUrl;
    final headers = {'apikey': AppConfig.supabaseAnonKey};
    debugPrint('[diag] ---- UNI-SHOP network check ----');
    debugPrint('[diag] platform: ${kIsWeb ? 'web (browser)' : defaultTargetPlatform.name}');
    debugPrint('[diag] project : $base');
    Future<void> probe(String label, String path) async {
      try {
        final res = await client.get(Uri.parse('$base$path'), headers: headers).timeout(const Duration(seconds: 12));
        final ok = res.statusCode < 400;
        debugPrint('[diag] ${ok ? 'PASS' : 'FAIL'} $label: HTTP ${res.statusCode}');
      } on TimeoutException {
        debugPrint('[diag] FAIL $label: no answer within 12 seconds');
      } catch (e) {
        debugPrint('[diag] FAIL $label: ${e.runtimeType}: $e');
      }
    }

    await probe('auth service', '/auth/v1/health');
    await probe('database api', '/rest/v1/categories?select=id&limit=1');
    debugPrint('[diag] If both PASS, the network and project are fine and the problem is in the app.');
    debugPrint('[diag] If both FAIL with "Failed to fetch" / host lookup, this network cannot reach Supabase.');
    debugPrint('[diag] HTTP 401/403 = key or policy problem; 404 = wrong project URL; 5xx/paused = restore the project in the Supabase dashboard.');
    debugPrint('[diag] --------------------------------');
    client.close();
  }
}
