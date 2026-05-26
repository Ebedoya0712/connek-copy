import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../models/job_model.dart';

final jobsServiceProvider = Provider<JobsService>((ref) {
  return JobsService(ref.watch(apiClientProvider));
});

class JobsService {
  final ApiClient _api;
  JobsService(this._api);

  /// GET /jobs?business_id={businessId}
  Future<List<Job>> getJobs(int businessId) async {
    try {
      final res = await _api.get('/jobs?business_id=$businessId');
      if (res != null && res['success'] == true) {
        final data = res['data'] as List;
        return data
            .map((j) => Job.fromApiJson(j as Map<String, dynamic>))
            .toList();
      }
    } catch (e) {
      debugPrint('JobsService.getJobs error: $e');
    }
    return [];
  }
}
