import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// A finished voice note, ready to upload.
class RecordedVoice {
  const RecordedVoice({required this.bytes, required this.durationMs, required this.ext, required this.mime});
  final Uint8List bytes;
  final int durationMs;
  final String ext;
  final String mime;
}

enum VoiceStart { started, denied, failed }

/// Records one voice note at a time (mono, low bit rate: about 6 KB per second, so a minute is under 400 KB).
/// Phones record AAC in an m4a file; browsers record Opus in webm.
class VoiceRecorder {
  VoiceRecorder() : _rec = AudioRecorder();

  /// Longest voice note.
  static const maxDuration = Duration(minutes: 5);

  /// Anything shorter than this is treated as an accidental tap and discarded.
  static const minDuration = Duration(milliseconds: 900);

  final AudioRecorder _rec;
  DateTime? _startedAt;
  bool _active = false;

  bool get active => _active;
  Duration get elapsed => _startedAt == null ? Duration.zero : DateTime.now().difference(_startedAt!);

  Future<VoiceStart> start() async {
    try {
      if (!await _rec.hasPermission()) return VoiceStart.denied;
      var path = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        path = '${dir.path}/vn_${DateTime.now().microsecondsSinceEpoch}.m4a';
      }
      await _rec.start(
        RecordConfig(
          encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc,
          bitRate: 48000,
          numChannels: 1,
        ),
        path: path,
      );
      _startedAt = DateTime.now();
      _active = true;
      return VoiceStart.started;
    } catch (_) {
      _active = false;
      return VoiceStart.failed;
    }
  }

  /// Loudness from 0 to 1, about eight times a second, for the live bars.
  Stream<double> levels() => _rec
      .onAmplitudeChanged(const Duration(milliseconds: 120))
      .map((a) => math.pow(((a.current + 55) / 55).clamp(0.0, 1.0), 1.4).toDouble());

  /// Stops and returns the recording, or null when it was too short or could not be read.
  Future<RecordedVoice?> finish() async {
    if (!_active) return null;
    final took = elapsed;
    _active = false;
    try {
      final path = await _rec.stop();
      if (path == null || took < minDuration) return null;
      final bytes = await XFile(path).readAsBytes();
      if (bytes.isEmpty) return null;
      return RecordedVoice(
        bytes: bytes,
        durationMs: took.inMilliseconds,
        ext: kIsWeb ? 'webm' : 'm4a',
        mime: kIsWeb ? 'audio/webm' : 'audio/mp4',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> cancel() async {
    _active = false;
    try {
      await _rec.cancel();
    } catch (_) {}
  }

  Future<void> dispose() async {
    try {
      await _rec.dispose();
    } catch (_) {}
  }
}
