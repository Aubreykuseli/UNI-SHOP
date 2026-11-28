import 'package:flutter/material.dart';

import '../../../core/di/service_locator.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/ui/feedback.dart';
import '../data/listings_repository.dart';
import 'listing_card.dart';

/// Shown under "No matches": searches to try and what is popular right now, so an empty
/// search is never a dead end.
class NoResultsSuggestions extends StatefulWidget {
  const NoResultsSuggestions({super.key, required this.query, this.onQuery});

  /// What was searched, possibly empty when only filters are on.
  final String query;

  /// Runs a suggested search.
  final ValueChanged<String>? onQuery;

  @override
  State<NoResultsSuggestions> createState() => _NoResultsSuggestionsState();
}

class _Data {
  const _Data(this.terms, this.popular);
  final List<String> terms;
  final List<Listing> popular;
}

class _NoResultsSuggestionsState extends State<NoResultsSuggestions> {
  final _repo = locator<ListingsRepository>();
  late Future<_Data> _future = _load();

  @override
  void didUpdateWidget(NoResultsSuggestions old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _future = _load();
  }

  Future<_Data> _load() async {
    final q = widget.query.trim().toLowerCase();
    final terms = <String>[];
    try {
      // Try each word, longest first, then the first three letters, to find close matches.
      final probes = <String>[
        ...(q.split(RegExp(r'\s+'))..removeWhere((w) => w.length < 3)..sort((a, b) => b.length.compareTo(a.length))),
        if (q.length >= 3) q.substring(0, 3),
      ];
      for (final probe in probes.toSet().take(4)) {
        for (final s in await _repo.suggestions(probe)) {
          if (s.toLowerCase() != q && !terms.any((t) => t.toLowerCase() == s.toLowerCase())) terms.add(s);
        }
        if (terms.length >= 8) break;
      }
    } catch (_) {/* suggestions are optional */}
    var popular = <Listing>[];
    try {
      popular = (await _repo.search(const ListingFilters(sort: SortOrder.popular))).take(8).toList();
    } catch (_) {/* optional too */}
    return _Data(terms.take(8).toList(), popular);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FutureBuilder<_Data>(
      future: _future,
      builder: (context, snap) {
        final d = snap.data;
        if (d == null || (d.terms.isEmpty && d.popular.isEmpty)) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (d.terms.isNotEmpty && widget.onQuery != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, Space.sm),
              child: Semantics(header: true, child: Text('Try searching for', style: context.text.titleLarge)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
                for (final t in d.terms)
                  Semantics(
                    button: true,
                    label: 'Search for $t',
                    excludeSemantics: true,
                    child: InkWell(
                      borderRadius: Radii.rSm,
                      onTap: () {
                        Haptic.tap();
                        widget.onQuery!(t);
                      },
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                        decoration: BoxDecoration(borderRadius: Radii.rSm, border: Border.all(color: p.border)),
                        child: Text(t, style: context.text.labelMedium?.copyWith(color: p.ink)),
                      ),
                    ),
                  ),
              ]),
            ),
          ],
          if (d.popular.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, 0),
              child: Semantics(header: true, child: Text('Popular right now', style: context.text.titleLarge)),
            ),
            SizedBox(
              height: 258,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
                itemCount: d.popular.length,
                separatorBuilder: (_, __) => const SizedBox(width: Space.md),
                itemBuilder: (_, i) => SizedBox(width: 160, child: ListingCard(listing: d.popular[i])),
              ),
            ),
          ],
          const SizedBox(height: Space.lg),
        ]);
      },
    );
  }
}
