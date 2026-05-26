import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

import '../models/job_request_search_item.dart';

class JobSearchParams {
  final String query;
  final String? category;

  const JobSearchParams({required this.query, this.category});

  @override
  bool operator ==(Object other) {
    return other is JobSearchParams &&
        other.query == query &&
        other.category == category;
  }

  @override
  int get hashCode => Object.hash(query, category);
}

final jobSearchProvider =
    FutureProvider.family<List<JobRequestSearchItem>, JobSearchParams>((
      ref,
      params,
    ) async {
      final trimmed = params.query.trim();

      final api = ref.watch(apiClientProvider);
      try {
        final queryParameters = <String, dynamic>{
          if (trimmed.isNotEmpty) 'keyword': trimmed,
          if ((params.category ?? '').trim().isNotEmpty)
            'category': params.category!.trim(),
          'status': 'pending',
          'limit': 20,
          'offset': 0,
        };

        dynamic response;
        try {
          response = await api.get(
            '/requests/market',
            queryParameters: queryParameters,
          );
        } catch (e) {
          // Some deployments expose this as POST-only; retry best-effort.
          final msg = e.toString();
          if (msg.contains('405') || msg.contains('Method Not Allowed')) {
            final endpoint = Uri(
              path: '/requests/market',
              queryParameters: queryParameters.map(
                (key, value) => MapEntry(key, value.toString()),
              ),
            ).toString();

            response = await api.post(endpoint);
          } else {
            rethrow;
          }
        }

        if (response is Map && response['success'] == true) {
          final data = response['data'];
          if (data is List) {
            return data
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .map(JobRequestSearchItem.fromJson)
                .toList();
          }
        }
      } catch (e) {
        // Best-effort: search should fail gracefully.
        // ignore: avoid_print
        debugPrint('❌ Error searching marketplace requests (${params.query}): $e');
      }

      return <JobRequestSearchItem>[];
    });
