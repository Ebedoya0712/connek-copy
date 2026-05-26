import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/task_model.dart';
import 'package:connek_frontend/core/network/websocket_client.dart';

/// Singleton del cliente max-v-sockets para que providers no-Riverpod puedan
/// suscribirse sin pasar por ProviderRef.
MaxVSocketsClient? _sharedSocketsClient;
MaxVSocketsClient get _sockets =>
    _sharedSocketsClient ??= MaxVSocketsClient();

class TasksProvider with ChangeNotifier {
  List<Task> _tasks = [];
  bool _isLoading = false;
  String? _error;
  bool _disposed = false;
  int? _watchedBusinessId;
  int? _watchedEmployeeId;
  StreamSubscription<Map<String, dynamic>>? _socketSub;
  StreamSubscription<bool>? _connStateSub;
  RealtimeChannel? _supabaseChannel;

  TasksProvider() {
    _attachSocketListener();
    _attachConnectionListener();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _socketSub?.cancel();
    _socketSub = null;
    _connStateSub?.cancel();
    _connStateSub = null;
    _supabaseChannel?.unsubscribe();
    _supabaseChannel = null;
    super.dispose();
  }

  // ── Real-time integration ──────────────────────────────────────────────────

  void _attachSocketListener() {
    _socketSub?.cancel();
    _socketSub = _sockets.messageStream.listen(_onSocketMessage, onError: (e) {
      debugPrint('🎯 TasksProvider: socket error: $e');
    });
  }

  /// Re-pulls tasks from Supabase when the socket reconnects. Any task_*
  /// events that fired while the socket was down (Doze, network drop, app
  /// backgrounded) never reached us, so the local list is stale until we
  /// re-fetch.
  void _attachConnectionListener() {
    _connStateSub?.cancel();
    _connStateSub = _sockets.connectionStateStream.listen((connected) {
      if (!connected || _disposed) return;
      if (_watchedEmployeeId != null) {
        debugPrint('🎯 TasksProvider: socket reconnected — '
            're-syncing employee ${_watchedEmployeeId!}');
        fetchEmployeeTasks(_watchedEmployeeId!);
      } else if (_watchedBusinessId != null) {
        debugPrint('🎯 TasksProvider: socket reconnected — '
            're-syncing business ${_watchedBusinessId!}');
        fetchTasks(_watchedBusinessId!);
      }
    });
  }

  void _onSocketMessage(Map<String, dynamic> msg) {
    final type = msg['type']?.toString();
    if (type == null || !type.startsWith('task_')) return;

    final data = msg['data'];
    final dataMap = data is Map<String, dynamic>
        ? data
        : (data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{});

    // Filtrar por business / employee actualmente observado
    final taskBizId = (dataMap['business_id'] as num?)?.toInt();
    if (_watchedBusinessId != null &&
        taskBizId != null &&
        taskBizId != _watchedBusinessId) {
      return;
    }

    debugPrint('🎯 TasksProvider: $type for task ${dataMap['id']}');

    switch (type) {
      case 'task_created':
        _applyCreated(dataMap);
        break;
      case 'task_updated':
      case 'task_status_changed':
      case 'task_assigned':
      case 'task_unassigned':
        _applyUpdated(dataMap);
        break;
      case 'task_deleted':
        _applyDeleted(dataMap);
        break;
    }
  }

  void _applyCreated(Map<String, dynamic> data) {
    try {
      final task = Task.fromJson(data);
      if (!_tasks.any((t) => t.id == task.id)) {
        _tasks.insert(0, task);
        _safeNotify();
      }
    } catch (e) {
      debugPrint('TasksProvider _applyCreated parse error: $e');
    }
  }

  void _applyUpdated(Map<String, dynamic> data) {
    try {
      final task = Task.fromJson(data);
      final idx = _tasks.indexWhere((t) => t.id == task.id);
      if (idx != -1) {
        _tasks[idx] = task;
      } else {
        _tasks.insert(0, task);
      }
      _safeNotify();
    } catch (e) {
      debugPrint('TasksProvider _applyUpdated parse error: $e');
    }
  }

  void _applyDeleted(Map<String, dynamic> data) {
    final id = (data['id'] as num?)?.toInt();
    if (id == null) return;
    _tasks.removeWhere((t) => t.id == id);
    _safeNotify();
  }

  /// Fallback con Supabase Realtime si el backend aún no emite los eventos.
  /// Coexiste con el listener de max-v-sockets sin duplicar updates porque
  /// `_apply*` métodos son idempotentes (chequean por id).
  void _attachSupabaseFallback(int businessId) {
    _supabaseChannel?.unsubscribe();
    _supabaseChannel = _db
        .channel('public:tasks:business_$businessId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'tasks',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'business_id',
            value: businessId,
          ),
          callback: (payload) {
            // Solo actuamos si el sockets client NO está conectado (true real-time)
            if (_sockets.isConnected) return;
            // Re-fetch para mantener consistencia (fallback degradado)
            fetchTasks(businessId);
          },
        )
        .subscribe();
  }

  List<Task> get tasks => _tasks;
  bool get isLoading => _isLoading;
  String? get error => _error;

  SupabaseClient get _db => Supabase.instance.client;

  Future<int?> _getCurrentClientId() async {
    final user = _db.auth.currentUser;
    if (user == null) return null;
    final res = await _db
        .from('client')
        .select('id')
        .eq('user_id', user.id)
        .maybeSingle();
    return (res?['id'] as num?)?.toInt();
  }

  Future<int?> _resolveBusinessOwnerClientId(int businessId) async {
    try {
      final row = await _db
          .from('business')
          .select('owner_user, client_id')
          .eq('id', businessId)
          .maybeSingle();
      // Try client_id first, then resolve owner_user -> client
      final clientId = (row?['client_id'] as num?)?.toInt();
      if (clientId != null && clientId > 0) return clientId;
      final ownerUser = row?['owner_user']?.toString();
      if (ownerUser != null && ownerUser.isNotEmpty) {
        final c = await _db
            .from('client')
            .select('id')
            .eq('user_id', ownerUser)
            .maybeSingle();
        return (c?['id'] as num?)?.toInt();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<int?> _resolveEmployeeClientId(int employeeId) async {
    try {
      final emp = await _db
          .from('employees')
          .select('auth_user_id')
          .eq('id', employeeId)
          .maybeSingle();

      final authUserId = emp?['auth_user_id']?.toString();
      if (authUserId != null && authUserId.isNotEmpty) {
        final c = await _db
            .from('client')
            .select('id')
            .eq('user_id', authUserId)
            .maybeSingle();
        final id = (c?['id'] as num?)?.toInt();
        if (id != null) return id;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _ensureTaskAccessConversation(int taskId, int employeeId) async {
    try {
      final task = await _db
          .from('tasks')
          .select('id, title, business_id, created_by')
          .eq('id', taskId)
          .maybeSingle();
      if (task == null) return;

      final businessId = (task['business_id'] as num?)?.toInt();
      if (businessId == null) return;

      final ownerClientId = await _resolveBusinessOwnerClientId(businessId);
      final employeeClientId = await _resolveEmployeeClientId(employeeId);
      final creatorClientId = (task['created_by'] as num?)?.toInt();
      final actorClientId = await _getCurrentClientId();

      if (employeeClientId == null) return;

      final members = <int>{
        if (creatorClientId != null) creatorClientId,
        if (ownerClientId != null) ownerClientId,
        employeeClientId,
        if (actorClientId != null) actorClientId,
      };

      if (members.length < 2) return;

      final activeThread = 'task:$taskId:employee:$employeeId';

      final existing = await _db
          .from('conversations')
          .select('id')
          .eq('is_group', true)
          .eq('active_thread', activeThread)
          .maybeSingle();

      int convId;
      if (existing != null) {
        convId = (existing['id'] as num).toInt();
      } else {
        final creatorSlot =
          actorClientId ?? ownerClientId ?? creatorClientId ?? employeeClientId;

        final title = (task['title']?.toString().trim().isNotEmpty == true)
            ? task['title'].toString().trim()
            : 'Tarea #$taskId';

        Map<String, dynamic>? conv;
        try {
          conv = await _db
              .from('conversations')
              .insert({
                'client1': creatorSlot,
                'client2': creatorSlot,
                'client1_business': false,
                'client2_business': false,
                'is_group': true,
                'group_name': 'Tarea: $title',
                'archived': false,
                'active_thread': activeThread,
                'bot_active': false,
              })
              .select('id')
              .single();
        } catch (_) {
          // Fallback for old schemas without active_thread/is_group columns.
          conv = await _db
              .from('conversations')
              .insert({
                'client1': creatorSlot,
                'client2': creatorSlot,
                'client1_business': false,
                'client2_business': false,
                'group_name': 'Tarea: $title',
                'archived': false,
                'bot_active': false,
              })
              .select('id')
              .single();
        }
        convId = (conv['id'] as num).toInt();
      }

      final rows = members
          .map(
            (cid) => {
              'conversation_id': convId,
              'client_id': cid,
              'is_admin': cid == (ownerClientId ?? actorClientId),
            },
          )
          .toList();

      // Idempotent upsert so repeated task re-assignment does not fail.
      await _db.from('group_members').upsert(rows, onConflict: 'conversation_id,client_id');
    } catch (e) {
      debugPrint('TasksProvider: failed to ensure task access conversation: $e');
    }
  }

  Future<void> _archiveTaskAccessConversations(int taskId) async {
    try {
      await _db
          .from('conversations')
          .update({'archived': true})
          .eq('is_group', true)
          .ilike('active_thread', 'task:$taskId:%');
    } catch (_) {
      // Backward-compatible: older schemas may not have active_thread or is_group.
    }
  }

  // Kanban columns
  List<Task> get pendingTasks =>
      _tasks.where((t) => t.status == 'pending').toList();
  List<Task> get inProgressTasks =>
      _tasks.where((t) => t.status == 'in_progress').toList();
  List<Task> get completedTasks =>
      _tasks.where((t) => t.status == 'completed').toList();

  Future<void> fetchTasks(int businessId, {String? status, int? teamId}) async {
    _watchedBusinessId = businessId;
    _attachSupabaseFallback(businessId);

    _isLoading = true;
    _error = null;
    _safeNotify();

    try {
      var query = _db
          .from('tasks')
          .select('*, task_assignments(*, employees(id, name, image))')
          .eq('business_id', businessId);

      if (status != null) {
        query = query.eq('status', status);
      }
      if (teamId != null) {
        query = query.eq('team_id', teamId);
      }

      final res = await query.order('created_at', ascending: false);
      _tasks = (res as List)
          .map((t) => Task.fromJson(t as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _error = 'Error al cargar tareas: $e';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<void> fetchEmployeeTasks(int employeeId, {String? status}) async {
    _watchedEmployeeId = employeeId;
    _isLoading = true;
    _error = null;
    _safeNotify();

    try {
      // Get task IDs assigned to this employee
      var assignQuery = _db
          .from('task_assignments')
          .select('task_id')
          .eq('employee_id', employeeId);

      final assignRes = await assignQuery;
      final taskIds =
          (assignRes as List).map((a) => a['task_id'] as int).toList();

      if (taskIds.isEmpty) {
        _tasks = [];
        _isLoading = false;
        _safeNotify();
        return;
      }

      var taskQuery = _db
          .from('tasks')
          .select('*, task_assignments(*, employees(id, name, image))')
          .inFilter('id', taskIds);

      if (status != null) {
        taskQuery = taskQuery.eq('status', status);
      }

      final res = await taskQuery.order('created_at', ascending: false);
      _tasks = (res as List)
          .map((t) => Task.fromJson(t as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _error = 'Error al cargar tareas: $e';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  /// Creates a task and returns the created [Task], or null on failure.
  Future<Task?> createTask({
    required int businessId,
    required String title,
    String? description,
    int? teamId,
    String priority = 'medium',
    double? estimatedHours,
    DateTime? dueDate,
    double? latitude,
    double? longitude,
    String? address,
  }) async {
    try {
      final createdBy = await _getCurrentClientId();
      final res = await _db
          .from('tasks')
          .insert({
            'business_id': businessId,
            'title': title,
            if (description != null && description.isNotEmpty)
              'description': description,
            if (teamId != null) 'team_id': teamId,
            'status': 'pending',
            'priority': priority,
            if (createdBy != null) 'created_by': createdBy,
            if (estimatedHours != null) 'estimated_hours': estimatedHours,
            if (dueDate != null) 'due_date': dueDate.toIso8601String(),
            if (latitude != null) 'latitude': latitude,
            if (longitude != null) 'longitude': longitude,
            if (address != null && address.isNotEmpty) 'address': address,
          })
          .select('*, task_assignments(*, employees(id, name, image))')
          .single();

      final newTask = Task.fromJson(res);
      _tasks.insert(0, newTask);
      _safeNotify();
      return newTask;
    } catch (e) {
      _error = 'Error al crear tarea: $e';
      _safeNotify();
      return null;
    }
  }

  Future<bool> updateTaskStatus(int taskId, String newStatus) async {
    try {
      final update = <String, dynamic>{'status': newStatus};
      if (newStatus == 'completed') {
        update['completed_at'] = DateTime.now().toIso8601String();
      }

      final res = await _db
          .from('tasks')
          .update(update)
          .eq('id', taskId)
          .select('*, task_assignments(*, employees(id, name, image))')
          .single();

      final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
      if (taskIndex != -1) {
        _tasks[taskIndex] = Task.fromJson(res);
        _safeNotify();
      }

      if (newStatus == 'completed') {
        await _archiveTaskAccessConversations(taskId);
      }

      return true;
    } catch (e) {
      _error = 'Error al actualizar tarea: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> assignTask(int taskId, int employeeId) async {
    try {
      try {
        await _db.from('task_assignments').insert({
          'task_id': taskId,
          'employee_id': employeeId,
          'assigned_at': DateTime.now().toIso8601String(),
        });
      } catch (e) {
        // If already assigned, continue as success and refresh local task state.
        final msg = e.toString().toLowerCase();
        final isDuplicate =
            msg.contains('duplicate key') || msg.contains('23505');
        if (!isDuplicate) rethrow;
      }

      // Refresh task
      final res = await _db
          .from('tasks')
          .select('*, task_assignments(*, employees(id, name, image))')
          .eq('id', taskId)
          .single();

      final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
      if (taskIndex != -1) {
        _tasks[taskIndex] = Task.fromJson(res);
        _safeNotify();
      }

      await _ensureTaskAccessConversation(taskId, employeeId);

      return true;
    } catch (e) {
      _error = 'Error al asignar tarea: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> completeTask(int taskId) async {
    return updateTaskStatus(taskId, 'completed');
  }

  Future<bool> updateTask(
    int taskId, {
    String? title,
    String? description,
    bool clearDescription = false,
    String? priority,
    DateTime? dueDate,
    bool clearDueDate = false,
  }) async {
    try {
      final updates = <String, dynamic>{};
      if (title != null) updates['title'] = title;
      if (clearDescription) {
        updates['description'] = null;
      } else if (description != null) {
        updates['description'] = description.isEmpty ? null : description;
      }
      if (priority != null) updates['priority'] = priority;
      if (clearDueDate) {
        updates['due_date'] = null;
      } else if (dueDate != null) {
        updates['due_date'] = dueDate.toIso8601String();
      }
      if (updates.isEmpty) return true;

      final res = await _db
          .from('tasks')
          .update(updates)
          .eq('id', taskId)
          .select('*, task_assignments(*, employees(id, name, image))')
          .single();

      final idx = _tasks.indexWhere((t) => t.id == taskId);
      if (idx != -1) {
        _tasks[idx] = Task.fromJson(res);
        _safeNotify();
      }
      return true;
    } catch (e) {
      _error = 'Error al actualizar tarea: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> removeAssignment(int taskId, int employeeId) async {
    try {
      await _db
          .from('task_assignments')
          .delete()
          .eq('task_id', taskId)
          .eq('employee_id', employeeId);

      final res = await _db
          .from('tasks')
          .select('*, task_assignments(*, employees(id, name, image))')
          .eq('id', taskId)
          .single();

      final idx = _tasks.indexWhere((t) => t.id == taskId);
      if (idx != -1) {
        _tasks[idx] = Task.fromJson(res);
        _safeNotify();
      }
      return true;
    } catch (e) {
      _error = 'Error al remover asignación: $e';
      _safeNotify();
      return false;
    }
  }

  Future<bool> deleteTask(int taskId) async {
    try {
      await _db.from('tasks').delete().eq('id', taskId);
      _tasks.removeWhere((t) => t.id == taskId);
      _safeNotify();
      return true;
    } catch (e) {
      _error = 'Error al eliminar tarea: $e';
      _safeNotify();
      return false;
    }
  }

  Task? getTaskById(int taskId) {
    try {
      return _tasks.firstWhere((task) => task.id == taskId);
    } catch (e) {
      return null;
    }
  }
}
