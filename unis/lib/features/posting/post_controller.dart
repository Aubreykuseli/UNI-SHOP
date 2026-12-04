import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/services/storage_check.dart';
import '../../core/services/upload_service.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/image_pipeline.dart';
import '../auth/data/models.dart';
import '../home/data/listings_repository.dart';
import '../../core/utils/text_case.dart';

enum PhotoState { uploading, done, failed }

class PhotoSlot {
  PhotoSlot({required this.id, required this.preview, required this.data, this.state = PhotoState.uploading, this.path, this.thumb});

  final String id;
  final Uint8List preview;
  final ProcessedImage? data;
  PhotoState state;
  String? path;
  String? thumb;
  bool cancelled = false;

  /// Bytes sent so far for this photo (full size plus thumbnail) and the total.
  int sentBytes = 0;
  late final int totalBytes = data == null ? 0 : data!.full.length + data!.thumb.length;
  final UploadToken token = UploadToken();

  double get progress => state == PhotoState.done ? 1 : (totalBytes == 0 ? 0 : (sentBytes / totalBytes).clamp(0, 1).toDouble());
}

class ListingDraft {
  ListingDraft({required this.listingId});

  final String listingId;
  String type = 'product';
  String title = '';
  String? categoryId;
  String? categoryName;
  String? subcategoryId;
  String? subcategoryName;
  String? condition;
  String? pricingModel;
  String description = '';
  String price = '';
  bool negotiable = false;
  String quantity = '1';
  String availability = '';
  bool customPin = false;
  double? lat;
  double? lng;
  String? locationLabel;

  bool get isBlank => title.trim().isEmpty && description.trim().isEmpty && categoryId == null;

  Map<String, dynamic> toJson(List<PhotoSlot> photos) => {
        'listingId': listingId,
        'type': type,
        'title': title,
        'categoryId': categoryId,
        'categoryName': categoryName,
        'subcategoryId': subcategoryId,
        'subcategoryName': subcategoryName,
        'condition': condition,
        'pricingModel': pricingModel,
        'description': description,
        'price': price,
        'negotiable': negotiable,
        'quantity': quantity,
        'availability': availability,
        'customPin': customPin,
        'lat': lat,
        'lng': lng,
        'locationLabel': locationLabel,
        'images': [
          for (final p in photos.where((p) => p.state == PhotoState.done)) {'path': p.path, 'thumb': p.thumb}
        ],
      };

  factory ListingDraft.fromJson(Map<String, dynamic> j) {
    final d = ListingDraft(listingId: j['listingId'] as String)
      ..type = (j['type'] as String?) ?? 'product'
      ..title = (j['title'] as String?) ?? ''
      ..categoryId = j['categoryId'] as String?
      ..categoryName = j['categoryName'] as String?
      ..subcategoryId = j['subcategoryId'] as String?
      ..subcategoryName = j['subcategoryName'] as String?
      ..condition = j['condition'] as String?
      ..pricingModel = j['pricingModel'] as String?
      ..description = (j['description'] as String?) ?? ''
      ..price = (j['price'] as String?) ?? ''
      ..negotiable = (j['negotiable'] as bool?) ?? false
      ..quantity = (j['quantity'] as String?) ?? '1'
      ..availability = (j['availability'] as String?) ?? ''
      ..customPin = (j['customPin'] as bool?) ?? false
      ..lat = (j['lat'] as num?)?.toDouble()
      ..lng = (j['lng'] as num?)?.toDouble()
      ..locationLabel = j['locationLabel'] as String?;
    return d;
  }
}

/// Holds the whole posting flow: answers, photo uploads, autosaved draft and publishing.
class PostController extends ChangeNotifier {
  PostController(this._client, this.profile, this._uploads) : draft = ListingDraft(listingId: _uuid()), editing = false;

  /// Edit mode: loads a published listing. Nothing is deleted until the save succeeds.
  PostController.edit(this._client, this.profile, this._uploads, ListingDetail d)
      : draft = ListingDraft(listingId: d.id),
        editing = true {
    draft
      ..type = d.type
      ..title = d.title
      ..categoryId = d.categoryId
      ..categoryName = d.category
      ..subcategoryId = d.subcategoryId
      ..subcategoryName = d.subcategory
      ..condition = d.condition
      ..pricingModel = d.pricingModel
      ..description = d.description ?? ''
      ..price = d.price == null ? '' : d.price!.round().toString()
      ..negotiable = d.negotiable
      ..quantity = '${d.quantity ?? 1}'
      ..availability = d.availability ?? ''
      ..customPin = d.latitude != null
      ..lat = d.latitude
      ..lng = d.longitude
      ..locationLabel = d.locationLabel;
    final paths = d.imagePaths;
    final thumbs = d.thumbPaths;
    for (var i = 0; i < paths.length && i < thumbs.length; i++) {
      photos.add(PhotoSlot(id: 'p${_seq++}', preview: Uint8List(0), data: null, state: PhotoState.done, path: paths[i], thumb: thumbs[i]));
      _original.addAll([paths[i], thumbs[i]]);
    }
  }

  final UploadService _uploads;
  final bool editing;
  final Set<String> _original = {};
  final List<String> _toDelete = [];

  final SupabaseClient _client;
  final Profile profile;
  ListingDraft draft;
  final List<PhotoSlot> photos = [];
  final Set<String> _flags = {};
  Timer? _saveTimer;
  bool _disposed = false;
  int _seq = 0;

  int index = 0;
  bool forward = true;
  bool busy = false;

  static const freePhotoLimit = 2;
  static const paidPhotoLimit = 30;

  /// Photos allowed on this listing: 2 on the free plan, as many as needed when subscribed.
  int maxPhotos = freePhotoLimit;
  bool get unlimitedPhotos => maxPhotos > freePhotoLimit;

  void setPhotoLimit(int limit) {
    maxPhotos = limit;
    notifyListeners();
  }
  static const stepCount = 6;

  static String _uuid() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final s = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
  }

  String get _uid => _client.auth.currentUser!.id;

  bool get hasFlags => _flags.isNotEmpty;
  bool get uploading => photos.any((p) => p.state == PhotoState.uploading);
  bool get hasFailed => photos.any((p) => p.state == PhotoState.failed);
  int get doneCount => photos.where((p) => p.state == PhotoState.done).length;
  /// Overall byte progress across all photos (finished photos count as complete).
  double get uploadProgress {
    if (photos.isEmpty) return 1;
    var total = 0.0, sent = 0.0;
    for (final p in photos) {
      final t = p.totalBytes == 0 ? 1.0 : p.totalBytes.toDouble();
      total += t;
      sent += p.progress * t;
    }
    return total == 0 ? 1 : sent / total;
  }
  bool get isService => draft.type == 'service';

  void setFlag(String key, bool flagged) {
    final changed = flagged ? _flags.add(key) : _flags.remove(key);
    if (changed) notifyListeners();
  }

  void touch() {
    if (_disposed) return;
    notifyListeners();
    if (editing) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 1500), saveDraft);
  }

  void setType(String type) {
    if (draft.type == type) return;
    draft.type = type;
    // Fields that only make sense for one type are cleared so nothing stale is published.
    draft.condition = null;
    draft.pricingModel = null;
    draft.quantity = '1';
    draft.availability = '';
    touch();
  }

  void goNext() {
    if (index >= stepCount - 1) return;
    forward = true;
    index++;
    notifyListeners();
  }

  void goBack() {
    if (index == 0) return;
    forward = false;
    index--;
    notifyListeners();
  }

  void setBusy(bool v) {
    busy = v;
    notifyListeners();
  }

  // Draft ---------------------------------------------------------------------------

  Future<ListingDraft?> findSavedDraft() async {
    final row = await _client.from('listing_drafts').select('data').eq('user_id', _uid).maybeSingle();
    if (row == null) return null;
    final d = ListingDraft.fromJson(Map<String, dynamic>.from(row['data'] as Map));
    return d;
  }

  /// Restores a saved draft, including its already-uploaded photos.
  Future<void> resume() async {
    final row = await _client.from('listing_drafts').select('data').eq('user_id', _uid).maybeSingle();
    if (row == null) return;
    final data = Map<String, dynamic>.from(row['data'] as Map);
    draft = ListingDraft.fromJson(data);
    photos.clear();
    for (final img in (data['images'] as List?) ?? const []) {
      final path = img['path'] as String;
      final thumb = img['thumb'] as String;
      photos.add(PhotoSlot(
        id: 'p${_seq++}',
        preview: Uint8List(0),
        data: null,
        state: PhotoState.done,
        path: path,
        thumb: thumb,
      ));
    }
    notifyListeners();
  }

  Future<void> discardSavedDraft() async {
    try {
      final row = await _client.from('listing_drafts').select('data').eq('user_id', _uid).maybeSingle();
      final images = ((row?['data'] as Map?)?['images'] as List?) ?? const [];
      final paths = [for (final i in images) ...[i['path'] as String, i['thumb'] as String]];
      await _client.from('listing_drafts').delete().eq('user_id', _uid);
      if (paths.isEmpty) return;
      // A draft can still list photos that were already published (if clearing it after publishing
      // failed once). Deleting those files would blank a live listing, so keep anything a listing uses.
      final live = await _client.from('listings').select('image_paths, thumb_paths').eq('owner_id', _uid);
      final inUse = <String>{
        for (final l in live as List) ...[...((l['image_paths'] as List?) ?? const []).cast<String>(), ...((l['thumb_paths'] as List?) ?? const []).cast<String>()],
      };
      final removable = paths.where((p) => !inUse.contains(p)).toList();
      if (removable.isNotEmpty) await _client.storage.from('listings').remove(removable);
    } catch (_) {/* the cleanup job removes leftovers */}
  }

  Future<void> saveDraft() async {
    if (_disposed || editing || draft.isBlank && photos.isEmpty) return;
    try {
      await _client.from('listing_drafts').upsert({'user_id': _uid, 'data': draft.toJson(photos)});
    } catch (_) {/* autosave is best effort */}
  }

  // Photos ----------------------------------------------------------------------------

  Future<void> addImages(List<ProcessedImage> images) async {
    final room = (maxPhotos - photos.length).clamp(0, maxPhotos);
    for (final img in images.take(room)) {
      final slot = PhotoSlot(id: 'p${_seq++}', preview: img.thumb, data: img);
      photos.add(slot);
      unawaited(_upload(slot));
    }
    notifyListeners();
  }

  Future<void> _upload(PhotoSlot slot) async {
    slot.state = PhotoState.uploading;
    slot.sentBytes = 0;
    notifyListeners();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final base = '$_uid/${draft.listingId}';
    final path = '$base/img_${stamp}_${slot.id}.jpg';
    final thumb = '$base/thumb_${stamp}_${slot.id}.jpg';
    final full = slot.data!.full;
    final small = slot.data!.thumb;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (slot.cancelled) return;
      try {
        await _uploads.upload(
          bucket: 'listings',
          path: path,
          bytes: full,
          token: slot.token,
          onProgress: (sent, _) {
            slot.sentBytes = sent;
            if (!_disposed) notifyListeners();
          },
        );
        await _uploads.upload(
          bucket: 'listings',
          path: thumb,
          bytes: small,
          token: slot.token,
          onProgress: (sent, _) {
            slot.sentBytes = full.length + sent;
            if (!_disposed) notifyListeners();
          },
        );
        await ensureServed(Uri.parse(_client.storage.from('listings').getPublicUrl(path)), expectedBytes: full.length);
        await ensureServed(Uri.parse(_client.storage.from('listings').getPublicUrl(thumb)), expectedBytes: small.length);
        if (slot.cancelled) {
          unawaited(_client.storage.from('listings').remove([path, thumb]).then((_) {}).catchError((_) {}));
          return;
        }
        slot.path = path;
        slot.thumb = thumb;
        slot.state = PhotoState.done;
        if (!_disposed) notifyListeners();
        touch();
        return;
      } on UploadCancelled {
        return;
      } catch (e, st) {
        if (attempt == 2) {
          unawaited(reportError(e, st, where: 'photo_upload'));
        } else {
          slot.sentBytes = 0;
          await Future<void>.delayed(Duration(seconds: 1 << attempt));
        }
      }
    }
    if (!slot.cancelled) {
      slot.state = PhotoState.failed;
      if (!_disposed) notifyListeners();
    }
  }

  void retry(PhotoSlot slot) {
    if (slot.data == null) return;
    unawaited(_upload(slot));
  }

  /// Cancels an upload in flight or removes a finished photo. Files are deleted best effort.
  void remove(PhotoSlot slot) {
    slot.cancelled = true;
    slot.token.cancel(); // stops the bytes on the wire
    photos.remove(slot);
    if (slot.path != null) {
      if (editing && _original.contains(slot.path)) {
        _toDelete.addAll([slot.path!, slot.thumb!]); // only deleted once the edit is saved
      } else {
        _client.storage.from('listings').remove([slot.path!, slot.thumb!]).then((_) {}).catchError((_) {});
      }
    }
    touch();
  }

  void makeCover(PhotoSlot slot) {
    photos.remove(slot);
    photos.insert(0, slot);
    touch();
  }

  void reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    final s = photos.removeAt(oldIndex);
    photos.insert(newIndex, s);
    touch();
  }

  // Publish ---------------------------------------------------------------------------

  Future<void> publish() async {
    final done = photos.where((p) => p.state == PhotoState.done).toList();
    final price = num.tryParse(draft.price.trim());
    final values = <String, dynamic>{
      'title': titleCase(draft.title),
      'description': draft.description.trim().isEmpty ? null : draft.description.trim(),
      'price': price,
      'negotiable': draft.negotiable,
      'category_id': draft.categoryId,
      'subcategory_id': draft.subcategoryId,
      'condition': isService ? null : draft.condition,
      'pricing_model': isService ? draft.pricingModel : null,
      'quantity': isService ? null : int.tryParse(draft.quantity.trim()),
      'availability': isService && draft.availability.trim().isNotEmpty ? draft.availability.trim() : null,
      'latitude': draft.customPin ? draft.lat : null,
      'longitude': draft.customPin ? draft.lng : null,
      'location_label': draft.customPin ? draft.locationLabel : null,
      'image_paths': [for (final p in done) p.path],
      'thumb_paths': [for (final p in done) p.thumb],
    };

    if (editing) {
      final rows = await _client.from('listings').update(values).eq('id', draft.listingId).select('id');
      if ((rows as List).isEmpty) {
        // Nothing was saved, so nothing may be deleted: the listing still points at those photos.
        throw const AppException('Your changes were not saved. Sign in again, then try again.');
      }
      // The edit is saved, so photos the owner removed can go now.
      if (_toDelete.isNotEmpty) {
        try {
          await _client.storage.from('listings').remove(_toDelete);
        } catch (_) {/* the cleanup job removes leftovers */}
      }
      return;
    }

    await _client.from('listings').insert({
      ...values,
      'id': draft.listingId,
      'owner_id': _uid,
      'type': draft.type,
      'college_id': profile.collegeId,
      'campus_id': profile.campusId,
      'status': 'active',
    });
    _saveTimer?.cancel();
    _disposed = true; // no autosave may bring the draft back now that the listing exists
    for (var i = 0; i < 3; i++) {
      try {
        await _client.from('listing_drafts').delete().eq('user_id', _uid);
        break;
      } catch (_) {
        await Future<void>.delayed(Duration(milliseconds: 400 * (i + 1)));
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _saveTimer?.cancel();
    super.dispose();
  }
}
