import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/ui/buttons.dart';
import 'package:uni_shop/core/ui/icons.dart';
import 'package:uni_shop/core/ui/listing_placeholder.dart';
import 'package:uni_shop/features/home/data/top_seller.dart';
import 'package:uni_shop/features/home/presentation/home_sections.dart';
import 'package:uni_shop/features/home/presentation/listing_card.dart';
import 'package:uni_shop/features/home/presentation/listing_grid.dart';

import '../helpers.dart';
import 'listing_and_state_test.dart' show sample;

TopSeller seller({String name = 'Chikondi Banda', bool verified = true, double avg = 4.6, int reviews = 12, int listings = 5}) =>
    TopSeller(id: 'u1', name: name, verified: verified, ratingAvg: avg, ratingCount: reviews, listingCount: listings);

void main() {
  setUp(() async {
    await setUpTestLocator();
  });

  testWidgets('welcome strip lists the three points and both buttons', (tester) async {
    await tester.pumpWidget(testApp(const Scaffold(body: SingleChildScrollView(child: WelcomeStrip()))));
    expect(find.textContaining('Post free'), findsOneWidget);
    expect(find.textContaining('Chat'), findsOneWidget);
    expect(find.textContaining('Meet on campus'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('start selling card says the first 4 listings are free', (tester) async {
    await tester.pumpWidget(testApp(const Scaffold(body: SingleChildScrollView(child: StartSellingCard()))));
    expect(find.text('Start selling'), findsNWidgets(2)); // title and button
    expect(find.textContaining('first 4 listings are free'), findsOneWidget);
  });

  testWidgets('top sellers show name, rating, review count and listing count', (tester) async {
    await tester.pumpWidget(testApp(Scaffold(body: CustomScrollView(slivers: [TopSellersSection(future: Future.value([seller()]))]))));
    await tester.pump();
    expect(find.text('Top sellers'), findsOneWidget);
    expect(find.text('Chikondi Banda'), findsOneWidget);
    expect(find.text('4.6 (12)'), findsOneWidget);
    expect(find.text('5 listings'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);
  });

  testWidgets('seller without reviews is a new seller, one listing is singular', (tester) async {
    await tester.pumpWidget(testApp(Scaffold(body: CustomScrollView(slivers: [TopSellersSection(future: Future.value([seller(avg: 0, reviews: 0, listings: 1, verified: false)]))]))));
    await tester.pump();
    expect(find.text('New seller'), findsOneWidget);
    expect(find.text('1 listing'), findsOneWidget);
    expect(find.text('Not verified'), findsOneWidget);
  });

  testWidgets('top sellers row is hidden when there are none', (tester) async {
    await tester.pumpWidget(testApp(Scaffold(body: CustomScrollView(slivers: [TopSellersSection(future: Future.value(<TopSeller>[]))]))));
    await tester.pump();
    expect(find.text('Top sellers'), findsNothing);
  });

  testWidgets('listing without photos shows the logo placeholder', (tester) async {
    await tester.pumpWidget(testApp(Scaffold(body: SizedBox(width: 180, child: ListingCard(listing: sample())))));
    expect(find.byType(ListingImagePlaceholder), findsOneWidget);
  });

  testWidgets('placeholder fits tiny and large spaces', (tester) async {
    await tester.pumpWidget(testApp(const Scaffold(
      body: Column(children: [
        SizedBox(width: 52, height: 52, child: ListingImagePlaceholder()),
        SizedBox(width: 360, height: 300, child: ListingImagePlaceholder()),
      ]),
    )));
    expect(find.byType(ListingImagePlaceholder), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('icon button has no visible text, a tooltip and a spoken label, and works', (tester) async {
    var taps = 0;
    await tester.pumpWidget(testApp(Scaffold(body: Center(child: AppIconButton(icon: AppIcons.whatsapp, label: 'Chat on WhatsApp', onPressed: () => taps++)))));
    expect(find.text('WhatsApp'), findsNothing);
    expect(find.byTooltip('Chat on WhatsApp'), findsOneWidget);
    expect(tester.getSize(find.byType(OutlinedButton)), const Size(52, 52));
    await tester.tap(find.byType(OutlinedButton));
    expect(taps, 1);
  });

  group('cards never overflow and always share one height', () {
    const longTitle = 'A very long listing title that keeps going and going so it needs to be trimmed with an ellipsis';
    final long = sample(title: longTitle);
    final short = sample(title: 'Chair');

    for (final scale in [1.0, 1.3, 2.0]) {
      for (final width in [120.0, 150.0, 160.0, 184.0, 220.0]) {
        testWidgets('width $width at text size $scale', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpWidget(testApp(Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: width, child: ListingCard(listing: long)),
                SizedBox(width: width, child: ListingCard(listing: short)),
              ]),
            ),
          )));
          expect(tester.takeException(), isNull);
          final expected = ListingCard.heightFor(width, ListingCard.clampScaler(TextScaler.linear(scale)));
          final sizes = tester.widgetList<ListingCard>(find.byType(ListingCard)).map((c) => tester.getSize(find.byWidget(c)).height).toList();
          expect(sizes[0], closeTo(expected, 0.6));
          expect(sizes[1], closeTo(expected, 0.6));
        });
      }
    }

    testWidgets('the rail is as tall as its cards', (tester) async {
      await tester.pumpWidget(testApp(Scaffold(body: ListingRail(items: [long, short, long]))));
      expect(tester.takeException(), isNull);
      final h = tester.getSize(find.byType(ListingRail)).height;
      expect(h, closeTo(ListingCard.heightFor(160, TextScaler.noScaling) + 16, 1.5));
    });

    testWidgets('the grid lays out cards of one height', (tester) async {
      final delegate = ListingGridDelegate(scaler: TextScaler.noScaling);
      final layout = delegate.getLayout(const SliverConstraints(
        axisDirection: AxisDirection.down,
        growthDirection: GrowthDirection.forward,
        userScrollDirection: ScrollDirection.idle,
        scrollOffset: 0,
        precedingScrollExtent: 0,
        overlap: 0,
        remainingPaintExtent: 800,
        crossAxisExtent: 360,
        crossAxisDirection: AxisDirection.right,
        viewportMainAxisExtent: 800,
        remainingCacheExtent: 800,
        cacheOrigin: 0,
      )) as SliverGridRegularTileLayout;
      expect(layout.crossAxisCount, 2);
      expect(layout.childMainAxisExtent, ListingCard.heightFor(layout.childCrossAxisExtent, TextScaler.noScaling));
    });
  });
}
