import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/services/upload_service.dart';
import 'package:uni_shop/features/auth/data/models.dart';
import 'package:uni_shop/features/home/data/listings_repository.dart';
import 'package:uni_shop/features/posting/post_controller.dart';

import 'helpers.dart';

void main() {
  ListingDetail detail() => ListingDetail({
        'id': '3f2b6f0e-6a1c-4d5e-9b7a-1c2d3e4f5a6b',
        'type': 'service',
        'title': 'Maths tutoring',
        'description': 'Calculus and statistics for first years.',
        'price': 5000,
        'negotiable': false,
        'pricing_model': 'hourly',
        'availability': 'Weekdays after 4pm',
        'status': 'active',
        'created_at': '2026-11-20T10:00:00+00:00',
        'latitude': -15.38,
        'longitude': 35.33,
        'location_label': 'Library entrance',
        'image_paths': ['u/l/img1.jpg', 'u/l/img2.jpg'],
        'thumb_paths': ['u/l/t1.jpg', 'u/l/t2.jpg'],
        'category_id': 'cat1',
        'category': 'Services',
        'subcategory_id': 'sub1',
        'subcategory': 'Tutoring',
        'is_owner': true,
        'seller': {'id': 'seller1', 'name': 'Test Shop', 'verified': false},
      });

  test('edit mode loads the published listing, photos included', () async {
    final client = await setUpTestLocator();
    final c = PostController.edit(client, const Profile(id: 'seller1'), UploadService(client), detail());
    expect(c.editing, isTrue);
    expect(c.draft.listingId, '3f2b6f0e-6a1c-4d5e-9b7a-1c2d3e4f5a6b');
    expect(c.draft.type, 'service');
    expect(c.draft.title, 'Maths tutoring');
    expect(c.draft.price, '5000');
    expect(c.draft.pricingModel, 'hourly');
    expect(c.draft.categoryId, 'cat1');
    expect(c.draft.subcategoryName, 'Tutoring');
    expect(c.draft.customPin, isTrue);
    expect(c.draft.locationLabel, 'Library entrance');
    expect(c.photos.length, 2);
    expect(c.doneCount, 2);
    expect(c.uploadProgress, 1.0);
  });

  test('removing an original photo in edit mode only changes the list until save', () async {
    final client = await setUpTestLocator();
    final c = PostController.edit(client, const Profile(id: 'seller1'), UploadService(client), detail());
    c.remove(c.photos.first);
    expect(c.photos.length, 1);
    expect(c.photos.single.path, 'u/l/img2.jpg');
  });

  test('cover and reorder keep photos in the order the owner chose', () async {
    final client = await setUpTestLocator();
    final c = PostController.edit(client, const Profile(id: 'seller1'), UploadService(client), detail());
    final second = c.photos[1];
    c.makeCover(second);
    expect(c.photos.first.path, 'u/l/img2.jpg');
    c.reorder(0, 2);
    expect(c.photos.last.path, 'u/l/img2.jpg');
  });

  test('switching type clears fields that belong to the other type', () async {
    final client = await setUpTestLocator();
    final c = PostController(client, const Profile(id: 'seller1'), UploadService(client));
    c.draft.condition = 'used';
    c.draft.quantity = '4';
    c.setType('service');
    expect(c.draft.condition, isNull);
    expect(c.draft.quantity, '1');
    expect(c.isService, isTrue);
    c.dispose();
  });

  test('moderation flags block the wizard until text is fixed', () async {
    final client = await setUpTestLocator();
    final c = PostController(client, const Profile(id: 'seller1'), UploadService(client));
    expect(c.hasFlags, isFalse);
    c.setFlag('title', true);
    expect(c.hasFlags, isTrue);
    c.setFlag('title', false);
    expect(c.hasFlags, isFalse);
    c.dispose();
  });

  test('free plan allows 2 photos, a subscription lifts the limit', () async {
    final client = await setUpTestLocator();
    final c = PostController(client, const Profile(id: 'seller1'), UploadService(client));
    expect(c.maxPhotos, 2);
    expect(c.unlimitedPhotos, isFalse);
    c.setPhotoLimit(30);
    expect(c.maxPhotos, 30);
    expect(c.unlimitedPhotos, isTrue);
  });

  test('a free listing that already has more photos keeps them and cannot add more', () async {
    final client = await setUpTestLocator();
    final c = PostController.edit(client, const Profile(id: 'seller1'), UploadService(client), detail());
    c.setPhotoLimit(1); // 2 photos already on a plan that allows 1
    expect(c.photos.length, 2);
    await c.addImages(const []);
    expect(c.photos.length, 2);
  });
}
