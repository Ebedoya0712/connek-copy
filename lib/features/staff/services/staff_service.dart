import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/network/api_client.dart';
import '../models/skill_model.dart';
import '../models/evaluation_model.dart';
import '../models/time_log_model.dart';
// import '../models/activity_model.dart';
// import '../models/task_model.dart';

final staffServiceProvider = Provider<StaffService>((ref) {
  final apiService = ref.watch(apiClientProvider);
  return StaffService(apiService);
});

class StaffService {
  final ApiClient _apiService;

  StaffService(this._apiService);

  // --- Skills ---
  Future<List<EmployeeSkill>> getEmployeeSkills(int employeeId) async {
    try {
      final response = await _apiService.get(
        '/skills/employee/$employeeId/skills',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'] as List;
        return data.map((json) => EmployeeSkill.fromJson(json)).toList();
      }
    } catch (e) {
      debugPrint('Error fetching employee skills: $e');
    }

    // Supabase fallback
    try {
      final db = Supabase.instance.client;
      final rows = await db
          .from('employee_skills')
          .select('*, skills(*)')
          .eq('employee_id', employeeId);
      return rows
          .map(
            (r) => EmployeeSkill.fromJson(
              Map<String, dynamic>.from(r as Map),
            ),
          )
          .toList();
    } catch (dbError) {
      debugPrint('Error fetching employee skills from DB: $dbError');
    }
    return [];
  }

  Future<bool> assignSkill(
    int employeeId,
    int skillId,
    int proficiencyLevel,
  ) async {
    try {
      final response = await _apiService.post(
        '/skills/employee/$employeeId/skills',
        body: {'skill_id': skillId, 'proficiency_level': proficiencyLevel},
      );
      return response != null && response['success'] == true;
    } catch (e) {
      debugPrint('Error assigning skill: $e');
      return false;
    }
  }

  // --- Evaluations ---
  Future<EmployeeRating?> getEmployeeRating(int employeeId) async {
    try {
      final response = await _apiService.get(
        '/evaluations/employee/$employeeId/rating',
      );
      if (response != null && response['success'] == true) {
        return EmployeeRating.fromJson(response['data']);
      }
    } catch (e) {
      debugPrint('Error fetching employee rating: $e');
    }

    // Supabase fallback — compute rating aggregates from evaluations table
    try {
      final db = Supabase.instance.client;
      final rows = await db
          .from('evaluations')
          .select('rating')
          .eq('employee_id', employeeId);
      if (rows.isNotEmpty) {
        final ratings = rows.map((r) => (r['rating'] as num).toInt()).toList();
        final avg = ratings.reduce((a, b) => a + b) / ratings.length;
        final dist = <int, int>{};
        for (final r in ratings) {
          dist[r] = (dist[r] ?? 0) + 1;
        }
        return EmployeeRating(
          averageRating: avg,
          totalEvaluations: ratings.length,
          ratingDistribution: dist,
          recentEvaluations: [],
        );
      }
    } catch (dbError) {
      debugPrint('Error fetching employee rating from DB: $dbError');
    }
    return null;
  }

  Future<List<Evaluation>> getEmployeeEvaluations(int employeeId) async {
    try {
      final response = await _apiService.get(
        '/evaluations/employee/$employeeId',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'] as List;
        return data.map((json) => Evaluation.fromJson(json)).toList();
      }
    } catch (e) {
      debugPrint('Error fetching employee evaluations: $e');
    }

    // Supabase fallback
    try {
      final db = Supabase.instance.client;
      final rows = await db
          .from('evaluations')
          .select('*, users(*), tasks(*)')
          .eq('employee_id', employeeId)
          .order('created_at', ascending: false);
      return rows
          .map(
            (r) => Evaluation.fromJson(Map<String, dynamic>.from(r as Map)),
          )
          .toList();
    } catch (dbError) {
      debugPrint('Error fetching employee evaluations from DB: $dbError');
    }
    return [];
  }

  // --- Performance ---
  Future<Map<String, dynamic>?> getEmployeePerformance(
    int employeeId,
    int businessId,
  ) async {
    try {
      final response = await _apiService.get(
        '/employees/$employeeId/performance?business_id=$businessId',
      );
      if (response != null && response['success'] == true) {
        return response['data'];
      }
      return null;
    } catch (e) {
      debugPrint('Error fetching employee performance: $e');
      return null;
    }
  }

  // --- Time Logs ---
  Future<List<TimeLog>> getEmployeeTimeLogs(int employeeId) async {
    try {
      final response = await _apiService.get(
        '/time-tracking/employee/$employeeId',
      );
      if (response != null && response['success'] == true) {
        final data = response['data'] as List;
        return data.map((json) => TimeLog.fromJson(json)).toList();
      }
    } catch (e) {
      debugPrint('Error fetching employee time logs: $e');
    }

    // Supabase fallback
    try {
      final db = Supabase.instance.client;
      final rows = await db
          .from('time_logs')
          .select('*, employees(*), tasks(*)')
          .eq('employee_id', employeeId)
          .order('created_at', ascending: false);
      return rows
          .map((r) => TimeLog.fromJson(Map<String, dynamic>.from(r as Map)))
          .toList();
    } catch (dbError) {
      debugPrint('Error fetching employee time logs from DB: $dbError');
    }
    return [];
  }
}
