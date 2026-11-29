import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/realtime/topic_bus.dart';
import 'package:uni_shop/features/home/data/listings_repository.dart';

Listing item(String id, {String title = 'Item'}) => Listing(
      id: id,
      title: title,
      price: 1000,
      currency: 'MWK',
      negotiable: false,
      type: 'product',
      imagePaths: const [],
      thumbPaths: const [],
      createdAt: DateTime(2026, 11, 20),
      sellerVerified: false,
      isFavorite: false,
    );

void main() {
  group('TopicBus', () {
    testWidgets('a burst of changes causes one reload', (tester) async {
      final bus = TopicBus();
      var calls = 0;
      final sub = bus.listen({Topic.listings}, () => calls++, every: const Duration(seconds: 3));
      for (var i = 0; i < 20; i++) {
        bus.emit(Topic.listings);
      }
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, 1);
      await tester.pump(const Duration(seconds: 5));
      expect(calls, 1);
      sub.cancel();
    });

    testWidgets('a change during the cool-down runs one more reload when it ends', (tester) async {
      final bus = TopicBus();
      var calls = 0;
      final sub = bus.listen({Topic.listings}, () => calls++, every: const Duration(seconds: 3));
      bus.emit(Topic.listings);
      await tester.pump(const Duration(milliseconds: 400));
      expect(calls, 1);
      bus.emit(Topic.listings); // inside the cool-down
      await tester.pump(const Duration(seconds: 1));
      expect(calls, 1);
      await tester.pump(const Duration(seconds: 3));
      expect(calls, 2);
      sub.cancel();
    });

    testWidgets('other topics are ignored and emitAll reaches everyone', (tester) async {
      final bus = TopicBus();
      var listings = 0;
      var billing = 0;
      final a = bus.listen({Topic.listings}, () => listings++);
      final b = bus.listen({Topic.billing}, () => billing++);
      bus.emit(Topic.billing);
      await tester.pump(const Duration(seconds: 4));
      expect((listings, billing), (0, 1));
      bus.emitAll();
      await tester.pump(const Duration(seconds: 4));
      expect((listings, billing), (1, 2));
      a.cancel();
      b.cancel();
      expect(bus.subscriberCount, 0);
    });

    testWidgets('a cancelled subscription never fires', (tester) async {
      final bus = TopicBus();
      var calls = 0;
      final sub = bus.listen({Topic.deals}, () => calls++);
      bus.emit(Topic.deals);
      sub.cancel();
      await tester.pump(const Duration(seconds: 5));
      expect(calls, 0);
    });

    testWidgets('an error in a reload does not stop later ones', (tester) async {
      final bus = TopicBus();
      var calls = 0;
      final sub = bus.listen({Topic.reviews}, () {
        calls++;
        if (calls == 1) throw StateError('boom');
      }, every: const Duration(seconds: 1));
      bus.emit(Topic.reviews);
      await tester.pump(const Duration(seconds: 2));
      bus.emit(Topic.reviews);
      await tester.pump(const Duration(seconds: 2));
      expect(calls, 2);
      sub.cancel();
    });
  });

  group('ListingFeedController quiet refresh', () {
    test('updates in place without showing a loading state', () async {
      var data = [item('a'), item('b')];
      final feed = ListingFeedController((_) async => data);
      await feed.refresh();
      expect(feed.items.map((e) => e.id), ['a', 'b']);

      final states = <FeedStatus>[];
      feed.addListener(() => states.add(feed.status));
      data = [item('c'), item('a'), item('b', title: 'Renamed')];
      await feed.refreshSilently();

      expect(feed.items.map((e) => e.id), ['c', 'a', 'b']);
      expect(feed.items.last.title, 'Renamed');
      expect(states, isNot(contains(FeedStatus.loading)));
      feed.dispose();
    });

    test('does not notify when nothing changed', () async {
      final feed = ListingFeedController((_) async => [item('a')]);
      await feed.refresh();
      var notified = 0;
      feed.addListener(() => notified++);
      await feed.refreshSilently();
      expect(notified, 0);
      feed.dispose();
    });

    test('while the person reads further down, new results wait until applied', () async {
      var data = [item('a'), item('b')];
      final feed = ListingFeedController((_) async => data);
      await feed.refresh();
      feed.holdUpdates = true;
      data = [item('new'), item('a'), item('b')];
      await feed.refreshSilently();

      expect(feed.items.map((e) => e.id), ['a', 'b']);
      expect(feed.hasStaged, isTrue);

      feed.applyStaged();
      expect(feed.items.map((e) => e.id), ['new', 'a', 'b']);
      expect(feed.hasStaged, isFalse);
      feed.dispose();
    });

    test('a failed quiet refresh keeps the list on screen', () async {
      var fail = false;
      final feed = ListingFeedController((_) async {
        if (fail) throw Exception('offline');
        return [item('a')];
      });
      await feed.refresh();
      fail = true;
      await feed.refreshSilently();
      expect(feed.items.map((e) => e.id), ['a']);
      expect(feed.status, FeedStatus.ready);
      feed.dispose();
    });
  });
}
