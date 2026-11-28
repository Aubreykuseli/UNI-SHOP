import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/features/home/data/hero_listing.dart';
import 'package:uni_shop/features/home/data/listings_repository.dart';
import 'package:uni_shop/features/home/presentation/hero_carousel.dart';

import '../helpers.dart';

// Listings have no photo path here, so the slides show the placeholder and nothing touches the network.
HeroListing item(String id, String type, {bool verified = false}) => HeroListing(
      listing: Listing(
        id: id,
        title: 'Title $id',
        price: 25000,
        currency: 'MWK',
        negotiable: false,
        type: type,
        imagePaths: const [],
        thumbPaths: const [],
        createdAt: DateTime(2026, 11, 20),
        sellerVerified: verified,
        isFavorite: false,
      ),
      sellerName: 'Seller $id',
      campus: 'Campus $id',
    );

Widget host(List<HeroListing> items, {bool active = true}) =>
    testApp(Scaffold(body: Align(alignment: Alignment.topCenter, child: SizedBox(width: 360, child: HeroCarousel(items: items, active: active)))));

void main() {
  final three = [item('A', 'product', verified: true), item('B', 'service'), item('C', 'product')];

  setUp(() async {
    await setUpTestLocator();
  });

  testWidgets('first slide shows tag, title, price, seller and campus', (tester) async {
    await tester.pumpWidget(host(three, active: false));
    expect(find.text('Product'), findsOneWidget);
    expect(find.text('Title A'), findsOneWidget);
    expect(find.text('MWK 25,000'), findsOneWidget);
    expect(find.text('Seller A'), findsOneWidget);
    expect(find.text('Campus A'), findsOneWidget);
  });

  testWidgets('a service slide is tagged Service', (tester) async {
    await tester.pumpWidget(host([item('B', 'service')]));
    expect(find.text('Service'), findsOneWidget);
  });

  testWidgets('next and previous arrows move between slides and loop', (tester) async {
    await tester.pumpWidget(host(three, active: false));
    await tester.tap(find.byTooltip('Next slide'));
    await tester.pumpAndSettle();
    expect(find.text('Title B'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous slide'));
    await tester.pumpAndSettle();
    expect(find.text('Title A'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous slide'));
    await tester.pumpAndSettle();
    expect(find.text('Title C'), findsOneWidget);
  });

  testWidgets('advances by itself after 5 seconds', (tester) async {
    await tester.pumpWidget(host(three));
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Title A'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1, milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Title B'), findsOneWidget);
  });

  testWidgets('does not advance while Home is not on screen', (tester) async {
    await tester.pumpWidget(host(three, active: false));
    await tester.pump(const Duration(seconds: 12));
    expect(find.text('Title A'), findsOneWidget);
  });

  testWidgets('does not advance while a finger is on it', (tester) async {
    await tester.pumpWidget(host(three));
    final gesture = await tester.startGesture(tester.getCenter(find.byType(HeroCarousel)));
    await tester.pump(const Duration(seconds: 12));
    expect(find.text('Title A'), findsOneWidget);
    await gesture.cancel();
    await tester.pump();
  });

  testWidgets('pause button stops autoplay and offers play', (tester) async {
    await tester.pumpWidget(host(three));
    await tester.tap(find.byTooltip('Pause slideshow'));
    await tester.pump();
    expect(find.byTooltip('Play slideshow'), findsOneWidget);
    await tester.pump(const Duration(seconds: 12));
    expect(find.text('Title A'), findsOneWidget);
  });

  testWidgets('reduced motion starts paused', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(host(three));
    expect(find.byTooltip('Play slideshow'), findsOneWidget);
    await tester.pump(const Duration(seconds: 12));
    expect(find.text('Title A'), findsOneWidget);
  });

  testWidgets('slide is announced with its position', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(three, active: false));
    expect(find.bySemanticsLabel(RegExp('slide 1 of 3')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a single slide has no arrows, pause button or progress', (tester) async {
    await tester.pumpWidget(host([item('A', 'product')]));
    expect(find.byTooltip('Next slide'), findsNothing);
    expect(find.byTooltip('Pause slideshow'), findsNothing);
    expect(find.text('Title A'), findsOneWidget);
  });
}
