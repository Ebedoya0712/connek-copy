import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

import '../../../../core/config/api_config.dart';
import '../models/employee_performance_model.dart';

class EmployeePerformanceProvider with ChangeNotifier {
  EmployeePerformanceSummary? _summary;
  bool _isLoading = false;
  String? _error;

  EmployeePerformanceSummary? get summary => _summary;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> fetchSummary(
    int businessId,
    int employeeId, {
    String? startDate,
    String? endDate,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final uri =
          Uri.parse(
            '${ApiConfig.baseUrl}/employees/$employeeId/performance',
          ).replace(
            queryParameters: {
              'business_id': businessId.toString(),
              if (startDate != null) 'start_date': startDate,
              if (endDate != null) 'end_date': endDate,
            },
          );

      final response = await http.get(uri, headers: ApiConfig.headers);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          _summary = EmployeePerformanceSummary.fromJson(
            (data['data'] as Map).cast<String, dynamic>(),
          );
        } else {
          _error = (data['error'] as String?) ?? 'Error desconocido';
        }
      } else {
        _error = 'HTTP ${response.statusCode}';
      }
    } catch (e) {
      _error = 'Error al cargar rendimiento: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
