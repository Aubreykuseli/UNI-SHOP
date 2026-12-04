import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/features/chat/payment_warning.dart';
import 'package:uni_shop/features/deals/deals_repository.dart';

void main() {
  test('advance payment wording is detected', () {
    expect(mentionsAdvancePayment('Please send me the money first'), isTrue);
    expect(mentionsAdvancePayment('I need a deposit'), isTrue);
    expect(mentionsAdvancePayment('Send via Airtel Money before you see it'), isTrue);
    expect(mentionsAdvancePayment('Is it still available?'), isFalse);
    expect(mentionsAdvancePayment(null), isFalse);
  });

  test('deal rows parse', () {
    final d = DealInfo.fromMap({'id': 'd1', 'status': 'pending', 'seller_id': 's', 'buyer_id': 'b', 'listing_title': 'Laptop'});
    expect(d.status, 'pending');
    expect(d.listingTitle, 'Laptop');
    final c = ChatPartner.fromMap({'buyer_id': 'b', 'name': null, 'verified': null, 'replied': true});
    expect(c.name, 'Student');
    expect(c.verified, isFalse);
    expect(c.replied, isTrue);
  });
}
