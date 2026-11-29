import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Plays one voice note at a time. Starting another stops the first, and the speed (1x, 1.5x, 2x) sticks.
class VoicePlayer extends ChangeNotifier {
  VoicePlayer._() {
    _player.onPlayerStateChanged.listen((s) {
      playing = s == PlayerState.playing;
      notifyListeners();
    });
    _player.onPositionChanged.listen((d) {
      position = d;
      notifyListeners();
    });
    _player.onDurationChanged.listen((d) {
      total = d;
      notifyListeners();
    });
    _player.onPlayerComplete.listen((_) {
      playing = false;
      position = Duration.zero;
      notifyListeners();
    });
  }

  static final VoicePlayer instance = VoicePlayer._();

  final AudioPlayer _player = AudioPlayer();

  /// Message id of the note that is loaded (playing or paused).
  String? currentId;
  bool playing = false;
  bool loading = false;
  Duration position = Duration.zero;
  Duration? total;
  double speed = 1;

  bool isCurrent(String id) => currentId == id;

  Future<void> toggle(String id, Future<String?> Function() urlFor) async {
    if (currentId == id) {
      if (playing) {
        await _player.pause();
      } else {
        await _player.resume();
      }
      return;
    }
    loading = true;
    currentId = id;
    position = Duration.zero;
    total = null;
    playing = false;
    notifyListeners();
    try {
      final url = await urlFor();
      if (url == null) throw StateError('no url');
      if (currentId != id) return; // another note was chosen while this one loaded
      await _player.setPlaybackRate(speed);
      await _player.play(UrlSource(url));
    } catch (_) {
      if (currentId == id) {
        currentId = null;
        playing = false;
      }
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> seek(String id, Duration to) async {
    if (currentId != id) return;
    await _player.seek(to);
  }

  Future<void> cycleSpeed() async {
    speed = speed == 1 ? 1.5 : (speed == 1.5 ? 2 : 1);
    await _player.setPlaybackRate(speed);
    notifyListeners();
  }

  Future<void> stop() async {
    currentId = null;
    playing = false;
    position = Duration.zero;
    await _player.stop();
    notifyListeners();
  }
}
