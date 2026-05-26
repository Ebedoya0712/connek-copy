import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';

final marketingServiceProvider = Provider((ref) {
  final apiService = ref.watch(apiClientProvider);
  return MarketingService(apiService);
});

class MarketingService {
  final ApiClient _apiService;

  MarketingService(this._apiService);

  /// Chat with the marketing advisor
  Future<Map<String, dynamic>> chatWithAdvisor({
    required List<Map<String, String>> messages,
    Object? clientId,
  }) async {
    final response = await _apiService.post(
      '/api/v1/marketing/chat',
      body: {'messages': messages, if (clientId != null) 'client_id': clientId},
    );
    return response as Map<String, dynamic>;
  }

  /// Generate a marketing video (Async)
  Future<Map<String, dynamic>> generateVideo({
    required String prompt,
    Object? clientId,
    String? voiceId,
  }) async {
    final response = await _apiService.post(
      '/api/v1/marketing/generate',
      body: {
        'prompt': prompt,
        if (clientId != null) 'client_id': clientId,
        if (voiceId != null) 'voice_id': voiceId,
      },
    );
    return response as Map<String, dynamic>;
  }

  /// Generate a marketing image
  Future<Map<String, dynamic>> generateImage({
    required String prompt,
    Object? clientId,
    String aspectRatio = "1:1",
  }) async {
    final response = await _apiService.post(
      '/api/v1/marketing/image',
      body: {
        'prompt': prompt,
        if (clientId != null) 'client_id': clientId,
        'aspect_ratio': aspectRatio,
      },
    );
    return response as Map<String, dynamic>;
  }

  /// Check job status
  Future<Map<String, dynamic>> getJobStatus(String jobId) async {
    final response = await _apiService.get('/api/v1/marketing/status/$jobId');
    return response as Map<String, dynamic>;
  }
}
