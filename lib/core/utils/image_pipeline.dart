import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import 'errors.dart';

/// A picture as it will be uploaded. [thumb] is the very same bytes as [full]: pictures are no longer
/// resized, compressed or turned into a smaller copy anywhere in the app.
class ProcessedImage {
  const ProcessedImage({required this.full});
  final Uint8List full;
  Uint8List get thumb => full;
}

/// What kind of picture a file is, read from its first bytes, so it is stored with the right type and
/// file extension (a PNG stays a PNG, a WebP stays a WebP).
class ImageKind {
  const ImageKind(this.mime, this.ext);
  final String mime;
  final String ext;

  static const jpeg = ImageKind('image/jpeg', 'jpg');
  static const png = ImageKind('image/png', 'png');
  static const webp = ImageKind('image/webp', 'webp');
  static const gif = ImageKind('image/gif', 'gif');
  static const heic = ImageKind('image/heic', 'heic');

  static ImageKind sniff(Uint8List b) {
    if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return jpeg;
    if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return png;
    if (b.length >= 12 && b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) return webp;
    if (b.length >= 6 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return gif;
    if (b.length >= 12 && b[4] == 0x66 && b[5] == 0x74 && b[6] == 0x79 && b[7] == 0x70) return heic;
    return jpeg;
  }
}

/// Picks pictures and hands back the original bytes, untouched: no resizing, no compression, no
/// re-encoding and no changes to the file.
abstract final class ImagePipeline {
  static final ImagePicker _picker = ImagePicker();

  /// Largest picture accepted (the storage buckets allow up to 50 MB).
  static const int maxBytes = 40 * 1024 * 1024;

  static Uint8List _check(Uint8List bytes) {
    if (bytes.isEmpty) throw const AppException('That image could not be read. Try a different one.');
    if (bytes.length > maxBytes) throw const AppException('That image is too large (over 40 MB). Choose a smaller one.');
    return bytes;
  }

  static Future<Uint8List?> pick(
    ImageSource source, {
    CameraDevice camera = CameraDevice.rear,
    // Kept so existing callers still compile. They no longer have any effect.
    int? maxEdge,
    int? targetBytes,
  }) async {
    final XFile? file;
    try {
      file = await _picker.pickImage(source: source, preferredCameraDevice: camera);
    } catch (_) {
      throw const AppException('We could not open the camera or gallery. Check app permissions in Settings.');
    }
    if (file == null) return null;
    return _check(await file.readAsBytes());
  }

  /// Several photos at once from the gallery, exactly as they are.
  static Future<List<ProcessedImage>> pickMany({int limit = 4}) async {
    final List<XFile> files;
    try {
      files = await _picker.pickMultiImage(limit: limit < 2 ? 2 : limit);
    } catch (_) {
      throw const AppException('We could not open your gallery. Check app permissions in Settings.');
    }
    final out = <ProcessedImage>[];
    for (final f in files.take(limit)) {
      out.add(ProcessedImage(full: _check(await f.readAsBytes())));
    }
    return out;
  }

  /// Several photos for a chat, exactly as they are.
  static Future<List<Uint8List>> pickChatImages({int limit = 5}) async {
    final List<XFile> files;
    try {
      files = await _picker.pickMultiImage(limit: limit < 2 ? 2 : limit);
    } catch (_) {
      throw const AppException('We could not open your gallery. Check app permissions in Settings.');
    }
    final out = <Uint8List>[];
    for (final f in files.take(limit)) {
      out.add(_check(await f.readAsBytes()));
    }
    return out;
  }

  /// One gallery photo for a listing (used when only one slot is left, because the multi picker needs room for two).
  static Future<ProcessedImage?> pickGalleryOne() async {
    final XFile? file;
    try {
      file = await _picker.pickImage(source: ImageSource.gallery);
    } catch (_) {
      throw const AppException('We could not open your gallery. Check app permissions in Settings.');
    }
    if (file == null) return null;
    return ProcessedImage(full: _check(await file.readAsBytes()));
  }

  static Future<ProcessedImage?> pickCamera() async {
    final XFile? file;
    try {
      file = await _picker.pickImage(source: ImageSource.camera);
    } catch (_) {
      throw const AppException('We could not open the camera. Check app permissions in Settings.');
    }
    if (file == null) return null;
    return ProcessedImage(full: _check(await file.readAsBytes()));
  }

  /// Used for a picture that was downloaded (the Google profile photo): returned as it is.
  static Future<Uint8List> process(Uint8List source, {int? maxEdge, int? targetBytes}) async => _check(source);
}
