import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/network/api_client.dart';
import '../models/business_model.dart';

final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  final apiService = ref.read(apiClientProvider);
  return SearchRepository(apiService);
});

class SearchRepository {
  final ApiClient _apiService;

  SearchRepository(this._apiService);

  Future<({List<Business> results, String? message})> search(
    String query, {
    int? clientId,
    String? category,
    double? minRating,
  }) async {
    try {
      final response = await _apiService.get(
        '/search/',
        queryParameters: {
          'prompt': query,
          if (clientId != null) 'client_id': clientId,
          if (category != null && category.trim().isNotEmpty)
            'category': category.trim(),
          if (minRating != null) 'min_rating': minRating,
        },
      );
      if (response == null) return (results: <Business>[], message: null);

      // Handle both enveloped Map and direct List formats. Each row is
      // parsed in its own try so one malformed business doesn't dump the
      // whole response and force the caller to fall back to Supabase.
      List<Business> parseRows(Iterable<dynamic> raw) {
        final out = <Business>[];
        for (final e in raw) {
          if (e is! Map) continue;
          try {
            out.add(Business.fromJson(Map<String, dynamic>.from(e)));
          } catch (err) {
            print('⚠️ Skipping malformed business row from API: $err');
          }
        }
        return out;
      }

      BusinessSearchResponse searchResponse;
      if (response is List) {
        searchResponse = BusinessSearchResponse(
          success: true,
          data: parseRows(response),
        );
      } else if (response is Map) {
        final mapJson = Map<String, dynamic>.from(response);
        final dataField = mapJson['data'];
        searchResponse = BusinessSearchResponse(
          success: mapJson['success'] == true,
          data: dataField is List ? parseRows(dataField) : <Business>[],
          message: mapJson['message']?.toString(),
        );
      } else {
        return (
          results: <Business>[],
          message: 'Formato de respuesta desconocido',
        );
      }

      final localCount = searchResponse.data.where((b) => b.id > 0).length;
      final googleCount = searchResponse.data.where((b) => b.id < 0).length;
      final serviceCount = searchResponse.data
          .where((b) => (b.category ?? '') == 'Service Result')
          .length;

      print('🔍 Search response for "$query":');
      print('   - Total: ${searchResponse.data.length}');
      print('   - Local results: $localCount');
      print('   - Service matches: $serviceCount');
      print('   - Google results: $googleCount');

      return (results: searchResponse.data, message: searchResponse.message);
    } catch (e) {
      if (e.toString().contains('503')) {
        throw Exception(
          'Servicio no disponible momentáneamente. Por favor intenta más tarde.',
        );
      }
      // API failed → fallback to Supabase direct query
      print('⚠️ Search API failed ($e), falling back to Supabase...');
      try {
        return await _searchViaSupabase(query, category: category);
      } catch (_) {
        throw Exception('Failed to search: $e');
      }
    }
  }

  Future<({List<Business> results, String? message})> _searchViaSupabase(
    String query, {
    String? category,
  }) async {
    final db = Supabase.instance.client;
    // Sanitize to avoid PostgREST wildcard injection
    final safeQuery = query.replaceAll('%', '').replaceAll('_', '').trim();
    if (safeQuery.isEmpty) return (results: <Business>[], message: null);

    final seen = <int>{};
    final rows = <Map<String, dynamic>>[];

    // 1. Search businesses by name
    try {
      var q = db
          .from('business')
          .select('*, services(*), addresses(*)')
          .ilike('name', '%$safeQuery%');
      if (category != null && category.trim().isNotEmpty) {
        q = q.eq('category', category.trim());
      }
      final bizRows = await q.limit(20);
      for (final row in bizRows) {
        final id = (row['id'] as num?)?.toInt() ?? 0;
        if (id > 0 && seen.add(id)) rows.add(row);
      }
    } catch (e) {
      print('⚠️ Supabase business search failed: $e');
    }

    // 2. Search services by name or service_category
    try {
      final svcRows = await db
          .from('services')
          .select('*, business(*, addresses(*))')
          .or('name.ilike.%$safeQuery%,service_category.ilike.%$safeQuery%')
          .limit(10);
      for (final svcRow in svcRows) {
        final parentBiz = svcRow['business'] as Map<String, dynamic>?;
        if (parentBiz == null) continue;
        final bizId = (parentBiz['id'] as num?)?.toInt() ?? 0;
        if (bizId <= 0) continue;
        final merged = Map<String, dynamic>.from(parentBiz)
          ..['name'] = svcRow['name'] ?? parentBiz['name']
          ..['profile_image'] =
              svcRow['profile_image'] ??
              svcRow['images'] ??
              parentBiz['profile_image']
          ..['category'] = 'Service Result'
          ..['services'] = [svcRow]
          ..['addresses'] = parentBiz['addresses'] ?? [];
        if (seen.add(bizId)) rows.add(merged);
      }
    } catch (e) {
      print('⚠️ Supabase service search failed: $e');
    }

    print('🔍 Supabase fallback search for "$safeQuery": ${rows.length} results');
    final parsed = <Business>[];
    for (final r in rows) {
      try {
        parsed.add(Business.fromJson(r));
      } catch (e) {
        // Skip malformed rows so a single bad record doesn't poison the
        // whole search response.
        print('⚠️ Skipping malformed business row: $e');
      }
    }
    return (
      results: parsed,
      message: null,
    );
  }
}
