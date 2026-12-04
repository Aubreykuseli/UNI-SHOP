import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../utils/errors.dart';

/// One source of truth for "are we online", used by the offline banner and by screens that
/// refresh themselves when the connection comes back.
///
/// The phone's connection type says whether a network is joined, not whether data flows (Wi-Fi without
/// internet, a mobile plan with no data). So when a request fails, or the app returns to the foreground,
/// a tiny probe asks the server for its health page: any answer means the server is reachable.
/// While offline the probe repeats (every few seconds, slowing down), so the app notices by itself
/// when data is back. While online nothing is sent, which keeps data use at zero.
class NetworkStatus extends ChangeNotifier with WidgetsBindingObserver {
  NetworkStatus({Connectivity? connectivity, Future<bool> Function()? probe, bool autoStart = true})
      : _connectivity = connectivity ?? Connectivity(),
        _probe = probe ?? _defaultProbe {
    onNetworkFailure = reportFailure;
    if (autoStart) start();
  }

  final Connectivity _connectivity;
  final Future<bool> Function() _probe;

  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _retry;
  Timer? _backOnline;
  bool _interfaceUp = true;
  bool _reachable = true;
  bool _showBackOnline = false;
  bool _checking = false;
  int _failedProbes = 0;
  final _reconnect = StreamController<void>.broadcast();

  /// True when data should work.
  bool get online => _interfaceUp && _reachable;

  /// True for a short while right after the connection returns, for the green "Back online" strip.
  bool get showBackOnline => _showBackOnline && online;

  /// Fires once each time the app goes from offline to online.
  Stream<void> get onReconnect => _reconnect.stream;

  static Future<bool> _defaultProbe() async {
    if (kIsWeb) return true; // browsers block cross origin probes; rely on the connection type
    try {
      await http
          .get(Uri.parse('${AppConfig.supabaseUrl}/auth/v1/health'), headers: {'apikey': AppConfig.supabaseAnonKey})
          .timeout(const Duration(seconds: 6));
      return true; // any HTTP answer, even an error status, means the server can be reached
    } catch (_) {
      return false;
    }
  }

  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    try {
      _interfaceUp = (await _connectivity.checkConnectivity()).any((r) => r != ConnectivityResult.none);
    } catch (_) {
      _interfaceUp = true;
    }
    _sub = _connectivity.onConnectivityChanged.listen((r) {
      final up = r.any((e) => e != ConnectivityResult.none);
      if (up == _interfaceUp && up == online) return;
      _interfaceUp = up;
      if (!up) {
        _set(reachable: false);
      } else {
        check();
      }
    });
    if (!_interfaceUp) _set(reachable: false);
  }

  /// A request failed with a network error: confirm whether we are really offline.
  void reportFailure() {
    if (!online) return; // already known, the retry timer is running
    check();
  }

  /// Asks the server whether it can be reached and updates the state.
  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    try {
      final ok = _interfaceUp && await _probe();
      _failedProbes = ok ? 0 : _failedProbes + 1;
      _set(reachable: ok);
    } finally {
      _checking = false;
    }
  }

  void _set({required bool reachable}) {
    final before = online;
    _reachable = reachable;
    final after = online;
    _retry?.cancel();
    if (!after) {
      // Keep looking: every 4 seconds at first, then every 15.
      _retry = Timer(Duration(seconds: _failedProbes < 5 ? 4 : 15), check);
    }
    if (before != after) {
      if (after) {
        _showBackOnline = true;
        _backOnline?.cancel();
        _backOnline = Timer(const Duration(milliseconds: 2800), () {
          _showBackOnline = false;
          notifyListeners();
        });
        _reconnect.add(null);
      } else {
        _showBackOnline = false;
      }
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  @override
  void dispose() {
    onNetworkFailure = null;
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _retry?.cancel();
    _backOnline?.cancel();
    _reconnect.close();
    super.dispose();
  }
}
