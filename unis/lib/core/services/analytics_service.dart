import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'action_queue.dart';

/// Batches listing events and sends them in one rate limited call. Signed in people are
/// identified by the server; guests use a random per-install key that holds no personal data.
class AnalyticsService with WidgetsBindingObserver {
  AnalyticsService(this._prefs, this._queue) {
    WidgetsBinding.instance.addObserver(this);
    _key = _prefs.getString(_keyName) ?? _newKey();
    _timer = Timer.periodic(const Duration(seconds: 12), (_) => flush());
  }

  static const _keyName = 'viewer_key';
  final SharedPreferences _prefs;
  final ActionQueue _queue;
  late final String _key;
  late final Timer _timer;
  Timer? _soon;
  final List<Map<String, dynamic>> _events = [];
  final Set<String> _seenThisSession = {};

  String _newKey() {
    final r = Random.secure();
    final k = List.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
    _prefs.setString(_keyName, k);
    return k;
  }

  /// [once] drops repeats of the same event for the same listing in this session.
  void track(String listingId, String type, {bool once = false}) {
    if (once && !_seenThisSession.add('$type:$listingId')) return;
    _events.add({'listing_id': listingId, 'type': type, 'key': _key});
    if (_events.length >= 20) {
      flush();
    } else {
      // Sent almost at once (a short wait groups a burst into one call), so the seller's dashboard moves live.
      _soon?.cancel();
      _soon = Timer(const Duration(milliseconds: 1200), flush);
    }
  }

  Future<void> flush() async {
    if (_events.isEmpty) return;
    final batch = List<Map<String, dynamic>>.of(_events.take(50));
    _events.removeRange(0, batch.length);
    try {
      // Waits in the offline queue if there is no connection.
      await _queue.run('track', {'events': batch});
    } catch (e) {
      // Analytics must never bother the person. Drop the batch on a real error, but leave a trace for debugging.
      debugPrint('[analytics] batch dropped: ${e.runtimeType}: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) flush();
  }

  void dispose() {
    _timer.cancel();
    _soon?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}
