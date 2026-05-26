import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/team_model.dart';
import '../../../../core/config/api_config.dart';

class TeamsProvider with ChangeNotifier {
  List<Team> _teams = [];
  bool _isLoading = false;
  String? _error;
  bool _disposed = false;
  int? _lastBusinessId;

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<Team> get teams => _teams;
  bool get isLoading => _isLoading;
  String? get error => _error;

  SupabaseClient get _db => Supabase.instance.client;

  Map<String, String> get _headers {
    final token = _db.auth.currentSession?.accessToken;
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Future<void> fetchTeams(int businessId) async {
    _lastBusinessId = businessId;
    _isLoading = true;
    _error = null;
    _safeNotify();

    try {
      final res = await _db
          .from('teams')
          .select('*, team_members(*, employees(id, name, image, role))')
          .eq('business_id', businessId)
          .order('created_at');

      _teams = (res as List)
          .map((t) => Team.fromJson(t as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _error = 'Error al cargar grupos: $e';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  // Alias
  Future<void> loadTeams(int businessId) => fetchTeams(businessId);

  Future<bool> createTeam(
    int businessId,
    String name,
    String? description,
  ) async {
    _lastBusinessId = businessId;
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/teams'),
        headers: _headers,
        body: jsonEncode({
          'business_id': businessId,
          'name': name,
          if (description != null && description.isNotEmpty)
            'description': description,
        }),
      );

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['success'] == true) {
        await fetchTeams(businessId);
        return true;
      } else {
        _error = body['error']?.toString() ?? 'Error al crear grupo';
        _safeNotify();
        return false;
      }
    } catch (e) {
      _error = 'Error al crear grupo: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> updateTeam(int teamId, String name, String? description) async {
    try {
      final response = await http.put(
        Uri.parse('${ApiConfig.baseUrl}/teams/$teamId'),
        headers: _headers,
        body: jsonEncode({
          if (name.isNotEmpty) 'name': name,
          'description': description,
        }),
      );

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['success'] == true) {
        if (_lastBusinessId != null) await fetchTeams(_lastBusinessId!);
        return true;
      } else {
        _error = body['error']?.toString() ?? 'Error al actualizar grupo';
        _safeNotify();
        return false;
      }
    } catch (e) {
      _error = 'Error al actualizar grupo: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> deleteTeam(int teamId) async {
    try {
      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/teams/$teamId'),
        headers: _headers,
      );

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['success'] == true) {
        _teams.removeWhere((t) => t.id == teamId);
        _safeNotify();
        return true;
      } else {
        _error = body['error']?.toString() ?? 'Error al eliminar grupo';
        _safeNotify();
        return false;
      }
    } catch (e) {
      _error = 'Error al eliminar grupo: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> addMember(int teamId, int employeeId, String role) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/teams/$teamId/members'),
        headers: _headers,
        body: jsonEncode({
          'employee_id': employeeId,
          'role': role,
        }),
      );

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['success'] == true) {
        // Refresh this team
        final res = await _db
            .from('teams')
            .select('*, team_members(*, employees(id, name, image, role))')
            .eq('id', teamId)
            .single();
        final index = _teams.indexWhere((t) => t.id == teamId);
        if (index != -1) {
          _teams[index] = Team.fromJson(res);
          _safeNotify();
        }
        return true;
      } else {
        _error = body['error']?.toString() ?? 'Error al agregar miembro';
        _safeNotify();
        return false;
      }
    } catch (e) {
      _error = 'Error al agregar miembro: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> removeMember(int teamId, int employeeId) async {
    try {
      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/teams/$teamId/members/$employeeId'),
        headers: _headers,
      );

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['success'] == true) {
        final index = _teams.indexWhere((t) => t.id == teamId);
        if (index != -1) {
          _teams[index].members.removeWhere((m) => m.employeeId == employeeId);
          _safeNotify();
        }
        return true;
      } else {
        _error = body['error']?.toString() ?? 'Error al remover miembro';
        _safeNotify();
        return false;
      }
    } catch (e) {
      _error = 'Error al remover miembro: $e';
      _safeNotify();
      return false;
    }
  }

  Team? getTeamById(int teamId) {
    try {
      return _teams.firstWhere((team) => team.id == teamId);
    } catch (e) {
      return null;
    }
  }
}
