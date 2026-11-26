import 'package:flutter_test/flutter_test.dart';
import 'package:uni_shop/core/utils/formatters.dart';

void main() {
  test('formatMwk groups thousands', () {
    expect(formatMwk(0), 'MWK 0');
    expect(formatMwk(950), 'MWK 950');
    expect(formatMwk(15000), 'MWK 15,000');
    expect(formatMwk(1250000), 'MWK 1,250,000');
  });

  test('distance and duration are short and readable', () {
    expect(formatDistance(450), '450 m');
    expect(formatDistance(1500), '1.5 km');
    expect(formatDistance(25000), '25 km');
    expect(formatDuration(30), '1 min');
    expect(formatDuration(600), '10 min');
    expect(formatDuration(5400), '1 h 30 min');
    expect(formatDuration(7200), '2 h');
  });

  test('timeAgo buckets', () {
    expect(timeAgo(DateTime.now()), 'Just now');
    expect(timeAgo(DateTime.now().subtract(const Duration(minutes: 5))), '5 min ago');
    expect(timeAgo(DateTime.now().subtract(const Duration(hours: 3))), '3 h ago');
    expect(timeAgo(DateTime.now().subtract(const Duration(days: 2))), '2 d ago');
  });
}
