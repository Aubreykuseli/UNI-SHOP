import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/ui/listing_placeholder.dart';
import 'package:uni_shop/features/home/data/top_seller.dart';
import 'package:uni_shop/features/home/presentation/home_sections.dart';
import 'package:uni_shop/features/home/presentation/listing_card.dart';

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
    await tester.pumpWidget(testApp(Scaffold(body: SizedBox(width: 180, height: 280, child: ListingCard(listing: sample())))));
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
}
