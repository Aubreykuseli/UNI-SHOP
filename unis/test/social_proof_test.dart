import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/features/home/data/social_proof.dart';

Map<String, dynamic> review(String id, {String? college = 'MUST'}) => {
      'id': id,
      'rating': 5,
      'comment': 'Quick reply, the item was exactly as described.',
      'created_at': '2026-11-20T10:00:00+00:00',
      'reviewer_name': 'Grace M.',
      'college': college,
      'verified_purchase': true,
    };

void main() {
  group('stats', () {
    test('small numbers are hidden', () {
      final s = SocialProofStats.fromMap({'listings': 12, 'verified_sellers': 3, 'universities': 1, 'deals': 4, 'reviews': 2});
      expect(s.visible, isEmpty);
    });

    test('only figures that are big enough show, in order', () {
      final s = SocialProofStats.fromMap({'listings': 340, 'verified_sellers': 4, 'universities': 6, 'deals': 120});
      expect(s.visible.map((e) => e.$2), ['Live listings', 'Universities', 'Completed deals']);
    });

    test('the strip needs at least two figures', () {
      final one = SocialProof.fromMap({'stats': {'listings': 500}, 'reviews': []});
      expect(one.showStats, isFalse);
      final two = SocialProof.fromMap({'stats': {'listings': 500, 'universities': 4}, 'reviews': []});
      expect(two.showStats, isTrue);
    });

    test('missing data does not crash', () {
      final p = SocialProof.fromMap({});
      expect(p.showStats, isFalse);
      expect(p.showReviews, isFalse);
    });
  });

  group('reviews', () {
    test('need three to show', () {
      expect(SocialProof.fromMap({'stats': {}, 'reviews': [review('a'), review('b')]}).showReviews, isFalse);
      expect(SocialProof.fromMap({'stats': {}, 'reviews': [review('a'), review('b'), review('c')]}).showReviews, isTrue);
    });

    test('a blank college is dropped', () {
      expect(ProofReview.fromMap(review('a', college: '  ')).college, isNull);
      expect(ProofReview.fromMap(review('a')).college, 'MUST');
      expect(ProofReview.fromMap(review('a')).verifiedPurchase, isTrue);
    });
  });

  group('community proof', () {
    Map<String, dynamic> member(String name, {String? path}) => {'name': name, 'avatar_path': path};

    test('hidden until there are enough students', () {
      final few = CommunityProof.fromMap({'total': 6, 'members': [member('Grace M.')]});
      expect(few.show, isFalse);
      final enough = CommunityProof.fromMap({'total': 62, 'members': [member('Grace M.', path: 'a/b.jpg')]});
      expect(enough.show, isTrue);
    });

    test('hidden with no faces to show', () {
      expect(CommunityProof.fromMap({'total': 200, 'members': []}).show, isFalse);
    });

    test('empty photo path means initials', () {
      final p = CommunityProof.fromMap({'total': 40, 'members': [member('Lisa S.', path: ''), member('Tom K.', path: 'x.jpg')]});
      expect(p.members[0].avatarPath, isNull);
      expect(p.members[1].avatarPath, 'x.jpg');
    });

    test('others are the people beyond the faces shown', () {
      final p = CommunityProof.fromMap({'total': 62, 'members': [for (var i = 0; i < 6; i++) member('A B')]});
      expect(p.others, 56);
    });

    test('figures are rounded down, never up', () {
      expect(CommunityProof.roundDown(62), 60);
      expect(CommunityProof.roundDown(56), 50);
      expect(CommunityProof.roundDown(240), 200);
      expect(CommunityProof.roundDown(1280), 1200);
    });
  });
}
