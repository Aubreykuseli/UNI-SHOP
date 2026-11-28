import '../../../core/utils/formatters.dart';
import '../data/listings_repository.dart';

/// Product and service counters per category, shared by the Home chips and the Categories screen.
/// If the counts cannot load, the screens simply hide the counters.
class CategoryCounts {
  const CategoryCounts({this.byCategory = const {}, this.total});

  final Map<String, TypeCount> byCategory;

  /// Everything a buyer can see, for the "All" chip.
  final TypeCount? total;

  static Future<CategoryCounts> load(ListingsRepository repo, {String? collegeId}) async {
    try {
      final byCategory = await repo.categoryCounts(collegeId: collegeId);
      final total = await repo.typeTotals(collegeId: collegeId);
      return CategoryCounts(byCategory: byCategory, total: total);
    } catch (_) {
      return const CategoryCounts();
    }
  }
}

/// "12 products  ·  3 services". A part with zero is left out. Null when counts are unknown.
String? typeCountText(TypeCount? c) {
  if (c == null) return null;
  if (c.total == 0) return 'No listings yet';
  final parts = <String>[
    if (c.products > 0) countLabel(c.products, 'product'),
    if (c.services > 0) countLabel(c.services, 'service'),
  ];
  return parts.join('  ·  ');
}
