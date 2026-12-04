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

  group('time and dates', () {
    final now = DateTime(2026, 12, 3, 15, 30);
    String ago(Duration d) => timeAgo(now.subtract(d), now);

    test('timeAgo spells the unit out and uses the right plural', () {
      expect(ago(Duration.zero), 'Just now');
      expect(ago(const Duration(seconds: 59)), 'Just now');
      expect(ago(const Duration(minutes: 1)), '1 minute ago');
      expect(ago(const Duration(minutes: 5)), '5 minutes ago');
      expect(ago(const Duration(hours: 1)), '1 hour ago');
      expect(ago(const Duration(hours: 3)), '3 hours ago');
    });

    test('timeAgo goes yesterday, days, weeks, months, years', () {
      expect(timeAgo(DateTime(2026, 12, 2, 9), now), 'Yesterday');
      expect(timeAgo(DateTime(2026, 11, 30, 9), now), '3 days ago');
      expect(timeAgo(DateTime(2026, 11, 26, 9), now), '1 week ago');
      expect(timeAgo(DateTime(2026, 11, 19, 9), now), '2 weeks ago');
      expect(timeAgo(DateTime(2026, 11, 5, 9), now), '4 weeks ago');
      expect(timeAgo(DateTime(2026, 10, 3, 9), now), '2 months ago');
      expect(timeAgo(DateTime(2025, 12, 3, 9), now), '1 year ago');
      expect(timeAgo(DateTime(2024, 6, 1), now), '2 years ago');
    });

    test('a time slightly in the future reads Just now', () {
      expect(timeAgo(now.add(const Duration(minutes: 2)), now), 'Just now');
    });

    test('dates drop the year only in the current year', () {
      expect(shortDate(DateTime(2026, 12, 3)), '3 Dec 2026');
      expect(dateLabel(DateTime(2026, 3, 9), now), '9 Mar');
      expect(dateLabel(DateTime(2025, 3, 9), now), '9 Mar 2025');
      expect(dateTimeLabel(DateTime(2026, 3, 9, 7, 5), now), '9 Mar, 07:05');
    });

    test('chat list time and day-at-time', () {
      expect(chatListTime(DateTime(2026, 12, 3, 9, 5), now), '09:05');
      expect(chatListTime(DateTime(2026, 12, 2, 23), now), 'Yesterday');
      expect(chatListTime(DateTime(2026, 12, 1, 8), now), 'Tue');
      expect(chatListTime(DateTime(2026, 11, 1), now), '1 Nov');
      expect(dayAtTime(DateTime(2026, 12, 3, 9, 5), now), 'Today at 09:05');
      expect(dayAtTime(DateTime(2026, 12, 1, 8), now), 'Tuesday at 08:00');
    });
  });

  test('universal number format', () {
    expect(formatNumber(1234567), '1,234,567');
    expect(formatCount(0), '0');
    expect(formatCount(950), '950');
    expect(formatCount(1000), '1K');
    expect(formatCount(1234), '1.2K');
    expect(formatCount(12500), '13K');
    expect(formatCount(999999), '1M');
    expect(formatCount(1500000), '1.5M');
    expect(countLabel(1, 'product'), '1 product');
    expect(countLabel(1200, 'service'), '1.2K services');
    expect(formatDelta(15, 10), '+50%');
    expect(formatDelta(5, 10), '-50%');
    expect(formatDelta(3, 0), 'New');
    expect(formatDelta(0, 0), isNull);
  });
}
