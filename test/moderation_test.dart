import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/utils/moderation.dart';

void main() {
  test('flags plain terms', () {
    expect(Moderation.isFlagged('what the fuck'), isTrue);
    expect(Moderation.isFlagged('you are a bitch'), isTrue);
  });

  test('flags leetspeak, stretching, spacing and symbols', () {
    expect(Moderation.isFlagged('sh1t'), isTrue);
    expect(Moderation.isFlagged('fuuuuck'), isTrue);
    expect(Moderation.isFlagged('f u c k'), isTrue);
    expect(Moderation.isFlagged('f.u.c.k'), isTrue);
    expect(Moderation.isFlagged('fuckyou'), isTrue);
    expect(Moderation.isFlagged('b!tch'), isTrue);
  });

  test('flags local and illegal terms', () {
    expect(Moderation.isFlagged('hule'), isTrue);
    expect(Moderation.isFlagged('selling chamba'), isTrue);
  });

  test('does not flag ordinary listings', () {
    expect(Moderation.isFlagged('Used Casio calculator, as good as new'), isFalse);
    expect(Moderation.isFlagged('Classic assorted textbooks'), isFalse);
    expect(Moderation.isFlagged('iPhone 8 64GB'), isFalse);
    expect(Moderation.isFlagged('Prices: 455 and 4550'), isFalse);
    expect(Moderation.isFlagged('Scunthorpe hostel room'), isFalse);
    expect(Moderation.isFlagged(''), isFalse);
    expect(Moderation.isFlagged(null), isFalse);
  });
}
