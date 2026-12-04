String _group(int n) {
  final whole = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  return buf.toString();
}

/// Prices only. Everything else that is a number uses [formatNumber] or [formatCount].
String formatMwk(num value) => 'MWK ${_group(value.round())}';

/// Universal number format for the whole app (counts, stats, totals; not prices).
/// Full digits with thousands separators: 12,345.
String formatNumber(num value) {
  final n = value.round();
  return n < 0 ? '-${_group(-n)}' : _group(n);
}

/// Universal short number format for badges, chips and stat cards:
/// 950, 1.2K, 12K, 125K, 1.5M, 2B. Under 1,000 the exact number is shown.
String formatCount(num value) {
  final n = value.round();
  if (n < 0) return '-${formatCount(-n)}';
  if (n < 1000) return '$n';
  const units = ['K', 'M', 'B'];
  var scaled = n / 1000.0;
  var u = 0;
  while (true) {
    final rounded = scaled < 10 ? (scaled * 10).round() / 10 : scaled.round().toDouble();
    if (rounded >= 1000 && u < units.length - 1) {
      scaled = scaled / 1000;
      u++;
      continue;
    }
    final text = rounded == rounded.roundToDouble() ? rounded.round().toString() : rounded.toStringAsFixed(1);
    return '$text${units[u]}';
  }
}

/// "1 product", "12 products", "1.2K products".
String countLabel(int n, String singular, [String? plural]) => '${formatCount(n)} ${n == 1 ? singular : (plural ?? '${singular}s')}';

/// A signed percentage change for dashboards, or null when there is nothing to compare with.
String? formatDelta(num current, num previous) {
  if (previous <= 0) return current > 0 ? 'New' : null;
  final pct = ((current - previous) * 100 / previous).round();
  if (pct == 0) return '0%';
  return '${pct > 0 ? '+' : '-'}${formatCount(pct.abs())}%';
}

// ---------------------------------------------------------------------------------------------------------
// Dates and times. ONE set of rules for the whole app and the website. Times are 24 hour (14:05). Dates are
// "3 Dec" in the current year and "3 Dec 2025" in any other year. Never write your own "3d ago" or a raw
// DateTime.toString: use these.
// ---------------------------------------------------------------------------------------------------------

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String _plural(int n, String unit) => '$n $unit${n == 1 ? '' : 's'}';

DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// Whole calendar days from [t] to [now] (0 = same day, 1 = yesterday). Computed on dates, so a daylight saving
/// change or a 23:50 message never counts a day too many or too few.
int calendarDaysBetween(DateTime t, DateTime now) {
  final a = _dayOf(t);
  final b = _dayOf(now);
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// Whole calendar months from [t] to [now] (a month is complete on the same day number).
int _monthsBetween(DateTime t, DateTime now) {
  var m = (now.year - t.year) * 12 + now.month - t.month;
  if (now.day < t.day) m--;
  return m < 0 ? 0 : m;
}

/// Relative time for feeds, reviews, notifications and listings:
/// Just now, 5 minutes ago, 1 hour ago, Yesterday, 3 days ago, 2 weeks ago, 4 months ago, 2 years ago.
/// A time in the future (a clock that is a little ahead) reads as Just now.
String timeAgo(DateTime t, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final d = n.difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${_plural(d.inMinutes, 'minute')} ago';
  if (d.inHours < 24) return '${_plural(d.inHours, 'hour')} ago';
  final days = calendarDaysBetween(t, n);
  if (days <= 1) return 'Yesterday';
  if (days < 7) return '$days days ago';
  final months = _monthsBetween(t, n);
  if (months < 1) return '${_plural(days ~/ 7, 'week')} ago';
  if (months < 12) return '${_plural(months, 'month')} ago';
  return '${_plural(months ~/ 12, 'year')} ago';
}

/// 3 Dec 2026. The full date, with the year, for records (joined, payments, strikes, plan end dates).
String shortDate(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}';

/// 3 Dec in the current year, 3 Dec 2025 in any other year.
String dateLabel(DateTime t, [DateTime? now]) {
  final n = now ?? DateTime.now();
  return t.year == n.year ? '${t.day} ${_months[t.month - 1]}' : shortDate(t);
}

/// 14:05, 24 hour with a leading zero.
String clockTime(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// 3 Dec 2026, 14:05 (or 3 Dec, 14:05 in the current year).
String dateTimeLabel(DateTime t, [DateTime? now]) => '${dateLabel(t, now)}, ${clockTime(t)}';

/// Today, Yesterday, a weekday for the last week (Monday), then the date. For the chips between days of a chat.
String dayLabel(DateTime t, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final days = calendarDaysBetween(t, n);
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 7) return _weekdays[t.weekday - 1];
  return dateLabel(t, n);
}

/// The time on a chat list row: 14:05 today, Yesterday, a short weekday (Mon) for the last week, then 3 Dec.
String chatListTime(DateTime t, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final days = calendarDaysBetween(t, n);
  if (days <= 0) return clockTime(t);
  if (days == 1) return 'Yesterday';
  if (days < 7) return _weekdays[t.weekday - 1].substring(0, 3);
  return dateLabel(t, n);
}

/// "Today at 14:05", "Yesterday at 22:40", "Monday at 08:00", "12 Nov at 08:00". For last seen and receipts.
String dayAtTime(DateTime t, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final days = calendarDaysBetween(t, n);
  final day = days <= 0
      ? 'Today'
      : days == 1
          ? 'Yesterday'
          : days < 7
              ? _weekdays[t.weekday - 1]
              : dateLabel(t, n);
  return '$day at ${clockTime(t)}';
}

String formatDistance(double meters) =>
    meters < 1000 ? '${meters.round()} m' : '${(meters / 1000).toStringAsFixed(meters < 10000 ? 1 : 0)} km';

String formatDuration(double seconds) {
  final m = (seconds / 60).round();
  if (m < 1) return '1 min';
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? '$h h' : '$h h $r min';
}
