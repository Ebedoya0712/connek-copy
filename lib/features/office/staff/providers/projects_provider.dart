import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../../../core/config/api_config.dart';
import '../../../../core/services/realtime_provider_mixin.dart';
import '../models/project_model.dart';

class ProjectsProvider extends ChangeNotifier with RealtimeProviderMixin {
  List<ProjectModel> projects = [];
  bool isLoading = false;
  String? error;
  bool _isDisposed = false;

  final String _base = ApiConfig.baseUrl;

  ProjectsProvider() {
    attachRealtime();
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  // ── Realtime ───────────────────────────────────────────────────────────────

  @override
  bool wantsRealtimeEvent(String type) => type.startsWith('project_');

  @override
  void onRealtimeEvent(String type, Map<String, dynamic> data) {
    switch (type) {
      case 'project_created':
        try {
          final project = ProjectModel.fromJson(data);
          if (!projects.any((p) => p.id == project.id)) {
            projects.insert(0, project);
            _safeNotify();
          }
        } catch (_) {}
        break;
      case 'project_updated':
        try {
          final project = ProjectModel.fromJson(data);
          final idx = projects.indexWhere((p) => p.id == project.id);
          if (idx >= 0) {
            projects[idx] = project;
            _safeNotify();
          }
        } catch (_) {}
        break;
      case 'project_deleted':
        final id = (data['id'] as num?)?.toInt();
        if (id != null) {
          projects.removeWhere((p) => p.id == id);
          _safeNotify();
        }
        break;
    }
  }

  Future<void> loadProjects(int businessId) async {
    isLoading = true;
    error = null;
    _safeNotify();
    try {
      final res = await http.get(
        Uri.parse('$_base/projects?business_id=$businessId'),
      );
      final body = jsonDecode(res.body);
      if (body['success'] == true) {
        projects = (body['data'] as List)
            .map((e) => ProjectModel.fromJson(e as Map<String, dynamic>))
            .toList();
      } else {
        error = body['error']?.toString();
      }
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      _safeNotify();
    }
  }

  Future<ProjectModel?> createProject(Map<String, dynamic> data) async {
    error = null;
    _safeNotify();
    try {
      final res = await http.post(
        Uri.parse('$_base/projects'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(data),
      );
      final body = jsonDecode(res.body);
      if (body['success'] == true && body['data'] != null) {
        final project = ProjectModel.fromJson(body['data'] as Map<String, dynamic>);
        projects.insert(0, project);
        _safeNotify();
        return project;
      }
      error = body['error']?.toString() ??
          'No se pudo crear el proyecto (HTTP ${res.statusCode})';
      _safeNotify();
    } catch (e) {
      error = 'Error al crear proyecto: $e';
      _safeNotify();
    }
    return null;
  }

  Future<bool> updateProject(int id, Map<String, dynamic> data) async {
    error = null;
    _safeNotify();
    try {
      final res = await http.put(
        Uri.parse('$_base/projects/$id'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(data),
      );
      final body = jsonDecode(res.body);
      if (body['success'] == true) {
        final idx = projects.indexWhere((p) => p.id == id);
        if (idx >= 0 && body['data'] != null) {
          projects[idx] = ProjectModel.fromJson(body['data'] as Map<String, dynamic>);
          _safeNotify();
        }
        return true;
      }
      error = body['error']?.toString() ??
          'No se pudo actualizar el proyecto (HTTP ${res.statusCode})';
      _safeNotify();
    } catch (e) {
      error = 'Error al actualizar proyecto: $e';
      _safeNotify();
    }
    return false;
  }

  Future<bool> deleteProject(int id) async {
    error = null;
    _safeNotify();
    try {
      final res = await http.delete(Uri.parse('$_base/projects/$id'));
      final body = jsonDecode(res.body);
      if (body['success'] == true) {
        projects.removeWhere((p) => p.id == id);
        _safeNotify();
        return true;
      }
      error = body['error']?.toString() ??
          'No se pudo eliminar el proyecto (HTTP ${res.statusCode})';
      _safeNotify();
    } catch (e) {
      error = 'Error al eliminar proyecto: $e';
      _safeNotify();
    }
    return false;
  }

  Future<List<Map<String, dynamic>>> loadProjectTasks(int projectId,
      {String? status}) async {
    error = null;
    try {
      var url = '$_base/projects/$projectId/tasks';
      if (status != null) url += '?status=$status';
      final res = await http.get(Uri.parse(url));
      final body = jsonDecode(res.body);
      if (body['success'] == true) {
        return List<Map<String, dynamic>>.from(body['data'] as List);
      }
      error = body['error']?.toString() ??
          'No se pudo cargar tareas del proyecto (HTTP ${res.statusCode})';
      _safeNotify();
    } catch (e) {
      error = 'Error al cargar tareas del proyecto: $e';
      _safeNotify();
    }
    return [];
  }

  Future<List<ProjectColumnModel>> loadColumns(int projectId) async {
    error = null;
    try {
      final res = await http.get(
          Uri.parse('$_base/projects/$projectId/columns'));
      final body = jsonDecode(res.body);
      if (body['success'] == true) {
        return (body['data'] as List)
            .map((e) => ProjectColumnModel.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      error = body['error']?.toString() ??
          'No se pudieron cargar columnas (HTTP ${res.statusCode})';
      _safeNotify();
    } catch (e) {
      error = 'Error al cargar columnas del proyecto: $e';
      _safeNotify();
    }
    return [];
  }

  Future<ProjectColumnModel?> createColumn(
      int projectId, Map<String, dynamic> data) async {
    error = null;
    try {
      final res = await http.post(
        Uri.parse('$_base/projects/$projectId/columns'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(data),
      );
      final body = jsonDecode(res.body);
      if (body['success'] == true && body['data'] != null) {
        return ProjectColumnModel.fromJson(
            body['data'] as Map<String, dynamic>);
      }
      error = body['error']?.toString() ??
          'No se pudo crear la columna (HTTP ${res.statusCode})';
      _safeNotify();
    } catch (e) {
      error = 'Error al crear columna: $e';
      _safeNotify();
    }
    return null;
  }

  Future<bool> updateColumn(
      int projectId, int colId, Map<String, dynamic> data) async {
    error = null;
    try {
      final res = await http.put(
        Uri.parse('$_base/projects/$projectId/columns/$colId'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(data),
      );
      final body = jsonDecode(res.body);
      if (body['success'] != true) {
        error = body['error']?.toString() ??
            'No se pudo actualizar la columna (HTTP ${res.statusCode})';
        _safeNotify();
      }
      return body['success'] == true;
    } catch (e) {
      error = 'Error al actualizar columna: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> createProjectTask(
      int projectId, Map<String, dynamic> data) async {
    error = null;
    try {
      final res = await http.post(
        Uri.parse('$_base/projects/$projectId/tasks'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(data),
      );
      final body = jsonDecode(res.body);
      if (body['success'] != true) {
        error = body['error']?.toString() ??
            'No se pudo crear la tarea (HTTP ${res.statusCode})';
        _safeNotify();
      }
      return body['success'] == true;
    } catch (e) {
      error = 'Error al crear tarea del proyecto: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> deleteColumn(int projectId, int colId) async {
    error = null;
    try {
      final res = await http
          .delete(Uri.parse('$_base/projects/$projectId/columns/$colId'));
      final body = jsonDecode(res.body);
      if (body['success'] != true) {
        error = body['error']?.toString() ??
            'No se pudo eliminar la columna (HTTP ${res.statusCode})';
        _safeNotify();
      }
      return body['success'] == true;
    } catch (e) {
      error = 'Error al eliminar columna: $e';
      _safeNotify();
      return false;
    }
  }
}
