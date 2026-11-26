import 'dart:typed_data';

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

  static Future<Uint8List> process(Uint8List source, {required int maxEdge, required int targetBytes}) async {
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
    if (out.length > 3 * 1024 * 1024) {
      throw const AppException('That image is too large. Choose a smaller one.');
    }
    return out;
  }
}
