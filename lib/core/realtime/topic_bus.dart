import 'dart:async';

import 'package:flutter/foundation.dart';

/// What changed on the server, as far as the screens care. Several tables can map to one topic.
enum Topic {
  /// Listings were added, edited, sold or removed.
  listings,

  /// The signed in person saved or unsaved something.
  favorites,

  /// Plan or payment rows of the signed in person.
  billing,

  /// The signed in person's own profile row.
  profile,

  /// The signed in person's identity verification request.
  verification,

  /// Deals (marked sold, confirmed, cancelled) the person is part of.
  deals,

  /// Reviews and recommendations.
  reviews,

  /// Categories, universities, campuses and plan prices.
  catalog,

  /// The signed in person's alert settings (changed here or on another device).
  alertPrefs,
}

/// Fans server changes out to the screens that care. Pure Dart, no network, so it can be tested.
///
/// Each subscriber is rate limited on its own, so a busy server cannot flood a phone:
///  * the first change starts a short "settle" timer (350 ms by default), so a burst of row changes
///    becomes one reload, and the screen still updates almost at once;
///  * after a reload there is a cool-down ([every]); changes during it run one more reload at its end;
///  * reloads never overlap: changes that arrive while one is running wait for it.
class TopicBus {
  final Set<LiveSubscription> _subs = {};

  /// Calls [onChange] whenever any of [topics] changes. At most one call per [every].
  LiveSubscription listen(
    Set<Topic> topics,
    FutureOr<void> Function() onChange, {
    Duration every = const Duration(seconds: 3),
    Duration settle = const Duration(milliseconds: 350),
  }) {
    final sub = LiveSubscription._(this, topics, onChange, every, settle);
    _subs.add(sub);
    return sub;
  }

  void emit(Topic topic) {
    for (final s in _subs.toList()) {
      if (s.topics.contains(topic)) s._poke();
    }
  }

  /// Everything may have changed (connection came back, app returned to the foreground).
  void emitAll() {
    for (final s in _subs.toList()) {
      s._poke();
    }
  }

  @visibleForTesting
  int get subscriberCount => _subs.length;
}

enum _State { idle, settling, running, cooling }

class LiveSubscription {
  LiveSubscription._(this._bus, this.topics, this._onChange, this._every, this._settle);

  /// A subscription that never fires. Used when live updates are not set up (for example in tests).
  LiveSubscription.none()
      : _bus = null,
        topics = const {},
        _onChange = _noop,
        _every = Duration.zero,
        _settle = Duration.zero;

  static void _noop() {}

  final TopicBus? _bus;
  final Set<Topic> topics;
  final FutureOr<void> Function() _onChange;
  final Duration _every;
  final Duration _settle;

  _State _state = _State.idle;
  Timer? _timer;
  bool _again = false;
  bool _cancelled = false;

  void _poke() {
    if (_cancelled) return;
    switch (_state) {
      case _State.idle:
        _state = _State.settling;
        _timer = Timer(_settle, _fire);
      case _State.settling:
        break; // already scheduled
      case _State.running:
      case _State.cooling:
        _again = true;
    }
  }

  Future<void> _fire() async {
    _timer = null;
    if (_cancelled) return;
    _state = _State.running;
    _again = false;
    try {
      await _onChange();
    } catch (e, st) {
      debugPrint('[live] refresh failed: ${e.runtimeType}: $e\n$st');
    }
    if (_cancelled) return;
    _state = _State.cooling;
    _timer = Timer(_every, () {
      _timer = null;
      if (_cancelled) return;
      if (_again) {
        _again = false;
        unawaited(_fire());
      } else {
        _state = _State.idle;
      }
    });
  }

  void cancel() {
    _cancelled = true;
    _timer?.cancel();
    _timer = null;
    _bus?._subs.remove(this);
  }
}
