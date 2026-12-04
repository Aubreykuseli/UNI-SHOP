import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/ui/state_message.dart';
import 'package:uni_shop/features/home/data/listings_repository.dart';
import 'package:uni_shop/features/home/presentation/listing_card.dart';

import '../helpers.dart';

Listing sample({bool verified = false, bool negotiable = true, num? price = 25000, String title = 'Study desk with drawer', String? sellerName}) => Listing(
      id: '11111111-1111-4111-8111-111111111111',
      title: title,
      price: price,
      currency: 'MWK',
      negotiable: negotiable,
      type: 'product',
      imagePaths: const [],
      thumbPaths: const [],
      createdAt: DateTime(2026, 11, 20),
      sellerVerified: verified,
      isFavorite: false,
      sellerName: sellerName,
    );

void main() {
  setUp(() async {
    await setUpTestLocator();
  });

  testWidgets('listing card shows title, price and seller name, and no negotiable tag', (tester) async {
    await tester.pumpWidget(testApp(Scaffold(body: SizedBox(width: 180, child: ListingCard(listing: sample(sellerName: 'Chikondi Banda', verified: true))))));
    expect(find.text('Study desk with drawer'), findsOneWidget);
    expect(find.text('MWK 25,000'), findsOneWidget);
    expect(find.text('Chikondi Banda'), findsOneWidget);
    expect(find.textContaining('Negotiable'), findsNothing);
  });

  testWidgets('listing card without a price says so and exposes an accessible label', (tester) async {
    await tester.pumpWidget(testApp(Scaffold(body: SizedBox(width: 180, height: 280, child: ListingCard(listing: sample(price: null, negotiable: false, verified: true))))));
    expect(find.text('Price on request'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('verified seller')), findsOneWidget);
  });

  testWidgets('state message runs its action', (tester) async {
    var taps = 0;
    await tester.pumpWidget(testApp(Scaffold(body: StateMessage(icon: '<circle cx="12" cy="12" r="10"/>', title: 'Could not load', message: 'Check your connection.', actionLabel: 'Try again', onAction: () => taps++))));
    expect(find.text('Could not load'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    expect(taps, 1);
  });
}
