import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/offline_cache.dart';

import 'models.dart';

/// Colleges, campuses and categories. Public read; cached for the session.
class CatalogRepository {
  CatalogRepository(this._client, this._cache);
  final SupabaseClient _client;
  final OfflineCache _cache;

  /// Caching is best effort: a storage failure must never turn a good response into an error.
  void _saveCache(String key, List<Map<String, dynamic>> rows) {
    try {
      _cache.put(key, rows).catchError((Object e) => debugPrint('[catalog] cache $key failed: $e'));
    } catch (e) {
      debugPrint('[catalog] cache $key failed: $e');
    }
  }

  List<College>? _colleges;
  List<Category>? _categories;

  Future<List<College>> colleges({bool refresh = false}) async {
    if (_colleges != null && !refresh) return _colleges!;
    List<Map<String, dynamic>> rows;
    try {
      rows = await _client
          .from('colleges')
          .select('id, name, short_name, campuses(id, name, city)')
          .eq('is_active', true)
          .order('sort_order')
          .order('name');
      _saveCache('colleges', rows);
    } catch (e) {
      debugPrint('[catalog] colleges failed: ${e.runtimeType}: $e');
      final cached = _cache.list('colleges');
      if (cached == null) rethrow;
      rows = cached;
    }
    _colleges = rows.map<College>((r) => College.fromMap(r)).toList();
    return _colleges!;
  }

  final Map<String, List<Category>> _subs = {};

  Future<List<Category>> subcategories(String parentId) async {
    if (_subs.containsKey(parentId)) return _subs[parentId]!;
    final rows = await _client
        .from('categories')
        .select('id, name, slug')
        .eq('parent_id', parentId)
        .eq('is_active', true)
        .order('sort_order');
    return _subs[parentId] = rows
        .map<Category>((r) => Category(id: r['id'] as String, name: r['name'] as String, slug: r['slug'] as String))
        .toList();
  }

  Future<List<Category>> categories({bool refresh = false}) async {
    if (_categories != null && !refresh) return _categories!;
    List<Map<String, dynamic>> rows;
    try {
      rows = await _client.from('categories').select('id, name, slug').isFilter('parent_id', null).eq('is_active', true).order('sort_order');
      _saveCache('categories', rows);
    } catch (e) {
      debugPrint('[catalog] categories failed: ${e.runtimeType}: $e');
      final cached = _cache.list('categories');
      if (cached == null) rethrow;
      rows = cached;
    }
    _categories = rows
        .map<Category>((r) => Category(id: r['id'] as String, name: r['name'] as String, slug: r['slug'] as String))
        .toList();
    return _categories!;
  }
}
