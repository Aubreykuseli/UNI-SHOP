import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import 'errors.dart';

/// A full size image and its thumbnail, both processed.
class ProcessedImage {
  const ProcessedImage({required this.full, required this.thumb});
  final Uint8List full;
  final Uint8List thumb;
}

/// Picks an image, fixes orientation, resizes the long edge, strips EXIF
/// (including GPS) and re-encodes as JPEG, lowering quality until the file fits
/// the byte budget.
abstract final class ImagePipeline {
  static final ImagePicker _picker = ImagePicker();

  static Future<Uint8List?> pick(
    ImageSource source, {
    int maxEdge = 1280,
    int targetBytes = 200 * 1024,
    CameraDevice camera = CameraDevice.rear,
  }) async {
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: source,
        maxWidth: maxEdge.toDouble(),
        maxHeight: maxEdge.toDouble(),
        imageQuality: 92,
        preferredCameraDevice: camera,
      );
    } catch (_) {
      throw const AppException('We could not open the camera or gallery. Check app permissions in Settings.');
    }
    if (file == null) return null;
    return process(await file.readAsBytes(), maxEdge: maxEdge, targetBytes: targetBytes);
  }

  /// Several photos at once from the gallery, each returned with a thumbnail.
  static Future<List<ProcessedImage>> pickMany({int limit = 4, int maxEdge = 1280, int targetBytes = 200 * 1024}) async {
    final List<XFile> files;
    try {
      files = await _picker.pickMultiImage(
        maxWidth: maxEdge.toDouble(),
        maxHeight: maxEdge.toDouble(),
        imageQuality: 92,
        limit: limit,
      );
    } catch (_) {
      throw const AppException('We could not open your gallery. Check app permissions in Settings.');
    }
    final out = <ProcessedImage>[];
    for (final f in files.take(limit)) {
      out.add(await processWithThumb(await f.readAsBytes(), maxEdge: maxEdge, targetBytes: targetBytes));
    }
    return out;
  }

  /// Several photos for a chat, each resized and stripped of location data. Sharper than listing photos
  /// (screenshots of payments and receipts have small text that must stay readable).
  static Future<List<Uint8List>> pickChatImages({int limit = 5}) async {
    final List<XFile> files;
    try {
      files = await _picker.pickMultiImage(limit: limit < 2 ? 2 : limit, imageQuality: 92);
    } catch (_) {
      throw const AppException('We could not open your gallery. Check app permissions in Settings.');
    }
    final out = <Uint8List>[];
    for (final f in files.take(limit)) {
      out.add(await process(await f.readAsBytes(), maxEdge: 1600, targetBytes: 400 * 1024));
    }
    return out;
  }

  /// One gallery photo for a listing (used when only one slot is left, because the multi picker needs room for two).
  static Future<ProcessedImage?> pickGalleryOne({int maxEdge = 1280, int targetBytes = 200 * 1024}) async {
    final XFile? file;
    try {
      file = await _picker.pickImage(source: ImageSource.gallery, maxWidth: maxEdge.toDouble(), maxHeight: maxEdge.toDouble(), imageQuality: 92);
    } catch (_) {
      throw const AppException('We could not open your gallery. Check app permissions in Settings.');
    }
    if (file == null) return null;
    return processWithThumb(await file.readAsBytes(), maxEdge: maxEdge, targetBytes: targetBytes);
  }

  static Future<ProcessedImage?> pickCamera({int maxEdge = 1280, int targetBytes = 200 * 1024}) async {
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: maxEdge.toDouble(),
        maxHeight: maxEdge.toDouble(),
        imageQuality: 92,
      );
    } catch (_) {
      throw const AppException('We could not open the camera. Check app permissions in Settings.');
    }
    if (file == null) return null;
    return processWithThumb(await file.readAsBytes(), maxEdge: maxEdge, targetBytes: targetBytes);
  }

  static Future<ProcessedImage> processWithThumb(Uint8List source, {int maxEdge = 1280, int targetBytes = 200 * 1024}) async {
    final full = await process(source, maxEdge: maxEdge, targetBytes: targetBytes);
    final thumb = await FlutterImageCompress.compressWithList(
      full,
      minWidth: 320,
      minHeight: 320,
      quality: 70,
      format: CompressFormat.jpeg,
      keepExif: false,
    );
    return ProcessedImage(full: full, thumb: thumb);
  }

  static bool _isJpeg(Uint8List b) => b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;

  /// A whole JPEG starts with FF D8 and ends with FF D9. A file that does not is cut off or empty and would
  /// show as a black or grey box, so it is refused before it is uploaded.
  static bool _looksComplete(Uint8List b) {
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return false;
    final from = b.length > 64 ? b.length - 64 : 0;
    for (var i = b.length - 2; i >= from; i--) {
      if (b[i] == 0xFF && b[i + 1] == 0xD9) return true;
    }
    return false;
  }

  /// JPEG cannot store transparency. A PNG or WebP with a see through background (cut out product photos,
  /// logos, many profile pictures) turns BLACK when it is converted, on Android, iOS and the website alike.
  /// So anything that is not already a JPEG is first drawn on a white background (and scaled down to
  /// [maxEdge]), then converted. If it cannot be decoded here the original is passed on unchanged.
  static Future<Uint8List> _flattenOnWhite(Uint8List source, int maxEdge) async {
    if (_isJpeg(source)) return source;
    ui.Image? decoded;
    ui.Image? flat;
    try {
      final codec = await ui.instantiateImageCodec(source);
      final frame = await codec.getNextFrame();
      codec.dispose();
      decoded = frame.image;
      final w = decoded.width;
      final h = decoded.height;
      final scale = math.min(1.0, maxEdge / math.max(w, h));
      final tw = math.max(1, (w * scale).round());
      final th = math.max(1, (h * scale).round());
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(ui.Rect.fromLTWH(0, 0, tw.toDouble(), th.toDouble()), ui.Paint()..color = const ui.Color(0xFFFFFFFF));
      canvas.drawImageRect(
        decoded,
        ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        ui.Rect.fromLTWH(0, 0, tw.toDouble(), th.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      final picture = recorder.endRecording();
      flat = await picture.toImage(tw, th);
      picture.dispose();
      final data = await flat.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return source;
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (_) {
      return source;
    } finally {
      decoded?.dispose();
      flat?.dispose();
    }
  }

  static Future<Uint8List> process(Uint8List source, {required int maxEdge, required int targetBytes}) async {
    source = await _flattenOnWhite(source, maxEdge);
    var quality = 86;
    Uint8List? out;
    while (true) {
      out = await FlutterImageCompress.compressWithList(
        source,
        minWidth: maxEdge,
        minHeight: maxEdge,
        quality: quality,
        format: CompressFormat.jpeg,
        keepExif: false,
        autoCorrectionAngle: true,
      );
      if (out == null) throw const AppException('That image could not be processed. Try a different one.');
      if (out.length <= targetBytes || quality <= 45) break;
      quality -= 10;
    }
    if (!_looksComplete(out)) {
      throw const AppException('That image could not be processed. Try a different one.');
    }
    if (out.length > 3 * 1024 * 1024) {
      throw const AppException('That image is too large. Choose a smaller one.');
    }
    return out;
  }
}
