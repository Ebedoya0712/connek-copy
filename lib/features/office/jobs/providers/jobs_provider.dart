import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/network/api_client.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import '../models/job_model.dart';

class JobsNotifier extends AutoDisposeAsyncNotifier<List<Job>> {
  RealtimeChannel? _channel;

  /// Resuelve el businessId tanto en modo dueño como en modo empleado.
  /// `activeBusinessProvider` devuelve null cuando estamos en modo staff,
  /// así que caemos a `accountsProvider.businessId` que sí está poblado
  /// con el business al que el empleado pertenece.
  int? _resolveBusinessId() {
    final fromActive = ref.watch(activeBusinessProvider)?.id;
    if (fromActive != null) return fromActive;
    return ref.watch(accountsProvider).valueOrNull?.businessId;
  }

  @override
  Future<List<Job>> build() async {
    final businessId = _resolveBusinessId();
    if (businessId == null) return [];

    // Subscribe to Supabase WebSockets for brutal real-time reactivity
    _channel ??= Supabase.instance.client.channel('public:tasks:business_$businessId')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'tasks',
        callback: (payload) {
          ref.invalidateSelf();
        }
      ).subscribe();

    ref.onDispose(() {
      _channel?.unsubscribe();
    });

    return _fetch();
  }

  Future<List<Job>> _fetch() async {
    final businessId = _resolveBusinessId();
    if (businessId == null) {
      // Sin business activo todavía no hay nada que pedir. Devolvemos
      // vacío y el widget volverá a fetch cuando accountsProvider
      // resuelva (lo `watch`-eamos arriba en build()).
      return [];
    }

    final api = ref.read(apiClientProvider);
    final res = await api.get(
      '/tasks',
      queryParameters: {'business_id': businessId.toString()},
    );

    // Antes: cualquier respuesta sin success=true se traducía a [],
    // así que el usuario veía 'No jobs yet' tanto cuando la lista
    // estaba realmente vacía COMO cuando el backend devolvía error
    // de auth/permisos. Eso es indistinguible para debug. Ahora
    // propagamos el error: la pantalla tiene .when(error: ...) que
    // muestra el detalle.
    if (res == null) {
      throw Exception('Sin respuesta del servidor.');
    }
    if (res['success'] != true) {
      throw Exception(
        res['error']?.toString() ?? 'No se pudieron cargar los trabajos.',
      );
    }

    final data = res['data'];
    if (data is! List) return [];

    return data.whereType<Map<String, dynamic>>().map(Job.fromApiJson).toList();
  }

  void addJob(Job job) {
    state.whenData((jobs) {
      state = AsyncData([job, ...jobs]);
    });
  }

  Future<bool> deleteJob(String id) async {
    final api = ref.read(apiClientProvider);
    try {
      await api.delete('/tasks/$id');
    } catch (_) {
      return false;
    }
    state.whenData((jobs) {
      state = AsyncData(jobs.where((j) => j.id != id).toList());
    });
    return true;
  }

  void updateStatus(String id, JobStatus status) {
    state.whenData((jobs) {
      state = AsyncData([
        for (final j in jobs)
          if (j.id == id) j.copyWith(status: status) else j,
      ]);
    });
  }

  void assignEmployee(String id, String? employeeName) {
    state.whenData((jobs) {
      state = AsyncData([
        for (final j in jobs)
          if (j.id == id) j.copyWith(assignedEmployeeName: employeeName) else j,
      ]);
    });
  }

  Future<bool> updateJob(
    String id, {
    required String title,
    required String description,
    DateTime? dueDate,
    int? staffId,
    String? staffName,
  }) async {
    final taskId = int.tryParse(id);
    if (taskId == null) return false;

    final api = ref.read(apiClientProvider);
    final fields = <String, dynamic>{
      'title': title,
      'description': description,
    };
    if (dueDate != null) {
      fields['due_date'] = dueDate.toIso8601String().split('T').first;
    }
    // NOTA: el endpoint PUT /tasks/{id} no acepta `staff_id`. Las
    // asignaciones viven en `task_assignments` y se manejan vía POST
    // /tasks/{id}/assign. Si vino un staffId, hacemos esa llamada
    // separada después del PUT.

    try {
      await api.putForm('/tasks/$taskId', fields: fields);
      if (staffId != null) {
        final clientId = ref.read(clientIdProvider);
        await api.postForm(
          '/tasks/$taskId/assign',
          fields: {
            'employee_id': staffId.toString(),
            if (clientId != null) 'assigned_by': clientId.toString(),
          },
        );
      }
    } catch (_) {
      return false;
    }

    state.whenData((jobs) {
      state = AsyncData([
        for (final j in jobs)
          if (j.id == id)
            j.copyWith(
              name: title,
              description: description,
              dueDate: dueDate ?? j.dueDate,
              assignedEmployeeName: staffName ?? j.assignedEmployeeName,
            )
          else
            j,
      ]);
    });
    return true;
  }
}

final jobsProvider = AsyncNotifierProvider.autoDispose<JobsNotifier, List<Job>>(
  JobsNotifier.new,
);
