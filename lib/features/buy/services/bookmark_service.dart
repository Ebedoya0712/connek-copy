import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/network/api_client.dart';

final bookmarkServiceProvider = Provider<BookmarkService>((ref) {
  final apiService = ref.watch(apiClientProvider);
  return BookmarkService(apiService);
});

class BookmarkService {
  final ApiClient _apiService;

  BookmarkService(this._apiService);

  Future<List<Map<String, dynamic>>> getClientBookmarks({
    required int clientId,
  }) async {
    try {
      final response = await _apiService.get(
        '/business/bookmarks/client/$clientId',
      );
      if (response != null &&
          response['success'] == true &&
          response['data'] is List) {
        return List<Map<String, dynamic>>.from(response['data']);
      }
    } catch (_) {}

    try {
      final rows = await Supabase.instance.client
          .from('bookmark')
          .select('*')
          .eq('client_id', clientId)
          .order('id', ascending: false);
      return List<Map<String, dynamic>>.from(rows as List);
    } catch (_) {
      return [];
    }
  }

  /// Check if a specific business is bookmarked.
  ///
  /// Hits the bookmark table directly (same column `getClientBookmarks` and
  /// the dashboard list use) so the public profile's icon stays in sync with
  /// what actually lives in Supabase. The /check API is kept as a fallback
  /// in case RLS blocks the direct read.
  Future<bool> isBusinessBookmarked({
    required int businessId,
    required int clientId,
    int? oboBusinessId,
  }) async {
    try {
      final rows = await Supabase.instance.client
          .from('bookmark')
          .select('id')
          .eq('client_id', clientId)
          .eq('business_id', businessId)
          .limit(1);
      return (rows as List).isNotEmpty;
    } catch (_) {}

    try {
      final response = await _apiService.get(
        '/business/bookmarks/check/$businessId',
        queryParameters: {
          'client_id': clientId,
          'obo_business_id': oboBusinessId ?? 0,
        },
      );
      if (response != null && response['success'] == true) {
        return response['data']?['bookmarked'] == true;
      }
    } catch (_) {}
    return false;
  }

  /// Toggle bookmark for a business.
  Future<bool> toggleBookmark({
    required int clientId,
    required int businessId,
    int? oboBusinessId,
  }) async {
    try {
      final response = await _apiService.post(
        '/business/bookmarks/toggle',
        body: {
          'client_id': clientId,
          'business_id': businessId,
          'obo_business_id': oboBusinessId ?? 0,
        },
      );
      return response != null && response['success'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> createBusinessBookmark({
    required int clientId,
    required int bookBusinessId,
    String? notes,
  }) async {
    try {
      final response = await _apiService.postForm(
        '/business/bookmarks/create',
        fields: {
          'client_id': clientId,
          'book_business_id': bookBusinessId,
          if (notes != null) 'notes': notes,
        },
      );

      if (response != null && response['success'] == true) {
        final data = response['data'];
        if (data is Map) return Map<String, dynamic>.from(data);
      }
    } catch (_) {}

    try {
      final inserted = await Supabase.instance.client
          .from('bookmark')
          .insert({
            'client_id': clientId,
            'book_business_id': bookBusinessId,
            if (notes != null) 'notes': notes,
          })
          .select('*')
          .maybeSingle();
      if (inserted != null) return Map<String, dynamic>.from(inserted);
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<bool> deleteBookmark({required int bookmarkId}) async {
    try {
      final response = await _apiService.delete(
        '/business/bookmarks/$bookmarkId',
      );
      if (response != null && response['success'] == true) return true;
    } catch (_) {}

    try {
      await Supabase.instance.client.from('bookmark').delete().eq('id', bookmarkId);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── Service bookmarks ──────────────────────────────────────────────────────
  // Stored in `bookmark` table: book_business_id = service.business_id,
  // notes = JSON {"t":"s","sid":X,"n":"name","img":"url","price":"0","biz":"BizName"}

  Future<Map<String, dynamic>?> createServiceBookmark({
    required int clientId,
    required int serviceId,
    required int businessId,
    required String serviceName,
    String serviceImage = '',
    String servicePrice = '0',
    String businessName = '',
  }) async {
    final notes = jsonEncode({
      't': 's',
      'sid': serviceId,
      'n': serviceName,
      'img': serviceImage,
      'price': servicePrice,
      'biz': businessName,
    });
    return createBusinessBookmark(
      clientId: clientId,
      bookBusinessId: businessId,
      notes: notes,
    );
  }

  Future<List<Map<String, dynamic>>> getClientServiceBookmarks({
    required int clientId,
  }) async {
    final all = await getClientBookmarks(clientId: clientId);
    final result = <Map<String, dynamic>>[];
    for (final bm in all) {
      final notes = bm['notes'];
      if (notes == null) continue;
      try {
        final decoded = jsonDecode(notes.toString());
        if (decoded is Map && decoded['t'] == 's') {
          result.add({
            ...bm,
            '_service_id': (decoded['sid'] as num?)?.toInt(),
            '_service_name': decoded['n'] as String? ?? '',
            '_service_image': decoded['img'] as String? ?? '',
            '_service_price': decoded['price'] as String? ?? '0',
            '_biz_name': decoded['biz'] as String? ?? '',
          });
        }
      } catch (_) {}
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> getClientBusinessBookmarks({
    required int clientId,
  }) async {
    final all = await getClientBookmarks(clientId: clientId);
    return all.where((bm) {
      final notes = bm['notes'];
      if (notes == null) return true; // no notes = business bookmark
      try {
        final decoded = jsonDecode(notes.toString());
        return !(decoded is Map && decoded['t'] == 's');
      } catch (_) {
        return true;
      }
    }).toList();
  }
}
