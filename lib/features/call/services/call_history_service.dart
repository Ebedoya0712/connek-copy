import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

final callHistoryServiceProvider = Provider<CallHistoryService>((ref) {
  return CallHistoryService(ref.watch(apiClientProvider));
});

class CallHistoryService {
  final ApiClient _apiService;

  CallHistoryService(this._apiService);

  Future<List<Map<String, dynamic>>> getHistory({
    required int userId,
    required String userType,
  }) async {
    final response = await _apiService.get(
      '/calls/history/$userId?user_type=$userType',
    );

    if (response != null && response['success'] == true) {
      final data = response['data'];
      if (data is List) {
        return data
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }

    return [];
  }
}
