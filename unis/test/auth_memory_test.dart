import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uni_shop/core/services/auth_memory.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('remembers the last sign in and forgets it on request', () async {
    expect(await LastSignIn.read(), isNull);
    await LastSignIn.save(method: 'google', name: 'Amina Banda', email: 'a@x.mw');
    final saved = await LastSignIn.read();
    expect(saved?.firstName, 'Amina');
    expect(saved?.methodLabel, 'Google');
    expect(saved?.email, isNull); // the address is only kept for email sign in
    await LastSignIn.save(method: 'email', name: 'Amina Banda', email: 'a@x.mw');
    expect((await LastSignIn.read())?.email, 'a@x.mw');
    await LastSignIn.clear();
    expect(await LastSignIn.read(), isNull);
  });

  test('the intro is shown once', () async {
    expect(await IntroSeen.read(), isFalse);
    await IntroSeen.mark();
    expect(await IntroSeen.read(), isTrue);
  });
}
