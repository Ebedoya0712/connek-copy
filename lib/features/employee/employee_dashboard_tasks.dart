import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/network/websocket_client.dart';
import '../office/jobs/create_job_sheet.dart';
import '../office/staff/models/task_model.dart';
import '../office/staff/widgets/employee_task_detail_sheet.dart';
import 'providers/employee_session_provider.dart';
import 'widgets/employee_activity_feed.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ── Colors ───────────────────────────────────────────────────────────────────
const _purple = CkColors.secondary600;
const _indigo = CkColors.primary600;
const _green = CkColors.success500;
const _amber = CkColors.warning500;
const _red = CkColors.error500;
const _blue = CkColors.info500;

// ── Provider (Riverpod, not ChangeNotifier) ──────────────────────────────────

/// Params: (staffId, businessId)
final _employeeTasksProvider = FutureProvider.autoDispose.family<List<Task>, ({int staffId, int businessId})>((ref, params) async {
  final db = Supabase.instance.client;
  final businessId = params.businessId;
  final user = Supabase.instance.client.auth.currentUser;

  debugPrint('📋 Fetching tasks: businessId=$businessId user=${user?.id}');

  try {
    // 1. Find my employee IDs in this business (via auth_user_id or email)
    List<int> myEmployeeIds = [];
    try {
      if (user != null) {
        final byAuth = await db
            .from('employees')
            .select('id')
            .eq('business_id', businessId)
            .eq('auth_user_id', user.id);
        for (final row in (byAuth as List)) {
          myEmployeeIds.add((row['id'] as num).toInt());
        }
      }
      if (myEmployeeIds.isEmpty && user?.email != null) {
        final byEmail = await db
            .from('employees')
            .select('id')
            .eq('business_id', businessId)
            .eq('email', user!.email!);
        for (final row in (byEmail as List)) {
          myEmployeeIds.add((row['id'] as num).toInt());
        }
      }
    } catch (e) {
      debugPrint('📋 Employee lookup error: $e');
    }

    debugPrint('📋 My employee IDs: $myEmployeeIds');

    // Resolver mi client_id para detectar tareas que YO creé (las que
    // tienen `created_by = miClientId`). Antes el provider solo veía
    // las tareas asignadas a mí, así que cuando un empleado creaba una
    // tarea y NO se auto-asignaba (o se la asignaba a otro), la tarea
    // desaparecía de su vista.
    int? myClientId;
    try {
      if (user != null) {
        final clientRow = await db
            .from('client')
            .select('id')
            .eq('user_id', user.id)
            .limit(1)
            .maybeSingle();
        myClientId = clientRow != null ? (clientRow['id'] as num).toInt() : null;
      }
    } catch (e) {
      debugPrint('📋 client lookup error: $e');
    }
    debugPrint('📋 My client ID: $myClientId');

    // Set para deduplicar tareas que aparecen por ambos motivos (asignadas
    // a mí Y creadas por mí).
    final taskIds = <int>{};
    final List<Map<String, dynamic>> rawRows = [];

    // 2a. IDs de tareas asignadas a mí vía task_assignments
    if (myEmployeeIds.isNotEmpty) {
      try {
        final assignRes = await db
            .from('task_assignments')
            .select('task_id')
            .inFilter('employee_id', myEmployeeIds);
        for (final a in (assignRes as List)) {
          final id = (a['task_id'] as num?)?.toInt();
          if (id != null) taskIds.add(id);
        }
        debugPrint('📋 Assigned task IDs: $taskIds');
      } catch (e) {
        debugPrint('📋 task_assignments query error: $e');
      }
    }

    // 2b. IDs de tareas que YO creé (created_by = miClientId)
    if (myClientId != null) {
      try {
        final createdRes = await db
            .from('tasks')
            .select('id')
            .eq('business_id', businessId)
            .eq('created_by', myClientId);
        for (final t in (createdRes as List)) {
          final id = (t['id'] as num?)?.toInt();
          if (id != null) taskIds.add(id);
        }
        debugPrint('📋 Total task IDs (assigned+created): $taskIds');
      } catch (e) {
        debugPrint('📋 created_by query error: $e');
      }
    }

    // 2c. Cargar las filas reales de las tareas (asignadas o creadas)
    if (taskIds.isNotEmpty) {
      try {
        final res = await db
            .from('tasks')
            .select('*')
            .inFilter('id', taskIds.toList())
            .order('created_at', ascending: false);
        rawRows.addAll((res as List).cast<Map<String, dynamic>>());
      } catch (e) {
        debugPrint('📋 task fetch error: $e');
      }
    }

    List<Task> tasks = rawRows.map((t) {
      try {
        return Task.fromJson(t);
      } catch (e) {
        debugPrint('📋 Parse error: $e');
        return null;
      }
    }).whereType<Task>().toList();

    // 3. Fallback: si no se encontró NADA (ni asignadas ni creadas),
    // mostrar todas las del business para no dejar al empleado con la
    // pantalla en blanco. Esto solo aplica cuando el empleado aún no
    // tiene relación con ninguna tarea.
    if (tasks.isEmpty) {
      try {
        final res = await db
            .from('tasks')
            .select('*')
            .eq('business_id', businessId)
            .order('created_at', ascending: false);
        debugPrint('📋 All business tasks (fallback): ${(res as List).length}');
        tasks = (res as List).map((t) {
          try { return Task.fromJson(t as Map<String, dynamic>); }
          catch (_) { return null; }
        }).whereType<Task>().toList();
      } catch (e) {
        debugPrint('📋 business tasks query error: $e');
      }
    }

    debugPrint('📋 Total tasks found: ${tasks.length}');
    return tasks;
  } catch (e) {
    debugPrint('📋 Error fetching employee tasks: $e');
    return [];
  }
});

/// Employee Tasks tab
class EmployeeDashboardTasks extends ConsumerStatefulWidget {
  const EmployeeDashboardTasks({super.key});

  @override
  ConsumerState<EmployeeDashboardTasks> createState() => _EmployeeDashboardTasksState();
}

class _EmployeeDashboardTasksState extends ConsumerState<EmployeeDashboardTasks>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TabController _tabController;
  int _selectedFilter = 1;
  StreamSubscription<bool>? _connStateSub;
  StreamSubscription<Map<String, dynamic>>? _socketMsgSub;
  ({int staffId, int businessId})? _lastParams;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: 1);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() => _selectedFilter = _tabController.index);
      }
    });
    WidgetsBinding.instance.addObserver(this);
    // Re-pull tasks every time the socket reconnects — events that fired
    // while we were offline never reached us. Also react to live task_*
    // events so a coworker's create/update/delete shows up immediately on
    // this employee's screen without a manual pull-to-refresh.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final sockets = ref.read(maxVSocketsProvider);
      _connStateSub = sockets.connectionStateStream.listen((connected) {
        if (connected) _invalidateTasks();
      });
      _socketMsgSub = sockets.messageStream.listen((msg) {
        final type = msg['type']?.toString();
        if (type != null && type.startsWith('task_')) _invalidateTasks();
      });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connStateSub?.cancel();
    _socketMsgSub?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _invalidateTasks();
  }

  void _invalidateTasks() {
    final p = _lastParams;
    if (p == null || !mounted) return;
    ref.invalidate(_employeeTasksProvider(p));
  }

  // Abre EL MISMO `CreateJobSheet` que usa el dueño desde el módulo
  // office/jobs. Pre-asigna al empleado actual. Tras cerrar, invalida el
  // provider local para que la lista se refresque al instante.
  Future<void> _showCreateTask(
    BuildContext context,
    EmployeeSession session,
  ) async {
    // ─── Validación de permiso ──────────────────────────────────────
    // Soy empleado de ESTE business si:
    //   1. El EmployeeSession está cargado (employeeId y businessId
    //      válidos) — esto ya lo garantiza el provider, pero hacemos
    //      la validación explícita para evitar abrir el sheet en
    //      estados raros (sesión a medio cargar, business no
    //      coincide, etc).
    if (session.employeeId <= 0 || session.businessId <= 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No tienes permiso para crear tareas en este negocio.',
            ),
            backgroundColor: _red,
          ),
        );
      }
      return;
    }

    // Resolvemos el nombre del empleado para mostrarlo como chip
    // pre-seleccionado dentro del sheet.
    String? empName;
    try {
      final res = await Supabase.instance.client
          .from('employees')
          .select('name, business_id')
          .eq('id', session.employeeId)
          .maybeSingle();
      empName = res?['name'] as String?;

      // Doble validación: el employeeId debe pertenecer al business
      // que cree la sesión. Si por alguna razón no coinciden (sesión
      // antigua tras cambio de business, etc), abortamos.
      final empBizId = (res?['business_id'] as num?)?.toInt();
      if (empBizId != null && empBizId != session.businessId) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Tu sesión de empleado no coincide con este negocio.',
            ),
            backgroundColor: _red,
          ),
        );
        return;
      }
    } catch (_) {/* el sheet se abrirá igual sin el nombre */}

    if (!context.mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: CreateJobSheet(
          // Pasamos el business al que pertenece el empleado para que
          // el sheet pueda crear la tarea aunque estemos en modo staff
          // (en modo staff `activeBusinessProvider` devuelve null).
          businessIdOverride: session.businessId,
          preAssignedEmployeeId: session.employeeId,
          preAssignedEmployeeName: empName,
        ),
      ),
    );

    if (!mounted) return;
    ref.invalidate(_employeeTasksProvider((
      staffId: session.employeeId,
      businessId: session.businessId,
    )));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final sessionAsync = ref.watch(employeeSessionProvider);

    return Material(
      color: bg,
      child: sessionAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (session) {
          if (session == null) {
            return const Center(child: Text('No se encontró tu perfil de empleado.'));
          }

          final params = (staffId: session.employeeId, businessId: session.businessId);
          _lastParams = params;
          final tasksAsync = ref.watch(_employeeTasksProvider(params));

          return tasksAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Error cargando tareas', style: TextStyle(fontFamily: 'GoogleSansFlex', color: _red)),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => ref.invalidate(_employeeTasksProvider((staffId: session.employeeId, businessId: session.businessId))),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
            data: (allTasks) {
              final pending = allTasks.where((t) => t.status == 'pending').toList();
              final inProgress = allTasks.where((t) => t.status == 'in_progress').toList();
              final completed = allTasks.where((t) => t.status == 'completed').toList();
              final totalActive = pending.length + inProgress.length;

              final currentList = _selectedFilter == 0
                  ? pending
                  : _selectedFilter == 1
                      ? inProgress
                      : completed;

              final emptyLabel = _selectedFilter == 0
                  ? 'Sin tareas pendientes'
                  : _selectedFilter == 1
                      ? 'Sin tareas en curso'
                      : 'Aún no has completado tareas';

              // Stack para superponer el FAB de "crear tarea" sobre la
              // lista. Antes el empleado no tenía acceso a crear tareas
              // desde su dashboard.
              return Stack(
                children: [
                  CustomScrollView(
                slivers: [
                  const SliverToBoxAdapter(child: SizedBox(height: 20)),

                  // ── Activity feed (notifs del negocio al empleado) ─────
                  const SliverToBoxAdapter(child: EmployeeActivityFeed()),

                  const SliverToBoxAdapter(child: SizedBox(height: 24)),

                  // ── Header ─────────────────────────────────────────────
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Mis Tareas',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$totalActive tarea${totalActive == 1 ? '' : 's'} activa${totalActive == 1 ? '' : 's'}',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 14,
                                    color: isDark ? CkColors.white54 : CkColors.neutral500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Real-time vía max-v-sockets — sin botón refresh
                        ],
                      ),
                    ),
                  ),

                  const SliverToBoxAdapter(child: SizedBox(height: 20)),

                  // ── Stats cards ────────────────────────────────────────
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 90,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        children: [
                          _StatCard(label: 'Pendientes', count: pending.length, color: _amber, icon: HugeIcons.strokeRoundedClock01, isDark: isDark),
                          const SizedBox(width: 12),
                          _StatCard(label: 'En Curso', count: inProgress.length, color: _blue, icon: HugeIcons.strokeRoundedLoading01, isDark: isDark),
                          const SizedBox(width: 12),
                          _StatCard(label: 'Completadas', count: completed.length, color: _green, icon: HugeIcons.strokeRoundedCheckmarkCircle01, isDark: isDark),
                        ],
                      ),
                    ),
                  ),

                  const SliverToBoxAdapter(child: SizedBox(height: 20)),

                  // ── Filter tabs ────────────────────────────────────────
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral200,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: TabBar(
                          controller: _tabController,
                          indicator: BoxDecoration(
                            gradient: const LinearGradient(colors: [_indigo, _purple]),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(color: _purple.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 2)),
                            ],
                          ),
                          indicatorSize: TabBarIndicatorSize.tab,
                          dividerColor: Colors.transparent,
                          labelColor: CkColors.neutral0,
                          unselectedLabelColor: isDark ? CkColors.white54 : CkColors.neutral600,
                          labelStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700),
                          unselectedLabelStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w500),
                          indicatorPadding: const EdgeInsets.all(3),
                          tabs: [
                            Tab(text: 'Pendiente (${pending.length})'),
                            Tab(text: 'En Curso (${inProgress.length})'),
                            Tab(text: 'Hecho (${completed.length})'),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SliverToBoxAdapter(child: SizedBox(height: 16)),

                  // ── Task list ──────────────────────────────────────────
                  if (currentList.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral100,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Icon(HugeIcons.strokeRoundedCheckmarkCircle01, size: 28, color: isDark ? CkColors.white30 : CkColors.neutral400),
                            ),
                            const SizedBox(height: 16),
                            Text(emptyLabel, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, color: isDark ? CkColors.white38 : CkColors.neutral400, fontWeight: FontWeight.w500)),
                          ],
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (ctx, i) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _PremiumTaskCard(
                              task: currentList[i],
                              isDark: isDark,
                              onTap: () => EmployeeTaskDetailSheet.show(ctx, currentList[i], session.employeeId),
                            ),
                          ),
                          childCount: currentList.length,
                        ),
                      ),
                    ),

                  const SliverToBoxAdapter(child: SizedBox(height: 120)),
                ],
              ),
                  // FAB "+ Nueva tarea" — el empleado puede crear tareas
                  // desde su dashboard (auto-asignadas a sí mismo por
                  // defecto). Se puede des-asignar y asignar a otros
                  // miembros del equipo dentro del mismo diálogo.
                  Positioned(
                    bottom: 24,
                    right: 20,
                    child: FloatingActionButton.extended(
                      onPressed: () => _showCreateTask(context, session),
                      backgroundColor: _purple,
                      foregroundColor: CkColors.neutral0,
                      icon: const Icon(HugeIcons.strokeRoundedAdd01, size: 22),
                      label: Text(
                        'Nueva tarea',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

// ── Stat Card ────────────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final IconData icon;
  final bool isDark;

  const _StatCard({required this.label, required this.count, required this.color, required this.icon, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 130,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : color.withValues(alpha: 0.15)),
        boxShadow: isDark ? [] : [BoxShadow(color: color.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 32, height: 32,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 16, color: color),
              ),
              Text('$count', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 24, fontWeight: FontWeight.w800, color: isDark ? CkColors.neutral0 : CkColors.neutral800)),
            ],
          ),
          Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w500, color: isDark ? CkColors.white54 : CkColors.neutral500)),
        ],
      ),
    );
  }
}

// ── Premium Task Card ────────────────────────────────────────────────────────

class _PremiumTaskCard extends StatelessWidget {
  final Task task;
  final bool isDark;
  final VoidCallback? onTap;

  const _PremiumTaskCard({required this.task, required this.isDark, this.onTap});

  Color get _priorityColor => switch (task.priority) {
    'urgent' => _red, 'high' => _amber, 'medium' => _blue, _ => CkColors.neutral400,
  };

  String get _priorityLabel => switch (task.priority) {
    'urgent' => 'Urgente', 'high' => 'Alta', 'medium' => 'Media', _ => 'Baja',
  };

  IconData get _priorityIcon => switch (task.priority) {
    'urgent' => Icons.keyboard_double_arrow_up_rounded,
    'high' => Icons.keyboard_arrow_up_rounded,
    'medium' => Icons.remove_rounded,
    _ => Icons.keyboard_arrow_down_rounded,
  };

  Color _statusColor(String s) => switch (s) {
    'pending' => _amber, 'in_progress' => _blue, 'completed' => _green, _ => CkColors.neutral400,
  };

  String _statusLabel(String s) => switch (s) {
    'pending' => 'Pendiente', 'in_progress' => 'En curso', 'completed' => 'Completada', _ => s,
  };

  @override
  Widget build(BuildContext context) {
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final subColor = isDark ? CkColors.white54 : CkColors.neutral500!;
    final statusClr = _statusColor(task.status);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: isDark ? CkColors.neutral0.withValues(alpha: 0.07) : CkColors.neutral1000.withValues(alpha: 0.05)),
          boxShadow: isDark ? [] : [BoxShadow(color: CkColors.neutral1000.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Priority stripe
            Container(
              height: 3,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [_priorityColor, _priorityColor.withValues(alpha: 0.3)]),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
              ),
            ),

            // Cover image
            if (task.coverImage != null && task.coverImage!.isNotEmpty)
              ClipRRect(
                child: CachedNetworkImage(
                  imageUrl: task.coverImage!,
                  height: 130,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Badges row
                  Row(
                    children: [
                      _Badge(label: _statusLabel(task.status), color: statusClr),
                      const SizedBox(width: 8),
                      _Badge(label: _priorityLabel, color: _priorityColor, icon: _priorityIcon),
                      if (task.isOverdue) ...[
                        const SizedBox(width: 8),
                        const _Badge(label: 'Vencida', color: _red, icon: HugeIcons.strokeRoundedAlert01),
                      ],
                      const Spacer(),
                      Text('T-${task.id}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w600, color: subColor)),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // Title
                  Text(
                    task.title,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 16, fontWeight: FontWeight.w700, color: textColor, height: 1.3,
                      decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                    ),
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                  ),

                  if (task.description != null && task.description!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(task.description!, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: subColor, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],

                  const SizedBox(height: 14),

                  // Bottom row
                  Row(
                    children: [
                      if (task.dueDate != null) ...[
                        Icon(HugeIcons.strokeRoundedCalendar01, size: 14, color: task.isOverdue ? _red : subColor),
                        const SizedBox(width: 5),
                        Text(_formatDate(task.dueDate!), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w500, color: task.isOverdue ? _red : subColor)),
                      ],
                      if (task.hasLocation) ...[
                        const SizedBox(width: 12),
                        Icon(HugeIcons.strokeRoundedLocation01, size: 14, color: subColor),
                      ],
                      const Spacer(),
                      if (task.assignments.isNotEmpty)
                        SizedBox(
                          height: 26,
                          width: 26.0 + (task.assignments.take(3).length - 1) * 16,
                          child: Stack(
                            children: [
                              for (var i = 0; i < task.assignments.take(3).length; i++)
                                Positioned(
                                  left: i * 16.0,
                                  child: _Avatar(
                                    name: task.assignments[i].employee?.name ?? '?',
                                    imageUrl: task.assignments[i].employee?.profileImage,
                                    index: i,
                                    isDark: isDark,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(date.year, date.month, date.day);
    if (d == today) return 'Hoy';
    if (d == today.add(const Duration(days: 1))) return 'Mañana';
    if (d.isBefore(today)) return 'Hace ${today.difference(d).inDays}d';
    final months = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
    return '${date.day} ${months[date.month - 1]}';
  }
}

// ── Badge ────────────────────────────────────────────────────────────────────

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const _Badge({required this.label, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 3)],
          Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}

// ── Avatar ───────────────────────────────────────────────────────────────────

class _Avatar extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final int index;
  final bool isDark;

  const _Avatar({required this.name, this.imageUrl, required this.index, required this.isDark});

  static const _colors = [_indigo, _green, _amber, CkColors.secondary500];

  bool get _hasImage => imageUrl != null && imageUrl!.isNotEmpty && imageUrl!.startsWith('http');

  @override
  Widget build(BuildContext context) {
    final color = _colors[index % _colors.length];
    return Container(
      width: 26, height: 26,
      decoration: BoxDecoration(
        color: _hasImage ? null : color,
        shape: BoxShape.circle,
        border: Border.all(color: isDark ? CkBnk.bnk1 : CkColors.neutral0, width: 2),
        image: _hasImage ? DecorationImage(image: CachedNetworkImageProvider(imageUrl!), fit: BoxFit.cover) : null,
      ),
      child: _hasImage ? null : Center(child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: CkColors.neutral0))),
    );
  }
}
