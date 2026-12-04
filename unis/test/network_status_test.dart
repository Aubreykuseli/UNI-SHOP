import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/services/network_status.dart';
import 'package:uni_shop/core/utils/errors.dart';

class FakeConnectivity extends Fake implements Connectivity {
  final _c = StreamController<List<ConnectivityResult>>.broadcast();
  List<ConnectivityResult> current = [ConnectivityResult.wifi];

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => current;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => _c.stream;

  void emit(List<ConnectivityResult> r) {
    current = r;
    _c.add(r);
  }
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('goes offline when the connection drops and announces the return once', () async {
    final conn = FakeConnectivity();
    final net = NetworkStatus(connectivity: conn, probe: () async => true);
    await settle();
    expect(net.online, isTrue);

    var reconnects = 0;
    net.onReconnect.listen((_) => reconnects++);
    conn.emit([ConnectivityResult.none]);
    await settle();
    expect(net.online, isFalse);
    expect(net.showBackOnline, isFalse);

    conn.emit([ConnectivityResult.mobile]);
    await settle();
    expect(net.online, isTrue);
    expect(net.showBackOnline, isTrue);
    expect(reconnects, 1);
    net.dispose();
  });

  test('a network with no data counts as offline until the server answers', () async {
    final conn = FakeConnectivity();
    var reachable = false;
    final net = NetworkStatus(connectivity: conn, probe: () async => reachable);
    await settle();
    net.reportFailure();
    await settle();
    expect(net.online, isFalse);

    reachable = true;
    await net.check();
    expect(net.online, isTrue);
    net.dispose();
  });

  test('a failed request asks for a re-check through isNetworkError', () async {
    final conn = FakeConnectivity();
    var probes = 0;
    final net = NetworkStatus(connectivity: conn, probe: () async {
      probes++;
      return false;
    });
    await settle();
    expect(isNetworkError(TimeoutException('slow')), isTrue);
    await settle();
    expect(probes, greaterThan(0));
    expect(net.online, isFalse);
    net.dispose();
  });
}
