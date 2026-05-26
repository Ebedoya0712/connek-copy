import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/network/api_client.dart';
import '../models/review_model.dart';
import 'package:flutter/foundation.dart';
// Note: You might need to create CommentModel if it doesn't exist, or use dynamic for now.

final reviewServiceProvider = Provider<ReviewService>((ref) {
  final apiService = ref.watch(apiClientProvider);
  return ReviewService(apiService, Supabase.instance.client);
});

class ReviewService {
  final ApiClient _apiService;
  final SupabaseClient _supabase;

  ReviewService(this._apiService, this._supabase);

  // Get Reviews for a Business
  Future<List<ReviewModel>> getReviews(String businessId) async {
    try {
      final response = await _apiService.get(
        '/social/reviews/business/$businessId',
      );

      if (response is List) {
        return response.map((json) => ReviewModel.fromJson(json)).toList();
      } else if (response is Map && response.containsKey('data')) {
        // Handle if wrapped in response object
        final list = response['data'] as List;
        return list.map((json) => ReviewModel.fromJson(json)).toList();
      }
      return [];
    } catch (e) {
      debugPrint('⚠️ API fetch reviews failed: $e. Trying Direct DB...');
      try {
        final data = await _supabase
            .from('reviews')
            .select('*, client(*)')
            .eq('business_id', businessId)
            .order('created_at', ascending: false);

        // Map Supabase response to ReviewModel
        // The ReviewModel.fromJson expects 'client' to be a Map if present
        // Supabase returns nested object as Map, so it should work.
        return (data as List).map((json) {
          // Ensure client is handled if Supabase returns inner join format different from API
          return ReviewModel.fromJson(json);
        }).toList();
      } catch (dbError) {
        debugPrint('❌ Direct DB fetch reviews failed: $dbError');
        return [];
      }
    }
  }

  // Get Reviews for an Employee
  Future<List<ReviewModel>> getReviewsByEmployee(String employeeId) async {
    try {
      final response = await _apiService.get(
        '/social/reviews/employee/$employeeId',
      );

      if (response is List) {
        return response.map((json) => ReviewModel.fromJson(json)).toList();
      } else if (response is Map && response.containsKey('data')) {
        final list = response['data'] as List;
        return list.map((json) => ReviewModel.fromJson(json)).toList();
      }
      return [];
    } catch (e) {
      debugPrint('⚠️ API fetch employee reviews failed: $e. Trying Direct DB...');
      try {
        final data = await _supabase
            .from('reviews')
            .select('*, client(*)')
            .eq('employee_id', employeeId)
            .order('created_at', ascending: false);

        return (data as List)
            .map((json) => ReviewModel.fromJson(json))
            .toList();
      } catch (dbError) {
        debugPrint('❌ Direct DB fetch employee reviews failed: $dbError');
        return [];
      }
    }
  }

  // Create a Review
  Future<ReviewModel> createReview({
    required int clientId,
    required int businessId,
    int? employeeId,
    required int rating,
    required String content,
  }) async {
    try {
      final body = {
        'client_id': clientId,
        'business_id': businessId,
        if (employeeId != null) 'employee_id': employeeId,
        'rating': rating,
        'content': content,
      };

      final response = await _apiService.post(
        '/social/reviews/create',
        body: body,
      );

      // Assuming backend returns the created object directly or in 'data'
      if (response is Map && response.containsKey('data')) {
        return ReviewModel.fromJson(response['data']);
      }

      return ReviewModel.fromJson(response);
    } catch (e) {
      debugPrint('⚠️ API create review failed: $e. Trying Direct DB...');
      try {
        final res = await _supabase
            .from('reviews')
            .insert({
              'client_id': clientId,
              'business_id': businessId,
              if (employeeId != null) 'employee_id': employeeId,
              'rating': rating,
              'content': content,
            })
            .select('*, client(*)')
            .single();
        return ReviewModel.fromJson(res);
      } catch (dbError) {
        debugPrint('❌ Direct DB create review failed: $dbError');
        throw Exception('Failed to create review via API and DB: $e');
      }
    }
  }

  // Create a Comment (Reply to review)
  Future<dynamic> createComment({
    required int clientId,
    required int reviewId,
    required String content,
    int? parentId,
  }) async {
    try {
      final body = {
        'client_id': clientId,
        'review_id': reviewId,
        'content': content,
        'parent_id': parentId,
      };

      final response = await _apiService.post(
        '/social/comments/create',
        body: body,
      );
      return response;
    } catch (e) {
      debugPrint('❌ API create comment failed: $e');
      return null;
    }
  }

  // Toggle Like (Review or Comment)
  Future<dynamic> toggleLike({
    required int clientId,
    required int targetId,
    required String targetType, // 'review' or 'comment'
  }) async {
    try {
      final body = {
        'client_id': clientId,
        'target_id': targetId,
        'target_type': targetType,
      };

      final response = await _apiService.post(
        '/social/likes/toggle',
        body: body,
      );
      return response;
    } catch (e) {
      debugPrint('❌ API toggle like failed: $e');
      return null;
    }
  }

  // Get Comments for a Review
  Future<List<dynamic>> getComments(int reviewId) async {
    try {
      final response = await _apiService.get(
        '/social/comments/review/$reviewId',
      );
      if (response is List) {
        return response;
      } else if (response is Map && response.containsKey('data')) {
        return response['data'] as List;
      }
      return [];
    } catch (e) {
      debugPrint('❌ API get comments failed: $e');
      return [];
    }
  }
}
