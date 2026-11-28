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

String timeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 7) return '${d.inDays} d ago';
  return shortDate(t);
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String shortDate(DateTime t) => '${t.day} ${_months[t.month - 1]} ${t.year}';

String clockTime(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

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
