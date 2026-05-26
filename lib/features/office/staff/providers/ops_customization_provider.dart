import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../../../core/config/api_config.dart';

class OpsCustomizationProvider with ChangeNotifier {
  List<Map<String, dynamic>> _areas = const [];
  List<Map<String, dynamic>> _purposes = const [];
  Map<int, Map<String, dynamic>> _employeeTagsByEmployeeId = {};
  bool _isLoading = false;
  String? _error;

  List<Map<String, dynamic>> get areas => _areas;
  List<Map<String, dynamic>> get purposes => _purposes;
  Map<int, Map<String, dynamic>> get employeeTagsByEmployeeId =>
      _employeeTagsByEmployeeId;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Map<String, dynamic>? getEmployeeTags(int employeeId) {
    return _employeeTagsByEmployeeId[employeeId];
  }

  String? areaNameForId(int? areaId) {
    if (areaId == null) return null;
    for (final area in _areas) {
      final id = (area['id'] as num?)?.toInt();
      if (id == areaId) return (area['name'] ?? '').toString();
    }
    return null;
  }

  String? purposeNameForId(int? purposeId) {
    if (purposeId == null) return null;
    for (final purpose in _purposes) {
      final id = (purpose['id'] as num?)?.toInt();
      if (id == purposeId) return (purpose['name'] ?? '').toString();
    }
    return null;
  }

  Future<void> fetchAll(int businessId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _fetchAreas(businessId),
        _fetchPurposes(businessId),
        _fetchEmployeeTags(businessId),
      ]);
      _areas = results[0];
      _purposes = results[1];
      _employeeTagsByEmployeeId = {
        for (final row in results[2])
          ((row['employee_id'] as num?)?.toInt() ?? -1): row,
      }..remove(-1);
    } catch (_) {
      // Silently ignore — backend may be cold-starting
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchEmployeeTags(int businessId) async {
    try {
      final rows = await _fetchEmployeeTags(businessId);
      _employeeTagsByEmployeeId = {
        for (final row in rows)
          ((row['employee_id'] as num?)?.toInt() ?? -1): row,
      }..remove(-1);
      notifyListeners();
    } catch (_) {
      // Silently ignore — tags are optional
    }
  }

  Future<List<Map<String, dynamic>>> _fetchAreas(int businessId) async {
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/ops/areas?business_id=$businessId'),
      headers: ApiConfig.headers,
    );

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }

    final data = json.decode(response.body);
    if (data['success'] == true && data['data'] is List) {
      return List<Map<String, dynamic>>.from(data['data']);
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> _fetchPurposes(int businessId) async {
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/ops/purposes?business_id=$businessId'),
      headers: ApiConfig.headers,
    );

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }

    final data = json.decode(response.body);
    if (data['success'] == true && data['data'] is List) {
      return List<Map<String, dynamic>>.from(data['data']);
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> _fetchEmployeeTags(int businessId) async {
    final response = await http.get(
      Uri.parse(
        '${ApiConfig.baseUrl}/ops/employee-tags?business_id=$businessId',
      ),
      headers: ApiConfig.headers,
    );

    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }

    final data = json.decode(response.body);
    if (data['success'] == true && data['data'] is List) {
      return List<Map<String, dynamic>>.from(data['data']);
    }
    return [];
  }

  Future<bool> upsertEmployeeTags(
    int businessId,
    int employeeId, {
    int? areaId,
    int? purposeId,
  }) async {
    try {
      final body = <String, String>{
        'business_id': businessId.toString(),
        'employee_id': employeeId.toString(),
      };
      if (areaId != null) body['area_id'] = areaId.toString();
      if (purposeId != null) body['purpose_id'] = purposeId.toString();

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/ops/employee-tags'),
        headers: ApiConfig.headers,
        body: body,
      );

      if (response.statusCode != 200) return false;
      final data = json.decode(response.body);
      if (data['success'] == true) {
        await fetchEmployeeTags(businessId);
        return true;
      }
      return false;
    } catch (e) {
      _error = 'Error guardando etiquetas: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> createArea(int businessId, String name) async {
    try {
      final cleaned = name.trim();
      if (cleaned.isEmpty) return false;

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/ops/areas'),
        headers: ApiConfig.headers,
        body: {'business_id': businessId.toString(), 'name': cleaned},
      );

      if (response.statusCode != 200) return false;
      final data = json.decode(response.body);
      if (data['success'] == true) {
        await fetchAll(businessId);
        return true;
      }
      return false;
    } catch (e) {
      _error = 'Error creando área: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteArea(int businessId, int areaId) async {
    try {
      final response = await http.delete(
        Uri.parse(
          '${ApiConfig.baseUrl}/ops/areas/$areaId?business_id=$businessId',
        ),
        headers: ApiConfig.headers,
      );

      if (response.statusCode != 200) return false;
      final data = json.decode(response.body);
      if (data['success'] == true) {
        await fetchAll(businessId);
        return true;
      }
      return false;
    } catch (e) {
      _error = 'Error eliminando área: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> createPurpose(int businessId, String name) async {
    try {
      final cleaned = name.trim();
      if (cleaned.isEmpty) return false;

      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/ops/purposes'),
        headers: ApiConfig.headers,
        body: {'business_id': businessId.toString(), 'name': cleaned},
      );

      if (response.statusCode != 200) return false;
      final data = json.decode(response.body);
      if (data['success'] == true) {
        await fetchAll(businessId);
        return true;
      }
      return false;
    } catch (e) {
      _error = 'Error creando propósito: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> deletePurpose(int businessId, int purposeId) async {
    try {
      final response = await http.delete(
        Uri.parse(
          '${ApiConfig.baseUrl}/ops/purposes/$purposeId?business_id=$businessId',
        ),
        headers: ApiConfig.headers,
      );

      if (response.statusCode != 200) return false;
      final data = json.decode(response.body);
      if (data['success'] == true) {
        await fetchAll(businessId);
        return true;
      }
      return false;
    } catch (e) {
      _error = 'Error eliminando propósito: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateArea(int businessId, int areaId, String name) async {
    try {
      final cleaned = name.trim();
      if (cleaned.isEmpty) return false;

      final response = await http.patch(
        Uri.parse('${ApiConfig.baseUrl}/ops/areas/$areaId'),
        headers: ApiConfig.headers,
        body: {'business_id': businessId.toString(), 'name': cleaned},
      );

      if (response.statusCode != 200) return false;
      final data = json.decode(response.body);
      if (data['success'] == true) {
        await fetchAll(businessId);
        return true;
      }
      return false;
    } catch (e) {
      _error = 'Error actualizando área: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> updatePurpose(int businessId, int purposeId, String name) async {
    try {
      final cleaned = name.trim();
      if (cleaned.isEmpty) return false;

      final response = await http.patch(
        Uri.parse('${ApiConfig.baseUrl}/ops/purposes/$purposeId'),
        headers: ApiConfig.headers,
        body: {'business_id': businessId.toString(), 'name': cleaned},
      );

      if (response.statusCode != 200) return false;
      final data = json.decode(response.body);
      if (data['success'] == true) {
        await fetchAll(businessId);
        return true;
      }
      return false;
    } catch (e) {
      _error = 'Error actualizando propósito: $e';
      notifyListeners();
      return false;
    }
  }
}
