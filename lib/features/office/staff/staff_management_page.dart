import 'dart:convert';
import 'dart:ui';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../../../core/config/api_config.dart';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/texts.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/empty_space.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/action_button.dart';

import 'providers/teams_provider.dart';
import 'providers/tasks_provider.dart';
import 'providers/skills_provider.dart';
import 'providers/time_tracking_provider.dart';
import 'providers/evaluations_provider.dart';
import 'providers/employee_performance_provider.dart';
import 'providers/ops_customization_provider.dart';
import 'models/task_model.dart';
import 'models/team_model.dart';
import 'providers/work_attendance_provider.dart';
import 'providers/projects_provider.dart';
import 'models/project_model.dart';
import 'pages/projects_page.dart';
import 'pages/project_detail_page.dart';
import 'widgets/project_card.dart';
import 'widgets/create_project_dialog.dart';
import 'pages/payroll_page.dart';
import 'pages/staff_tasks_page.dart';
import 'pages/staff_employees_page.dart';
import 'widgets/create_employee_wizard.dart';
import 'pages/staff_teams_page.dart';
import 'pages/attendance_dashboard_page.dart';
import 'pages/shift_management_page.dart';
// import 'pages/staff_activity_feed_page.dart'; // reserved for future use
import '../widgets/office_bookings_widget.dart';
import '../widgets/office_invoices_widget.dart';
import '../widgets/office_resources_widget.dart';
import '../widgets/office_gps_map_widget.dart';
import '../widgets/employee_gps_sheet.dart';
import '../widgets/group_gps_sheet.dart';
import '../ops_activities_page.dart';
import 'widgets/employee_details_sheet.dart';
import 'widgets/task_detail_sheet.dart';
import 'pages/employee_task_view_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isValidUrl(String? url) =>
    url != null &&
    url.isNotEmpty &&
    (url.startsWith('http://') || url.startsWith('https://'));

bool _isActiveEmployeeStatus(dynamic status) {
  final value = (status ?? '').toString().toLowerCase();
  return value == 'activo' || value == 'active';
}

int? _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse((value ?? '').toString());
}

Map<String, dynamic>? _normalizeEmployeeDragData(dynamic raw) {
  if (raw is! Map) return null;
  final employee = Map<String, dynamic>.from(raw);
  final employeeId = _asInt(
    employee['id'] ?? employee['employee_id'] ?? employee['employeeId'],
  );
  if (employeeId == null) return null;
  employee['id'] = employeeId;
  return employee;
}

// ─────────────────────────────────────────────────────────────────────────────
// Entry point — wraps all providers and renders the unified OPS view.
// ─────────────────────────────────────────────────────────────────────────────
class StaffManagementPage extends StatelessWidget {
  final int businessId;
  final int employeeId;

  const StaffManagementPage({
    super.key,
    required this.businessId,
    required this.employeeId,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TeamsProvider()),
        ChangeNotifierProvider(create: (_) => TasksProvider()),
        ChangeNotifierProvider(create: (_) => SkillsProvider()),
        ChangeNotifierProvider(create: (_) => TimeTrackingProvider()),
        ChangeNotifierProvider(create: (_) => EvaluationsProvider()),
        ChangeNotifierProvider(create: (_) => EmployeePerformanceProvider()),
        ChangeNotifierProvider(create: (_) => OpsCustomizationProvider()),
        ChangeNotifierProvider(create: (_) => WorkAttendanceProvider()),
        ChangeNotifierProvider(create: (_) => ProjectsProvider()),
      ],
      child: _OpsUnifiedView(businessId: businessId, employeeId: employeeId),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Unified OPS scrollable view — employees, teams, tasks in one place.
// ─────────────────────────────────────────────────────────────────────────────
class _OpsUnifiedView extends StatefulWidget {
  final int businessId;
  final int employeeId;

  const _OpsUnifiedView({required this.businessId, required this.employeeId});

  @override
  State<_OpsUnifiedView> createState() => _OpsUnifiedViewState();
}

class _OpsUnifiedViewState extends State<_OpsUnifiedView> {
  bool _dialOpen = false;
  List<Map<String, dynamic>> _employees = [];
  bool _loadingEmployees = true;
  _OpsWorkStage _selectedWorkStage = _OpsWorkStage.unassigned;
  double _revenueThisMonth = 0.0;
  List<Map<String, dynamic>> _resources = [];
  bool _loadingResources = true;

  @override
  void initState() {
    super.initState();
    _loadEmployees();
    _loadRevenue();
    _loadResources();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<TeamsProvider>().fetchTeams(widget.businessId);
      context.read<TasksProvider>().fetchTasks(widget.businessId);
      context.read<ProjectsProvider>().loadProjects(widget.businessId);
      final attendance = context.read<WorkAttendanceProvider>();
      attendance.subscribeRealtime(widget.businessId);
      attendance.fetchTodaySessions(widget.businessId);
    });
  }

  Future<void> _loadRevenue() async {
    try {
      final now = DateTime.now();
      final startOfMonth = DateTime(now.year, now.month, 1).toIso8601String();
      final res = await Supabase.instance.client
          .from('booking_invoices')
          .select('total_amount_cents')
          .eq('business_id', widget.businessId)
          .inFilter('payment_status', ['verified', 'wallet_paid'])
          .gte('created_at', startOfMonth);
      double total = 0;
      for (final row in res) {
        total += ((row['total_amount_cents'] as num?)?.toDouble() ?? 0);
      }
      if (mounted) setState(() => _revenueThisMonth = total / 100);
    } catch (_) {}
  }

  String _fmtRevenue(double v) {
    if (v >= 1000000) return '\$${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '\$${(v / 1000).toStringAsFixed(1)}k';
    return '\$${v.toStringAsFixed(0)}';
  }

  Future<void> _loadEmployees() async {
    try {
      final res = await Supabase.instance.client
          .from('employees')
          .select('id, name, image, role, status')
          .eq('business_id', widget.businessId)
          .order('name');
      if (mounted) {
        setState(() {
          _employees = List<Map<String, dynamic>>.from(res);
          _loadingEmployees = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingEmployees = false);
    }
  }

  Future<void> _loadResources() async {
    try {
      List<dynamic> res;
      try {
        res = await Supabase.instance.client
            .from('resources')
            .select(
              'id, name, resource_type, active, stock_quantity, unit, track_stock, min_stock_level, updated_at',
            )
            .eq('business_id', widget.businessId)
            .order('updated_at', ascending: false)
            .limit(6);
      } catch (_) {
        // Backward-compatible fallback for schemas without min_stock_level.
        res = await Supabase.instance.client
            .from('resources')
            .select(
              'id, name, resource_type, active, stock_quantity, unit, track_stock, updated_at',
            )
            .eq('business_id', widget.businessId)
            .order('updated_at', ascending: false)
            .limit(6);
      }
      if (mounted) {
        setState(() {
          _resources = List<Map<String, dynamic>>.from(res);
          _loadingResources = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingResources = false);
    }
  }

  void _toggleDial() => setState(() => _dialOpen = !_dialOpen);
  void _closeDial() {
    if (_dialOpen) setState(() => _dialOpen = false);
  }

  void _openCreateEmployee() {
    _closeDial();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (ctx) => CreateEmployeeWizard(
        businessId: widget.businessId,
        onCreated: _loadEmployees,
      ),
    );
  }

  void _openCreateTeam() {
    _closeDial();
    final teamsProvider = context.read<TeamsProvider>();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (ctx) => ChangeNotifierProvider.value(
        value: teamsProvider,
        child: _CreateTeamSheet(businessId: widget.businessId),
      ),
    ).then((_) {
      if (mounted) context.read<TeamsProvider>().fetchTeams(widget.businessId);
    });
  }

  void _openCreateTask() {
    _closeDial();
    final tasksProvider = context.read<TasksProvider>();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (ctx) => ChangeNotifierProvider.value(
        value: tasksProvider,
        child: _CreateTaskSheet(businessId: widget.businessId),
      ),
    );
  }

  // ignore: unused_element
  void _openCreateProject() {
    _closeDial();
    final projectsProvider = context.read<ProjectsProvider>();
    showDialog(
      context: context,
      builder: (dctx) => ChangeNotifierProvider.value(
        value: projectsProvider,
        child: CreateProjectDialog(
          businessId: widget.businessId,
          createdBy: widget.employeeId,
          onCreated: (project) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChangeNotifierProvider.value(
                  value: projectsProvider,
                  child: ProjectDetailPage(
                    project: project,
                    businessId: widget.businessId,
                    employeeId: widget.employeeId,
                  ),
                ),
              ),
            ).then((_) {
              if (mounted) projectsProvider.loadProjects(widget.businessId);
            });
          },
        ),
      ),
    );
  }

  void _openBookingsQuick() {
    _closeDial();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => const DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: _buildOfficeBookings,
      ),
    );
  }

  void _openInvoicesQuick() {
    _closeDial();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => const DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: _buildOfficeInvoices,
      ),
    );
  }

  void _openResourcesQuick() {
    _closeDial();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => const DraggableScrollableSheet(
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: _buildOfficeResources,
      ),
    );
  }

  void _openShiftsQuick() {
    _closeDial();
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const ShiftManagementPage()),
    );
  }

  Future<void> _assignTaskToEmployee(
    Task task,
    Map<String, dynamic> employee,
  ) async {
    final employeeId = _asInt(employee['id']);
    if (employeeId == null) return;

    if (task.assignments.any((a) => a.employeeId == employeeId)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ese empleado ya esta asignado a la tarea.'),
        ),
      );
      return;
    }

    final provider = context.read<TasksProvider>();
    final ok = await provider.assignTask(task.id, employeeId);
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Tarea asignada al empleado'
              : (provider.error ?? 'No se pudo asignar la tarea'),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _assignEmployeeToProject(
    ProjectModel project,
    Map<String, dynamic> employee,
  ) async {
    final employeeId = _asInt(employee['id']);
    if (employeeId == null) return;

    final projectsProvider = context.read<ProjectsProvider>();
    final tasksProvider = context.read<TasksProvider>();

    final projectTasks = await projectsProvider.loadProjectTasks(
      project.id,
      status: 'pending',
    );

    if (!mounted) return;

    if (projectTasks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Este proyecto no tiene tareas pendientes para asignar.',
          ),
        ),
      );
      return;
    }

    int? targetTaskId;
    String targetTaskTitle = 'tarea';

    for (final t in projectTasks) {
      final id = (t['id'] as num?)?.toInt();
      if (id == null) continue;
      final rawAssignments =
          t['task_assignments'] ?? t['assignments'] ?? const [];
      final assignments = rawAssignments is List ? rawAssignments : const [];
      final alreadyAssigned = assignments.any((a) {
        if (a is! Map) return false;
        final aid = (a['employee_id'] ?? a['employeeId'] as dynamic) as dynamic;
        return (aid as num?)?.toInt() == employeeId;
      });
      if (!alreadyAssigned) {
        targetTaskId = id;
        targetTaskTitle = (t['title'] ?? 'tarea').toString();
        break;
      }
    }

    if (targetTaskId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ese empleado ya esta asignado a todas las tareas pendientes del proyecto.',
          ),
        ),
      );
      return;
    }

    final ok = await tasksProvider.assignTask(targetTaskId, employeeId);
    if (!mounted) return;

    if (ok) {
      await tasksProvider.fetchTasks(widget.businessId);
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Empleado asignado en "$targetTaskTitle"'
              : (tasksProvider.error ?? 'No se pudo asignar al proyecto'),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _assignEmployeeToTeam(
    Team team,
    Map<String, dynamic> employee,
    TeamsProvider provider,
  ) async {
    final employeeId = _asInt(employee['id']);
    if (employeeId == null) return;

    if (!_isActiveEmployeeStatus(employee['status'])) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Solo puedes mover empleados activos al grupo.'),
        ),
      );
      return;
    }

    if (team.members.any((m) => m.employeeId == employeeId)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ese empleado ya pertenece a este grupo.'),
        ),
      );
      return;
    }

    // Move between groups if employee already belongs to another team.
    Team? previousTeam;
    for (final t in provider.teams) {
      if (t.id != team.id && t.members.any((m) => m.employeeId == employeeId)) {
        previousTeam = t;
        break;
      }
    }

    bool removedFromPrevious = true;
    if (previousTeam != null) {
      removedFromPrevious = await provider.removeMember(
        previousTeam.id,
        employeeId,
      );
      if (!removedFromPrevious) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              provider.error ?? 'No se pudo mover desde el grupo actual.',
            ),
          ),
        );
        return;
      }
    }

    final ok = await provider.addMember(team.id, employeeId, 'member');
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (previousTeam == null
                    ? 'Empleado agregado al grupo'
                    : 'Empleado movido a ${team.name}')
              : (provider.error ?? 'No se pudo agregar al grupo'),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ─── Navigate to sub-module with fresh providers ────────────────────────────

  // Pages that return their own Scaffold — push directly with providers
  void _pushPage(BuildContext context, Widget page) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => TeamsProvider()),
            ChangeNotifierProvider(create: (_) => TasksProvider()),
            ChangeNotifierProvider(create: (_) => SkillsProvider()),
            ChangeNotifierProvider(create: (_) => TimeTrackingProvider()),
            ChangeNotifierProvider(create: (_) => EvaluationsProvider()),
            ChangeNotifierProvider(create: (_) => EmployeePerformanceProvider()),
            ChangeNotifierProvider(create: (_) => OpsCustomizationProvider()),
            ChangeNotifierProvider(create: (_) => WorkAttendanceProvider()),
            ChangeNotifierProvider(create: (_) => ProjectsProvider()),
          ],
          child: page,
        ),
      ),
    );
  }

  // ConsumerStatefulWidgets (no Scaffold) — wrap in _OpsModulePage
  void _pushModule(BuildContext context, String title, Widget body) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => _OpsModulePage(title: title, child: body),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtleColor = isDark ? CkColors.white54 : CkColors.neutral500;

    final tasks = context.watch<TasksProvider>();
    final pendingCount = tasks.pendingTasks.length;
    final inProgressCount = tasks.inProgressTasks.length;
    final attendance = context.watch<WorkAttendanceProvider>();
    final activeShifts = attendance.activeSessions.length;
    final activeEmployees = _employees.where((e) => _isActiveEmployeeStatus(e['status'])).length;

    // ── Low stock alerts ──────────────────────────────────────────────────
    final lowStockItems = _resources.where((r) {
      final track = r['track_stock'] == true;
      final qty = (r['stock_quantity'] as num?)?.toInt() ?? 0;
      final min = (r['min_stock_level'] as num?)?.toInt() ?? 0;
      return track && qty <= min;
    }).toList();

    // ── Build alert tiles ─────────────────────────────────────────────────
    final alerts = <({IconData icon, Color color, String text, VoidCallback onTap})>[];
    if (pendingCount > 0) {
      alerts.add((
        icon: HugeIcons.strokeRoundedAlert02,
        color: CkColors.warning500,
        text: '$pendingCount tarea${pendingCount == 1 ? '' : 's'} pendiente${pendingCount == 1 ? '' : 's'}',
        onTap: () => _pushPage(context, StaffTasksPage(businessId: widget.businessId)),
      ));
    }
    if (activeShifts == 0 && DateTime.now().hour >= 7 && DateTime.now().hour < 20) {
      alerts.add((
        icon: HugeIcons.strokeRoundedTime01,
        color: CkColors.error500,
        text: 'Nadie ha fichado hoy',
        onTap: () => _pushPage(context, AttendanceDashboardPage(businessId: widget.businessId)),
      ));
    }
    if (lowStockItems.isNotEmpty) {
      alerts.add((
        icon: HugeIcons.strokeRoundedPackage,
        color: CkColors.error500,
        text: '${lowStockItems.length} recurso${lowStockItems.length == 1 ? '' : 's'} con stock bajo',
        onTap: () => _pushModule(context, 'Recursos', const OfficeResourcesWidget()),
      ));
    }

    return Material(
      color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                const EmptySpace(),
                _OpsPageHeader(
                  isDark: isDark,
                  onAdd: _openCreateTask,
                ),

                // ── Live KPI strip ────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Row(
                    children: [
                      _KpiChip(label: 'Tareas', value: '${pendingCount + inProgressCount}', color: CkColors.primary500, isDark: isDark),
                      const SizedBox(width: 8),
                      _KpiChip(label: 'Turnos', value: '$activeShifts', color: CkColors.warning500, isDark: isDark),
                      const SizedBox(width: 8),
                      _KpiChip(label: 'Equipo', value: '$activeEmployees', color: CkColors.success500, isDark: isDark),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── Alert tiles (predictive) ──────────────────────────────────
                if (alerts.isNotEmpty) ...[
                  ...alerts.map((a) => Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: InkWell(
                      onTap: a.onTap,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: a.color.withValues(alpha: isDark ? 0.12 : 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: a.color.withValues(alpha: 0.2)),
                        ),
                        child: Row(
                          children: [
                            Icon(a.icon, size: 16, color: a.color),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                a.text,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: a.color),
                              ),
                            ),
                            Icon(Icons.arrow_forward_ios_rounded, size: 12, color: a.color.withValues(alpha: 0.6)),
                          ],
                        ),
                      ),
                    ),
                  )),
                  const SizedBox(height: 8),
                ],

                // ── Quick actions ─────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _QuickAction(icon: HugeIcons.strokeRoundedAdd01, label: 'Tarea', onTap: _openCreateTask),
                        const SizedBox(width: 8),
                        _QuickAction(icon: HugeIcons.strokeRoundedUserAdd01, label: 'Empleado', onTap: _openCreateEmployee),
                        const SizedBox(width: 8),
                        _QuickAction(icon: HugeIcons.strokeRoundedCalendar01, label: 'Reserva', onTap: () => _pushModule(context, 'Reservaciones', const OfficeBookingsWidget())),
                        const SizedBox(width: 8),
                        _QuickAction(icon: HugeIcons.strokeRoundedPackage, label: 'Recurso', onTap: () => _pushModule(context, 'Recursos', const OfficeResourcesWidget())),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // ── Section label ─────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Text(
                    'Módulos',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: subtleColor),
                  ),
                ),
                const SizedBox(height: 10),

                // ── Module grid ───────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  child: GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.95,
                    children: [
                      _OpsModuleCard(icon: HugeIcons.strokeRoundedTask01, color: CkColors.primary500, title: 'Tareas', badge: pendingCount,
                        onTap: () => _pushPage(context, StaffTasksPage(businessId: widget.businessId))),
                      _OpsModuleCard(icon: HugeIcons.strokeRoundedUserGroup, color: CkColors.success500, title: 'Empleados', badge: activeShifts,
                        onTap: () => _pushPage(context, StaffEmployeesPage(businessId: widget.businessId, currentEmployeeId: widget.employeeId))),
                      _OpsModuleCard(icon: HugeIcons.strokeRoundedPackage, color: CkColors.neutral500, title: 'Recursos', badge: lowStockItems.length,
                        onTap: () => _pushModule(context, 'Recursos', const OfficeResourcesWidget())),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmployeesSection(BuildContext context) {
    final theme = Theme.of(context);
    final active = _employees
        .where((e) => _isActiveEmployeeStatus(e['status']))
        .toList();
    final inactive = _employees
        .where((e) => !_isActiveEmployeeStatus(e['status']))
        .toList();

    void openEmployeeSheet(Map<String, dynamic> emp) {
      final id = (emp['id'] as num).toInt();
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        builder: (_) => _EmployeeActionSheet(
          employee: emp,
          businessId: widget.businessId,
          employeeId: id,
          onChanged: _loadEmployees,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: _buildOpsPanelCard(
        color: CkColors.secondary500,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(HugeIcons.strokeRoundedUserGroup, size: 18),
                const SizedBox(width: 8),
                Text(
                  'Equipo',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (!_loadingEmployees)
                  Text(
                    '${active.length} activos',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    useRootNavigator: true,
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    builder: (_) => CreateEmployeeWizard(
                      businessId: widget.businessId,
                      onCreated: _loadEmployees,
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(HugeIcons.strokeRoundedAdd01, size: 14, color: CkColors.neutral0),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loadingEmployees)
              const SizedBox(height: 2, child: LinearProgressIndicator())
            else if (active.isEmpty && inactive.isEmpty)
              Text(
                'Sin personas. Usa el botón + para agregar.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              if (active.isNotEmpty)
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (int i = 0; i < active.length && i < 12; i++)
                      _EmployeeGridCard(
                        employee: active[i],
                        draggable: true,
                        onTaskDropped: (task) =>
                            _assignTaskToEmployee(task, active[i]),
                        onTap: () => openEmployeeSheet(active[i]),
                      ),
                    if (active.length > 12)
                      Container(
                        width: 70,
                        height: 86,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: Text(
                          '+${active.length - 12}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              if (inactive.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedPauseCircle,
                      size: 13,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Suspendidos (${inactive.length})',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (int i = 0; i < inactive.length && i < 6; i++)
                      _EmployeeGridCard(
                        employee: inactive[i],
                        onTap: () => openEmployeeSheet(inactive[i]),
                      ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTeamsSection(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Consumer<TeamsProvider>(
        builder: (ctx, provider, _) {
          return _buildOpsPanelCard(
            color: CkColors.info500,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(HugeIcons.strokeRoundedFlag01, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      'Grupos',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${provider.teams.length}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (provider.isLoading)
                  const SizedBox(height: 2, child: LinearProgressIndicator())
                else if (provider.teams.isEmpty)
                  Text(
                    'Sin grupos. Usa el botón + para crear uno.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  Column(
                    children: provider.teams
                        .map(
                          (t) => _TeamListRow(
                            team: t,
                            businessId: widget.businessId,
                            teamsProvider: provider,
                            onEmployeeDropped: (employee) =>
                                _assignEmployeeToTeam(t, employee, provider),
                          ),
                        )
                        .toList(),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildOverviewSection(BuildContext context) {
    final theme = Theme.of(context);
    final activeEmployees = _employees
        .where((e) => _isActiveEmployeeStatus(e['status']))
        .length;

    return Consumer3<TasksProvider, TeamsProvider, WorkAttendanceProvider>(
      builder: (ctx, tasks, teams, attendance, _) {
        final pending = tasks.pendingTasks.length;
        final inProgress = tasks.inProgressTasks.length;
        final completed = tasks.completedTasks.length;
        final totalTasks = pending + inProgress + completed;
        final activeShifts = attendance.activeSessions.length;
        final completionRate = totalTasks == 0
            ? 0
            : ((completed / totalTasks) * 100).round();

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _OpsSectionHeader(
                title: 'Vista General',
                icon: HugeIcons.strokeRoundedAnalytics01,
              ),
              const SizedBox(height: 12),

              // Grid resumido (2 filas x 3 columnas)
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 3,
                childAspectRatio: 1.15,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  _OpsMetricTile(
                    icon: HugeIcons.strokeRoundedDiamond01,
                    iconBg: CkColors.success400.withValues(alpha: 0.15),
                    iconColor: CkColors.success400,
                    value: _fmtRevenue(_revenueThisMonth),
                    label: 'Ingresos mes',
                  ),
                  _OpsMetricTile(
                    icon: HugeIcons.strokeRoundedUserGroup,
                    iconBg: CkColors.success500.withValues(alpha: 0.15),
                    iconColor: CkColors.success500,
                    value: '$activeEmployees',
                    label: 'Empleados',
                  ),
                  _OpsMetricTile(
                    icon: HugeIcons.strokeRoundedHourglass,
                    iconBg: CkColors.warning500.withValues(alpha: 0.15),
                    iconColor: CkColors.warning500,
                    value: '$pending',
                    label: 'Por asignar',
                  ),
                  _OpsMetricTile(
                    icon: HugeIcons.strokeRoundedRefresh,
                    iconBg: CkColors.info500.withValues(alpha: 0.15),
                    iconColor: CkColors.info500,
                    value: '$inProgress',
                    label: 'En progreso',
                  ),
                  _OpsMetricTile(
                    icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                    iconBg: CkColors.success500.withValues(alpha: 0.15),
                    iconColor: CkColors.success500,
                    value: '$completed',
                    label: 'Completadas',
                  ),
                  _OpsMetricTile(
                    icon: HugeIcons.strokeRoundedTime01,
                    iconBg: CkColors.info500.withValues(alpha: 0.15),
                    iconColor: CkColors.info500,
                    value: '$activeShifts',
                    label: 'Turnos',
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Progreso compacto
              _buildOpsPanelCard(
                color: CkColors.info500,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Avance de tareas',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '$completed/$totalTasks',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: totalTasks == 0 ? 0 : (completed / totalTasks),
                        minHeight: 6,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          CkColors.success500,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$completionRate% completado',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTasksSection(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Consumer<TasksProvider>(
        builder: (ctx, provider, _) {
          final pending = provider.pendingTasks;
          final inProgress = provider.inProgressTasks;
          final unassigned = pending
              .where((task) => task.assignments.isEmpty)
              .toList();
          final assigned = pending
              .where((task) => task.assignments.isNotEmpty)
              .toList();
          final activeCount = pending.length + inProgress.length;

          return _buildOpsPanelCard(
            color: CkColors.warning500,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedCheckmarkCircle01,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Trabajos',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    _MiniTaskCount(count: activeCount, color: CkColors.warning500),
                  ],
                ),
                const SizedBox(height: 10),
                if (provider.isLoading)
                  const SizedBox(height: 2, child: LinearProgressIndicator())
                else if (activeCount == 0)
                  Text(
                    'Sin trabajos activos. Usa el botón + para crear uno.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  const SizedBox.shrink(),
                if (!provider.isLoading && activeCount > 0) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      _WorkStateTab(
                        label: 'Por Asignar',
                        count: unassigned.length,
                        color: CkColors.warning500,
                        selected:
                            _selectedWorkStage == _OpsWorkStage.unassigned,
                        onTap: () => setState(
                          () => _selectedWorkStage = _OpsWorkStage.unassigned,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _WorkStateTab(
                        label: 'Asignado',
                        count: assigned.length,
                        color: CkColors.info500,
                        selected: _selectedWorkStage == _OpsWorkStage.assigned,
                        onTap: () => setState(
                          () => _selectedWorkStage = _OpsWorkStage.assigned,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _WorkStateTab(
                        label: 'En Progreso',
                        count: inProgress.length,
                        color: CkColors.warning500,
                        selected:
                            _selectedWorkStage == _OpsWorkStage.inProgress,
                        onTap: () => setState(
                          () => _selectedWorkStage = _OpsWorkStage.inProgress,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _WorkColumn(
                          title: 'Por Asignar',
                          color: CkColors.warning500,
                          lane: _WorkLane.unassigned,
                          tasks: unassigned,
                          businessId: widget.businessId,
                        ),
                        const SizedBox(width: 10),
                        _WorkColumn(
                          title: 'Asignado',
                          color: CkColors.info500,
                          lane: _WorkLane.assigned,
                          tasks: assigned,
                          businessId: widget.businessId,
                        ),
                        const SizedBox(width: 10),
                        _WorkColumn(
                          title: 'En Progreso',
                          color: CkColors.success500,
                          lane: _WorkLane.inProgress,
                          tasks: inProgress,
                          businessId: widget.businessId,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Proyectos ──────────────────────────────────────────────────────────────
  // ignore: unused_element
  Widget _buildProjectsSection(BuildContext context) {
    final theme = Theme.of(context);
    return Consumer<ProjectsProvider>(
      builder: (ctx, provider, _) {
        final projects = provider.projects;
        final displayProjects = projects.length > 3
            ? projects.sublist(0, 3)
            : projects;

        void openCreate() {
          showDialog(
            context: context,
            builder: (dctx) => ChangeNotifierProvider.value(
              value: provider,
              child: CreateProjectDialog(
                businessId: widget.businessId,
                createdBy: widget.employeeId,
                onCreated: (project) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChangeNotifierProvider.value(
                        value: provider,
                        child: ProjectDetailPage(
                          project: project,
                          businessId: widget.businessId,
                          employeeId: widget.employeeId,
                        ),
                      ),
                    ),
                  ).then((_) {
                    if (mounted) provider.loadProjects(widget.businessId);
                  });
                },
              ),
            ),
          );
        }

        void openProject(ProjectModel project) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChangeNotifierProvider.value(
                value: provider,
                child: ProjectDetailPage(
                  project: project,
                  businessId: widget.businessId,
                  employeeId: widget.employeeId,
                ),
              ),
            ),
          ).then((_) {
            if (mounted) provider.loadProjects(widget.businessId);
          });
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: _buildOpsPanelCard(
            color: CkColors.secondary500,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      HugeIcons.strokeRoundedFolder01,
                      size: 18,
                      color: CkColors.secondary500,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Proyectos',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    if (projects.isNotEmpty)
                      Text(
                        '${projects.length} proyecto${projects.length == 1 ? '' : 's'}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: openCreate,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(
                          color: CkColors.secondary500,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          HugeIcons.strokeRoundedAdd01,
                          size: 14,
                          color: CkColors.neutral0,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (provider.isLoading)
                  const SizedBox(height: 2, child: LinearProgressIndicator())
                else if (projects.isEmpty)
                  Text(
                    'Sin proyectos. Usa el botón + para crear uno.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else ...[
                  ...displayProjects.map(
                    (p) => DragTarget<Object>(
                      onWillAcceptWithDetails: (details) {
                        final employee = _normalizeEmployeeDragData(
                          details.data,
                        );
                        if (employee == null) return false;
                        return _isActiveEmployeeStatus(employee['status']);
                      },
                      onAcceptWithDetails: (details) {
                        final employee = _normalizeEmployeeDragData(
                          details.data,
                        );
                        if (employee == null) return;
                        _assignEmployeeToProject(p, employee);
                      },
                      builder: (ctx, candidates, rejected) {
                        final hovering = candidates.isNotEmpty;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: hovering
                                ? Border.all(
                                    color: const Color(
                                      0xFF8B5CF6,
                                    ).withValues(alpha: 0.55),
                                    width: 1.6,
                                  )
                                : null,
                            boxShadow: hovering
                                ? [
                                    BoxShadow(
                                      color: const Color(
                                        0xFF8B5CF6,
                                      ).withValues(alpha: 0.16),
                                      blurRadius: 14,
                                      offset: const Offset(0, 5),
                                    ),
                                  ]
                                : null,
                          ),
                          child: ProjectCard(
                            project: p,
                            onTap: () => openProject(p),
                            onDelete: () async {
                              await provider.deleteProject(p.id);
                            },
                          ),
                        );
                      },
                    ),
                  ),
                  if (projects.length > 3)
                    GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => MultiProvider(
                            providers: [
                              ChangeNotifierProvider.value(value: provider),
                            ],
                            child: ProjectsPage(
                              businessId: widget.businessId,
                              employeeId: widget.employeeId,
                            ),
                          ),
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        child: Text(
                          'Ver todos los proyectos →',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Turnos ─────────────────────────────────────────────────────────────────
  Widget _buildShiftsNavCard(BuildContext context) {
    return Consumer<WorkAttendanceProvider>(
      builder: (ctx, attendance, _) {
        final active = attendance.activeSessions.length;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: _OpsNavCard(
            icon: HugeIcons.strokeRoundedTime01,
            color: CkColors.info500,
            title: 'Turnos',
            subtitle: active == 0
                ? 'Sin turnos activos'
                : '$active turno${active == 1 ? '' : 's'} en curso',
            badge: active > 0 ? active : null,
            badgeColor: CkColors.success500,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(builder: (_) => const ShiftManagementPage()),
            ),
          ),
        );
      },
    );
  }

  // ── Facturación ────────────────────────────────────────────────────────────
  // ignore: unused_element
  Widget _buildInvoicingNavCards(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: _OpsNavCard(
              icon: HugeIcons.strokeRoundedCalendar01,
              color: CkColors.success500,
              title: 'Reservas',
              subtitle: 'Gestionar',
              onTap: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useRootNavigator: true,
                backgroundColor: Theme.of(context).colorScheme.surface,
                builder: (_) => const DraggableScrollableSheet(
                  initialChildSize: 0.92,
                  minChildSize: 0.5,
                  maxChildSize: 0.95,
                  builder: _buildOfficeBookings,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _OpsNavCard(
              icon: HugeIcons.strokeRoundedReceiptDollar,
              color: CkColors.warning500,
              title: 'Facturas',
              subtitle: 'Gestionar',
              onTap: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useRootNavigator: true,
                backgroundColor: Theme.of(context).colorScheme.surface,
                builder: (_) => const DraggableScrollableSheet(
                  initialChildSize: 0.92,
                  minChildSize: 0.5,
                  maxChildSize: 0.95,
                  builder: _buildOfficeInvoices,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildOfficeBookings(BuildContext ctx, ScrollController ctrl) =>
      const OfficeBookingsWidget();
  static Widget _buildOfficeInvoices(BuildContext ctx, ScrollController ctrl) =>
      const OfficeInvoicesWidget();

  // ── Nómina ─────────────────────────────────────────────────────────────────
  // ignore: unused_element
  Widget _buildPayrollNavCard(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: _OpsNavCard(
        icon: HugeIcons.strokeRoundedCreditCard,
        color: CkColors.warning500,
        title: 'Nómina',
        subtitle: 'Próximamente',
        onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Próximamente'), duration: Duration(seconds: 2))),
      ),
    );
  }

  Widget _buildOpsPanelCard({
    required Color color,
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(14),
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.24)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  // ── Section label ───────────────────────────────────────────────────────────
  Widget _buildSectionLabel(BuildContext context, String label) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.45,
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Recursos más usados ─────────────────────────────────────────────────────
  static const Map<String, String> _resourceEmojis = {
    'material': '🧱',
    'equipo': '⚙️',
    'vehículo': '🚗',
    'sala': '🏢',
    'oficina': '🏢',
    'puesto': '💺',
    'sitio': '🏗️',
    'obra': '🏗️',
    'documento': '📄',
  };

  static String _resourceEmoji(String type) {
    final t = type.toLowerCase();
    for (final e in _resourceEmojis.entries) {
      if (t.contains(e.key)) return e.value;
    }
    return '🔷';
  }

  Widget _buildTopResourcesSection(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: _buildOpsPanelCard(
        color: CkColors.success500,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  HugeIcons.strokeRoundedCode,
                  size: 18,
                  color: CkColors.success500,
                ),
                const SizedBox(width: 8),
                Text(
                  'Recursos',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (_resources.isNotEmpty)
                  Text(
                    '${_resources.length} recientes',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    useRootNavigator: true,
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    builder: (_) => const DraggableScrollableSheet(
                      initialChildSize: 0.92,
                      minChildSize: 0.5,
                      maxChildSize: 0.95,
                      builder: _buildOfficeResources,
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: const BoxDecoration(
                      color: CkColors.success500,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedArrowUpRight01,
                      size: 14,
                      color: CkColors.neutral0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loadingResources)
              const SizedBox(height: 2, child: LinearProgressIndicator())
            else if (_resources.isEmpty)
              Text(
                'Sin recursos. Toca el botón para añadir materiales, equipos o espacios.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.8,
                ),
                itemCount: _resources.length,
                itemBuilder: (ctx, i) {
                  final r = _resources[i];
                  final name = (r['name'] ?? 'Recurso').toString();
                  final type = (r['resource_type'] ?? 'Otro').toString();
                  final tracksStock = r['track_stock'] == true;
                  final stock = (r['stock_quantity'] as num?)?.toInt() ?? 0;
                  final unit = (r['unit'] ?? '').toString();
                  final minLevel = (r['min_stock_level'] as num?)?.toInt() ?? 5;
                  final isLow = tracksStock && stock <= minLevel;
                  return Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isLow
                            ? CkColors.warning500.withOpacity(0.5)
                            : theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Text(
                            _resourceEmoji(type),
                            style: const TextStyle(fontSize: 20),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  name,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  tracksStock ? '$stock $unit'.trim() : type,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isLow
                                        ? CkColors.warning500
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (isLow)
                            const Icon(
                              HugeIcons.strokeRoundedAlert01,
                              size: 14,
                              color: CkColors.warning500,
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // ── Recursos (nav card — kept for reference) ────────────────────────────────
  Widget _buildResourcesNavCard(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: _OpsNavCard(
        icon: HugeIcons.strokeRoundedCode,
        color: CkColors.success500,
        title: 'Recursos',
        subtitle: 'Inventario y materiales',
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useRootNavigator: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          builder: (_) => const DraggableScrollableSheet(
            initialChildSize: 0.92,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder: _buildOfficeResources,
          ),
        ),
      ),
    );
  }

  static Widget _buildOfficeResources(
    BuildContext ctx,
    ScrollController ctrl,
  ) => const OfficeResourcesWidget();

  // ── GPS ────────────────────────────────────────────────────────────────────
  Widget _buildGpsNavCard(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: _OpsNavCard(
        icon: HugeIcons.strokeRoundedLocation01,
        color: CkColors.success500,
        title: 'GPS',
        subtitle: 'Ubicación en tiempo real',
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useRootNavigator: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          builder: (_) => const DraggableScrollableSheet(
            initialChildSize: 0.92,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder: _buildOfficeGps,
          ),
        ),
      ),
    );
  }

  static Widget _buildOfficeGps(BuildContext ctx, ScrollController ctrl) =>
      const OfficeGpsMapWidget();

  // ── Actividad ──────────────────────────────────────────────────────────────
  // ignore: unused_element
  Widget _buildActivitiesNavCard(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: _OpsNavCard(
        icon: HugeIcons.strokeRoundedChartHistogram,
        color: CkColors.success500,
        title: 'Actividad',
        subtitle: 'Historial de operaciones',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => OpsActivitiesPage(
              businessId: widget.businessId,
              employeeId: widget.employeeId,
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Speed Dial FAB
// ─────────────────────────────────────────────────────────────────────────────
class _OpsSpeedDial extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onToggle;
  final VoidCallback onEmployee;
  final VoidCallback onTeam;
  final VoidCallback onTask;
  final VoidCallback onProject;
  final VoidCallback onBookings;
  final VoidCallback onInvoices;
  final VoidCallback onResources;
  final VoidCallback onShifts;

  const _OpsSpeedDial({
    required this.isOpen,
    required this.onToggle,
    required this.onEmployee,
    required this.onTeam,
    required this.onTask,
    required this.onProject,
    required this.onBookings,
    required this.onInvoices,
    required this.onResources,
    required this.onShifts,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        AnimatedOpacity(
          opacity: isOpen ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 180),
          child: IgnorePointer(
            ignoring: !isOpen,
            child: AnimatedSlide(
              offset: isOpen ? Offset.zero : const Offset(0, 0.2),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _DialOption(
                    label: 'Persona',
                    icon: HugeIcons.strokeRoundedUserAdd01,
                    color: CkColors.secondary500,
                    onTap: onEmployee,
                  ),
                  const SizedBox(height: 8),
                  _DialOption(
                    label: 'Grupo',
                    icon: HugeIcons.strokeRoundedUserAdd01,
                    color: CkColors.success500,
                    onTap: onTeam,
                  ),
                  const SizedBox(height: 8),
                  _DialOption(
                    label: 'Tarea',
                    icon: HugeIcons.strokeRoundedTaskAdd01,
                    color: CkColors.warning500,
                    onTap: onTask,
                  ),
                  const SizedBox(height: 8),
                  _DialOption(
                    label: 'Recurso',
                    icon: HugeIcons.strokeRoundedPackage,
                    color: CkColors.success500,
                    onTap: onResources,
                  ),
                  const SizedBox(height: 8),
                  _DialOption(
                    label: 'Turno',
                    icon: HugeIcons.strokeRoundedTime01,
                    color: CkColors.info500,
                    onTap: onShifts,
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
        _GlassSpeedDialButton(isOpen: isOpen, onPressed: onToggle),
      ],
    );
  }
}

class _GlassSpeedDialButton extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onPressed;

  const _GlassSpeedDialButton({required this.isOpen, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.28),
            blurRadius: 15,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  CkColors.neutral1000.withValues(alpha: 0.42),
                  CkColors.neutral1000.withValues(alpha: 0.25),
                ],
              ),
              border: Border.all(
                color: CkColors.neutral0.withValues(alpha: 0.20),
                width: 1.5,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                customBorder: const CircleBorder(),
                child: Center(
                  child: AnimatedRotation(
                    turns: isOpen ? 0.125 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(HugeIcons.strokeRoundedAdd01, color: CkColors.neutral0, size: 32),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _DialOption({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: CkColors.neutral0, size: 20),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Team Detail Sheet — shows members + add member action
// ─────────────────────────────────────────────────────────────────────────────
class _TeamDetailSheet extends StatefulWidget {
  final Team team;
  final int businessId;

  const _TeamDetailSheet({required this.team, required this.businessId});

  @override
  State<_TeamDetailSheet> createState() => _TeamDetailSheetState();
}

class _TeamDetailSheetState extends State<_TeamDetailSheet> {
  Team get _team =>
      context.watch<TeamsProvider>().getTeamById(widget.team.id) ?? widget.team;

  void _openAddMember() {
    final tp = context.read<TeamsProvider>();
    final existingIds = _team.members.map((m) => m.employeeId).toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => ChangeNotifierProvider.value(
        value: tp,
        child: _AddMemberSheet(
          teamId: widget.team.id,
          businessId: widget.businessId,
          existingMemberIds: existingIds,
        ),
      ),
    );
  }

  Future<void> _removeMember(int employeeId) async {
    final ok = await context.read<TeamsProvider>().removeMember(
      widget.team.id,
      employeeId,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Miembro removido' : 'Error al remover miembro'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final team = _team;
    const teamColor = CkColors.success500;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 14),
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: teamColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedUserGroup,
                    color: teamColor,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        team.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (team.description != null &&
                          team.description!.isNotEmpty)
                        Text(
                          team.description!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: teamColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          '${team.memberCount} miembro${team.memberCount == 1 ? '' : 's'}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: teamColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Botón GPS del grupo
          if (team.members.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: GestureDetector(
                onTap: () {
                  final ids = team.members.map((m) => m.employeeId).toList();
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    useRootNavigator: true,
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    builder: (_) => DraggableScrollableSheet(
                      initialChildSize: 0.85,
                      minChildSize: 0.5,
                      maxChildSize: 0.95,
                      builder: (_, sc) => GroupGpsSheet(
                        employeeIds: ids,
                        groupName: team.name,
                        businessId: widget.businessId,
                      ),
                    ),
                  );
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: CkColors.success500.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: CkColors.success500.withValues(alpha: 0.25),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedLocation01,
                        size: 16,
                        color: CkColors.success500,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Ver GPS del grupo en vivo',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: CkColors.success500,
                        ),
                      ),
                      Spacer(),
                      Icon(
                        HugeIcons.strokeRoundedArrowRight01,
                        size: 16,
                        color: CkColors.success500,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          // Members
          if (team.members.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Column(
                children: [
                  Icon(
                    HugeIcons.strokeRoundedUserAdd01,
                    size: 44,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Sin miembros aún',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Agrega personas a este grupo',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.38,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 6),
                itemCount: team.members.length,
                separatorBuilder: (context, i) => Divider(
                  height: 1,
                  indent: 72,
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.4,
                  ),
                ),
                itemBuilder: (_, i) {
                  final member = team.members[i];
                  final name = member.employee?.name ?? 'Empleado';
                  final imageUrl = member.employee?.profileImage;
                  final isLeader = member.role == 'leader';
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    leading: CircleAvatar(
                      radius: 22,
                      backgroundImage: _isValidUrl(imageUrl)
                          ? NetworkImage(imageUrl!)
                          : null,
                      backgroundColor: isLeader
                          ? CkColors.warning500.withValues(alpha: 0.15)
                          : theme.colorScheme.primaryContainer,
                      child: !_isValidUrl(imageUrl)
                          ? Text(
                              name.isNotEmpty ? name[0].toUpperCase() : '?',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: isLeader
                                    ? CkColors.warning500
                                    : theme.colorScheme.onPrimaryContainer,
                              ),
                            )
                          : null,
                    ),
                    title: Text(
                      name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Container(
                      margin: const EdgeInsets.only(top: 3),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isLeader
                            ? CkColors.warning500.withValues(alpha: 0.12)
                            : theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isLeader
                                ? HugeIcons.strokeRoundedStar
                                : HugeIcons.strokeRoundedUser,
                            size: 11,
                            color: isLeader
                                ? CkColors.warning500
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isLeader ? 'Líder' : 'Miembro',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isLeader
                                  ? CkColors.warning500
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        HugeIcons.strokeRoundedUserRemove01,
                        color: theme.colorScheme.error.withValues(alpha: 0.7),
                        size: 20,
                      ),
                      tooltip: 'Remover',
                      onPressed: () => _removeMember(member.employeeId),
                    ),
                  );
                },
              ),
            ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          // Add member button
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              16 + MediaQuery.of(context).padding.bottom,
            ),
            child: SizedBox(
              width: double.infinity,
              child: AppButton.primary(
                text: 'Agregar miembro',
                icon: HugeIcons.strokeRoundedUserAdd01,
                onPressed: _openAddMember,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Add Member Sheet — searchable employee picker
// ─────────────────────────────────────────────────────────────────────────────
class _AddMemberSheet extends StatefulWidget {
  final int teamId;
  final int businessId;
  final List<int> existingMemberIds;

  const _AddMemberSheet({
    required this.teamId,
    required this.businessId,
    required this.existingMemberIds,
  });

  @override
  State<_AddMemberSheet> createState() => _AddMemberSheetState();
}

class _AddMemberSheetState extends State<_AddMemberSheet> {
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _all = [];
  List<Map<String, dynamic>> _filtered = [];
  int? _selectedId;
  String _role = 'member';
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadEmployees();
    _searchCtrl.addListener(_filter);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    try {
      final res = await Supabase.instance.client
          .from('employees')
          .select('id, name, image, role, status')
          .eq('business_id', widget.businessId)
          .order('name');
      if (mounted) {
        final all = List<Map<String, dynamic>>.from(res)
            .where(
              (e) =>
                  !widget.existingMemberIds.contains((e['id'] as num).toInt()),
            )
            .toList();
        setState(() {
          _all = all;
          _filtered = List.from(all);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _filter() {
    final q = _searchCtrl.text.toLowerCase().trim();
    setState(() {
      _filtered = q.isEmpty
          ? List.from(_all)
          : _all
                .where(
                  (e) => (e['name'] ?? '').toString().toLowerCase().contains(q),
                )
                .toList();
    });
  }

  Future<void> _add() async {
    if (_selectedId == null) return;
    setState(() => _saving = true);
    final ok = await context.read<TeamsProvider>().addMember(
      widget.teamId,
      _selectedId!,
      _role,
    );
    if (ok && mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Miembro agregado al grupo'),
          duration: Duration(seconds: 2),
        ),
      );
    } else if (mounted) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Error al agregar miembro'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 14, bottom: 16),
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Title
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: CkColors.success500.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedUserAdd01,
                    color: CkColors.success500,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Agregar miembro al grupo',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          // Search
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: AppInput.text(
              controller: _searchCtrl,
              placeholder: 'Buscar empleado…',
            ),
          ),
          // Role picker
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: Row(
              children: [
                Text(
                  'Rol:',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 10),
                _RoleChip(
                  label: 'Miembro',
                  icon: HugeIcons.strokeRoundedUser,
                  selected: _role == 'member',
                  color: theme.colorScheme.primary,
                  onTap: () => setState(() => _role = 'member'),
                ),
                const SizedBox(width: 8),
                _RoleChip(
                  label: 'Líder',
                  icon: HugeIcons.strokeRoundedStar,
                  selected: _role == 'leader',
                  color: CkColors.warning500,
                  onTap: () => setState(() => _role = 'leader'),
                ),
              ],
            ),
          ),
          // Employee list
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: CircularProgressIndicator(),
            )
          else if (_filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                _all.isEmpty
                    ? 'Todos los empleados ya están en este grupo'
                    : 'Sin resultados',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _filtered.length,
                itemBuilder: (_, i) {
                  final emp = _filtered[i];
                  final id = (emp['id'] as num).toInt();
                  final name = (emp['name'] ?? '').toString();
                  final imageUrl = (emp['image'] ?? '').toString();
                  final empRole = (emp['role'] ?? 'Colaborador').toString();
                  final isSelected = _selectedId == id;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? CkColors.success500.withValues(alpha: 0.08)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: isSelected
                          ? Border.all(
                              color: const Color(
                                0xFF22C55E,
                              ).withValues(alpha: 0.30),
                            )
                          : Border.all(color: Colors.transparent),
                    ),
                    child: ListTile(
                      onTap: () =>
                          setState(() => _selectedId = isSelected ? null : id),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      leading: CircleAvatar(
                        radius: 20,
                        backgroundImage: _isValidUrl(imageUrl)
                            ? NetworkImage(imageUrl)
                            : null,
                        backgroundColor: theme.colorScheme.primaryContainer,
                        child: !_isValidUrl(imageUrl)
                            ? Text(
                                name.isNotEmpty ? name[0].toUpperCase() : '?',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              )
                            : null,
                      ),
                      title: Text(
                        name,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        empRole,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: isSelected
                          ? const Icon(
                              HugeIcons.strokeRoundedCheckmarkCircle01,
                              color: CkColors.success500,
                            )
                          : null,
                    ),
                  );
                },
              ),
            ),
          // Add button
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              20 + MediaQuery.of(context).padding.bottom,
            ),
            child: SizedBox(
              width: double.infinity,
              child: AppButton.primary(
                text: 'Agregar al grupo',
                icon: HugeIcons.strokeRoundedUserAdd01,
                isLoading: _saving,
                onPressed: (_saving || _selectedId == null) ? null : _add,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Role Chip — used in add-member sheet
// ─────────────────────────────────────────────────────────────────────────────
class _RoleChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _RoleChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.12)
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(50),
          border: Border.all(
            color: selected ? color : theme.colorScheme.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: selected ? color : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? color : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Mini task count badge
// ─────────────────────────────────────────────────────────────────────────────
class _MiniTaskCount extends StatelessWidget {
  final int count;
  final Color color;

  const _MiniTaskCount({required this.count, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Mini Task Card
// ─────────────────────────────────────────────────────────────────────────────
class _MiniTaskCard extends StatelessWidget {
  final Task task;
  final ThemeData theme;
  final bool dropHighlight;

  const _MiniTaskCard({
    required this.task,
    required this.theme,
    this.dropHighlight = false,
  });

  Color _priorityColor() {
    switch (task.priority) {
      case 'urgent':
        return CkColors.error500;
      case 'high':
        return CkColors.warning500;
      case 'medium':
        return CkColors.success500;
      default:
        return CkColors.neutral500;
    }
  }

  String _statusLabel() {
    switch (task.status) {
      case 'in_progress':
        return 'En progreso';
      case 'pending':
        return 'Por asignar';
      default:
        return task.status;
    }
  }

  String _priorityLabel() {
    switch (task.priority) {
      case 'urgent':
        return 'Urgente';
      case 'high':
        return 'Alta';
      case 'medium':
        return 'Media';
      default:
        return 'Baja';
    }
  }

  String _dueLabel() {
    if (task.dueDate == null) return 'Sin fecha';
    final due = task.dueDate!;
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final sameDay =
        due.year == now.year && due.month == now.month && due.day == now.day;
    final isTomorrow =
        due.year == tomorrow.year &&
        due.month == tomorrow.month &&
        due.day == tomorrow.day;
    if (sameDay)
      return 'Hoy ${due.hour.toString().padLeft(2, '0')}:${due.minute.toString().padLeft(2, '0')}';
    if (isTomorrow)
      return 'Mañana ${due.hour.toString().padLeft(2, '0')}:${due.minute.toString().padLeft(2, '0')}';
    return '${due.day}/${due.month}/${due.year}';
  }

  @override
  Widget build(BuildContext context) {
    final color = _priorityColor();
    final hasAssignee = task.assignments.isNotEmpty;
    final assignee = hasAssignee ? task.assignments.first.employee : null;
    final assigneeName = assignee?.name ?? 'Sin asignar';
    final assigneeImage = assignee?.profileImage ?? '';
    final assigneeInitial = assigneeName.isNotEmpty
        ? assigneeName.substring(0, 1).toUpperCase()
        : '?';

    return Container(
      width: 232,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dropHighlight ? 0.14 : 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: dropHighlight ? 0.38 : 0.18),
          width: dropHighlight ? 1.6 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: dropHighlight ? 0.13 : 0.06),
            blurRadius: dropHighlight ? 14 : 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundImage: _isValidUrl(assigneeImage)
                    ? NetworkImage(assigneeImage)
                    : null,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: !_isValidUrl(assigneeImage)
                    ? Text(
                        assigneeInitial,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  assigneeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: color.withValues(alpha: 0.18)),
                ),
                child: Text(
                  _priorityLabel(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            task.title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if ((task.description ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              task.description!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.25,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                HugeIcons.strokeRoundedTime01,
                size: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _dueLabel(),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: color.withValues(alpha: 0.18)),
                ),
                child: Text(
                  _statusLabel(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.7,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.85,
                    ),
                  ),
                ),
                child: Text(
                  '#${task.id}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _OpsWorkStage { unassigned, assigned, inProgress }

// ─────────────────────────────────────────────────────────────────────────────
// Nav Card — tappable card que abre una sección en modal/página
// ─────────────────────────────────────────────────────────────────────────────
class _OpsNavCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int? badge;
  final Color? badgeColor;

  const _OpsNavCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badge,
    this.badgeColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.24)),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (badge != null)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (badgeColor ?? color).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$badge',
                  style: TextStyle(
                    color: badgeColor ?? color,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            Icon(
              HugeIcons.strokeRoundedArrowRight01,
              size: 18,
              color: color.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkStateTab extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _WorkStateTab({
    required this.label,
    required this.count,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? color.withValues(alpha: 0.11)
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.7,
                  ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? color.withValues(alpha: 0.30)
                  : theme.colorScheme.outlineVariant,
              width: selected ? 1.2 : 1,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.24),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// OPS Metric Tile — 2-column grid item for overview
// ─────────────────────────────────────────────────────────────────────────────
class _OpsMetricTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String value;
  final String label;

  const _OpsMetricTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: iconColor.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: iconColor.withValues(alpha: 0.24)),
        boxShadow: [
          BoxShadow(
            color: iconColor.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: iconColor.withValues(alpha: 0.22)),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 21,
                    height: 1.0,
                    fontWeight: FontWeight.w800,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// OPS Live Shifts Card — shows active shift count + avatars
// ─────────────────────────────────────────────────────────────────────────────
// ignore: unused_element
class _OpsLiveShiftsCard extends StatelessWidget {
  final WorkAttendanceProvider attendance;
  final List<Map<String, dynamic>> employees;

  const _OpsLiveShiftsCard({required this.attendance, required this.employees});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = attendance.activeSessions;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CkColors.success500.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: CkColors.success500.withValues(alpha: 0.24),
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.success500.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: CkColors.success500,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              active.isEmpty
                  ? 'Sin turnos activos ahora'
                  : '${active.length} turno${active.length != 1 ? 's' : ''} en curso',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (active.isNotEmpty) ...[
            const SizedBox(width: 8),
            SizedBox(
              height: 28,
              child: Row(
                children: [
                  for (int i = 0; i < active.length && i < 4; i++)
                    Builder(
                      builder: (ctx) {
                        final session = active[i];
                        final emp = employees.firstWhere(
                          (e) =>
                              (e['id'] as num?)?.toInt() == session.employeeId,
                          orElse: () => <String, dynamic>{},
                        );
                        final imageUrl = (emp['image'] ?? '').toString();
                        final name = (emp['name'] ?? '?').toString();
                        final initial = name.isNotEmpty
                            ? name[0].toUpperCase()
                            : '?';
                        return Transform.translate(
                          offset: Offset(i * -6.0, 0),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.colorScheme.surface,
                                width: 1.5,
                              ),
                            ),
                            child: CircleAvatar(
                              radius: 12,
                              backgroundImage: _isValidUrl(imageUrl)
                                  ? NetworkImage(imageUrl)
                                  : null,
                              backgroundColor:
                                  theme.colorScheme.primaryContainer,
                              child: !_isValidUrl(imageUrl)
                                  ? Text(
                                      initial,
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        color: theme
                                            .colorScheme
                                            .onPrimaryContainer,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// OPS Section Header — reusable title row
// ─────────────────────────────────────────────────────────────────────────────
class _OpsSectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;

  const _OpsSectionHeader({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.55,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: theme.colorScheme.primary),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Employee Grid Card — 2-column grid item replacing _EmployeeChip
// ─────────────────────────────────────────────────────────────────────────────
class _EmployeeGridCard extends StatelessWidget {
  final Map<String, dynamic> employee;
  final VoidCallback onTap;
  final bool draggable;
  final Future<void> Function(Task task)? onTaskDropped;

  const _EmployeeGridCard({
    required this.employee,
    required this.onTap,
    this.draggable = false,
    this.onTaskDropped,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (employee['name'] ?? '').toString();
    final imageUrl = (employee['image'] ?? '').toString();
    final isActive = _isActiveEmployeeStatus(employee['status']);
    final employeeId = (employee['id'] as num?)?.toInt();
    final initials = name.isNotEmpty ? name.substring(0, 1).toUpperCase() : '?';
    final shortName = name.trim().isEmpty
        ? 'Sin nombre'
        : name.trim().split(' ').first;

    final card = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 70,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: isActive
                          ? const [
                              CkColors.warning500,
                              CkColors.secondary500,
                              CkColors.info500,
                            ]
                          : [
                              theme.colorScheme.outline.withValues(alpha: 0.6),
                              theme.colorScheme.outlineVariant,
                            ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: CircleAvatar(
                    radius: 25,
                    backgroundImage: _isValidUrl(imageUrl)
                        ? NetworkImage(imageUrl)
                        : null,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: !_isValidUrl(imageUrl)
                        ? Text(
                            initials,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          )
                        : null,
                  ),
                ),
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: isActive
                          ? CkColors.success500
                          : theme.colorScheme.outline,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.colorScheme.surface,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              shortName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );

    Widget resolvedCard = card;

    if (isActive && onTaskDropped != null && employeeId != null) {
      resolvedCard = DragTarget<Task>(
        onWillAcceptWithDetails: (details) {
          final task = details.data;
          if (task.isCompleted || task.isCancelled) return false;
          return !task.assignments.any((a) => a.employeeId == employeeId);
        },
        onAcceptWithDetails: (details) => onTaskDropped!(details.data),
        builder: (context, candidates, rejected) {
          final hovering = candidates.isNotEmpty;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: hovering
                  ? Border.all(
                      color: CkColors.success500.withValues(alpha: 0.60),
                      width: 1.6,
                    )
                  : null,
              color: hovering
                  ? CkColors.success500.withValues(alpha: 0.06)
                  : Colors.transparent,
            ),
            child: card,
          );
        },
      );
    }

    if (!draggable || !isActive) return resolvedCard;

    return Draggable<Map<String, dynamic>>(
      data: employee,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 74, child: Opacity(opacity: 0.95, child: card)),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: resolvedCard),
      child: resolvedCard,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Team List Row — replaces _TeamChip
// ─────────────────────────────────────────────────────────────────────────────
class _TeamListRow extends StatelessWidget {
  final Team team;
  final int businessId;
  final TeamsProvider teamsProvider;
  final Future<void> Function(Map<String, dynamic> employee)? onEmployeeDropped;

  const _TeamListRow({
    required this.team,
    required this.businessId,
    required this.teamsProvider,
    this.onEmployeeDropped,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const color = CkColors.success500;
    return DragTarget<Object>(
      onWillAcceptWithDetails: (details) {
        final employee = _normalizeEmployeeDragData(details.data);
        if (employee == null) return false;
        final employeeId = _asInt(employee['id']);
        if (employeeId == null) return false;
        if (!_isActiveEmployeeStatus(employee['status'])) return false;
        return !team.members.any((m) => m.employeeId == employeeId);
      },
      onAcceptWithDetails: (details) async {
        final employee = _normalizeEmployeeDragData(details.data);
        if (employee == null) return;
        if (onEmployeeDropped != null) {
          await onEmployeeDropped!(employee);
        }
      },
      builder: (context, candidates, rejected) {
        final isHovering = candidates.isNotEmpty;
        return GestureDetector(
          onTap: () => showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            useRootNavigator: true,
            backgroundColor: Theme.of(context).colorScheme.surface,
            builder: (_) => ChangeNotifierProvider.value(
              value: teamsProvider,
              child: _TeamDetailSheet(team: team, businessId: businessId),
            ),
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isHovering ? 0.12 : 0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: color.withValues(alpha: isHovering ? 0.50 : 0.20),
                width: isHovering ? 1.6 : 1,
              ),
              boxShadow: isHovering
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.16),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedUserGroup,
                    size: 18,
                    color: color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        team.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        isHovering
                            ? 'Suelta para agregar empleado'
                            : '${team.memberCount} miembro${team.memberCount != 1 ? 's' : ''}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    final ids = team.members.map((m) => m.employeeId).toList();
                    if (ids.isEmpty) return;
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      useRootNavigator: true,
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      builder: (_) => DraggableScrollableSheet(
                        initialChildSize: 0.85,
                        minChildSize: 0.5,
                        maxChildSize: 0.95,
                        builder: (_, sc) => GroupGpsSheet(
                          employeeIds: ids,
                          groupName: team.name,
                          businessId: businessId,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    margin: const EdgeInsets.only(right: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedLocation01,
                      size: 16,
                      color: color,
                    ),
                  ),
                ),
                const Icon(HugeIcons.strokeRoundedArrowRight01, size: 20, color: color),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _WorkColumn extends StatelessWidget {
  final String title;
  final Color color;
  final _WorkLane lane;
  final List<Task> tasks;
  final int businessId;

  const _WorkColumn({
    required this.title,
    required this.color,
    required this.lane,
    required this.tasks,
    required this.businessId,
  });

  bool _canDrop(Task task) {
    if (task.isCompleted || task.isCancelled) return false;
    if (lane == _WorkLane.inProgress) {
      // In-progress tasks must have at least one assignee.
      return task.assignments.isNotEmpty;
    }
    return true;
  }

  bool _isAlreadyInLane(Task task) {
    switch (lane) {
      case _WorkLane.unassigned:
        return task.status == 'pending' && task.assignments.isEmpty;
      case _WorkLane.assigned:
        return task.status == 'pending' && task.assignments.isNotEmpty;
      case _WorkLane.inProgress:
        return task.status == 'in_progress';
    }
  }

  Future<void> _handleDrop(BuildContext context, Task task) async {
    if (_isAlreadyInLane(task)) return;

    final provider = context.read<TasksProvider>();

    if (lane == _WorkLane.inProgress) {
      if (task.assignments.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Asigna un empleado antes de iniciar.')),
        );
        return;
      }
      final ok = await provider.updateTaskStatus(task.id, 'in_progress');
      if (context.mounted && !ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo mover la tarea.')),
        );
      }
      return;
    }

    // Both "Por asignar" and "Asignado" belong to pending status.
    if (task.status != 'pending') {
      final moved = await provider.updateTaskStatus(task.id, 'pending');
      if (!moved) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No se pudo mover la tarea.')),
          );
        }
        return;
      }
    }

    if (lane == _WorkLane.unassigned && task.assignments.isNotEmpty) {
      bool anyFailed = false;
      for (final a in task.assignments) {
        final ok = await provider.removeAssignment(task.id, a.employeeId);
        if (!ok) anyFailed = true;
      }
      if (context.mounted && anyFailed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudieron quitar algunas asignaciones.'),
          ),
        );
      }
      return;
    }

    if (lane == _WorkLane.assigned && task.assignments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Asigna un empleado para dejarla en Asignado.'),
        ),
      );
    }
  }

  Future<void> _assignEmployeeToTask(
    BuildContext context,
    Task task,
    Map<String, dynamic> employee,
  ) async {
    final employeeId = _asInt(employee['id']);
    if (employeeId == null) return;

    final provider = context.read<TasksProvider>();
    final ok = await provider.assignTask(task.id, employeeId);
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Trabajador asignado al trabajo'
              : (provider.error ?? 'No se pudo asignar el trabajador'),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DragTarget<Task>(
      onWillAcceptWithDetails: (details) => _canDrop(details.data),
      onAcceptWithDetails: (details) => _handleDrop(context, details.data),
      builder: (context, candidateItems, rejectedItems) {
        final bool isHovering = candidateItems.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 256,
          decoration: BoxDecoration(
            color: color.withValues(alpha: isHovering ? 0.10 : 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: color.withValues(alpha: isHovering ? 0.36 : 0.18),
              width: isHovering ? 1.6 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: isHovering ? 0.12 : 0.06),
                blurRadius: isHovering ? 14 : 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(height: 3.5, color: color),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          title,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${tasks.length}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (tasks.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: Text(
                          isHovering
                              ? 'Suelta aqui para mover'
                              : 'Sin trabajos en esta etapa',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      ...tasks.take(5).map((task) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: DragTarget<Object>(
                            onWillAcceptWithDetails: (details) {
                              final employee = _normalizeEmployeeDragData(
                                details.data,
                              );
                              if (employee == null) return false;
                              final id = _asInt(employee['id']);
                              if (id == null) return false;
                              return !task.assignments.any(
                                (a) => a.employeeId == id,
                              );
                            },
                            onAcceptWithDetails: (details) {
                              final employee = _normalizeEmployeeDragData(
                                details.data,
                              );
                              if (employee == null) return;
                              _assignEmployeeToTask(context, task, employee);
                            },
                            builder: (context, candidates, rejected) {
                              final highlight = candidates.isNotEmpty;
                              return Draggable<Task>(
                                data: task,
                                feedback: Material(
                                  color: Colors.transparent,
                                  child: Opacity(
                                    opacity: 0.95,
                                    child: _MiniTaskCard(
                                      task: task,
                                      theme: theme,
                                      dropHighlight: highlight,
                                    ),
                                  ),
                                ),
                                childWhenDragging: Opacity(
                                  opacity: 0.35,
                                  child: _MiniTaskCard(
                                    task: task,
                                    theme: theme,
                                    dropHighlight: highlight,
                                  ),
                                ),
                                child: GestureDetector(
                                  onTap: () {
                                    final tasksProvider = context
                                        .read<TasksProvider>();
                                    TaskDetailSheet.show(
                                      context,
                                      task: task,
                                      businessId: businessId,
                                      provider: tasksProvider,
                                    );
                                  },
                                  onLongPress: () async {
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text('Eliminar tarea'),
                                        content: Text(
                                          '¿Deseas eliminar "${task.title}"?',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(ctx, false),
                                            child: const Text('Cancelar'),
                                          ),
                                          FilledButton(
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  CkColors.error700,
                                            ),
                                            onPressed: () =>
                                                Navigator.pop(ctx, true),
                                            child: const Text('Eliminar'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed == true && context.mounted) {
                                      final ok = await context
                                          .read<TasksProvider>()
                                          .deleteTask(task.id);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              ok
                                                  ? 'Tarea eliminada'
                                                  : 'No se pudo eliminar la tarea',
                                            ),
                                            duration: const Duration(
                                              seconds: 2,
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  },
                                  child: _MiniTaskCard(
                                    task: task,
                                    theme: theme,
                                    dropHighlight: highlight,
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      }),
                    if (tasks.length > 5)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Mostrando 5 de ${tasks.length}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

enum _WorkLane { unassigned, assigned, inProgress }

// ─────────────────────────────────────────────────────────────────────────────
// Employee Action Sheet — tap employee chip to open
// ─────────────────────────────────────────────────────────────────────────────
class _EmployeeActionSheet extends StatefulWidget {
  final Map<String, dynamic> employee;
  final int businessId;
  final int employeeId;
  final VoidCallback? onChanged;

  const _EmployeeActionSheet({
    required this.employee,
    required this.businessId,
    required this.employeeId,
    this.onChanged,
  });

  @override
  State<_EmployeeActionSheet> createState() => _EmployeeActionSheetState();
}

class _EmployeeActionSheetState extends State<_EmployeeActionSheet> {
  bool _toggling = false;

  Future<void> _toggleStatus() async {
    final isActive = (widget.employee['status'] ?? '') == 'Activo';
    final newStatus = isActive ? 'Suspendido' : 'Activo';
    final label = isActive ? 'suspender' : 'reactivar';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isActive ? 'Suspender empleado' : 'Reactivar empleado'),
        content: Text('¿Deseas $label a ${widget.employee['name']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: isActive
                ? FilledButton.styleFrom(backgroundColor: CkColors.error700)
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isActive ? 'Suspender' : 'Reactivar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _toggling = true);
    try {
      await Supabase.instance.client
          .from('employees')
          .update({'status': newStatus})
          .eq('id', widget.employeeId);
      widget.employee['status'] = newStatus;
      if (mounted) {
        widget.onChanged?.call();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isActive ? '⏸ Empleado suspendido' : '✅ Empleado reactivado',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _toggling = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: CkColors.error700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (widget.employee['name'] ?? '').toString();
    final imageUrl = (widget.employee['image'] ?? '').toString();
    final role = (widget.employee['role'] ?? 'Colaborador').toString();
    final isActive = (widget.employee['status'] ?? '') == 'Activo';

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Avatar + name
          CircleAvatar(
            radius: 32,
            backgroundImage: _isValidUrl(imageUrl)
                ? NetworkImage(imageUrl)
                : null,
            backgroundColor: theme.colorScheme.primaryContainer,
            child: !_isValidUrl(imageUrl)
                ? Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          Text(
            name,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                role,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isActive
                      ? CkColors.success500.withValues(alpha: 0.12)
                      : CkColors.warning500.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  isActive ? 'Activo' : 'Suspendido',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: isActive
                        ? CkColors.success600
                        : CkColors.warning700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Action: Ver tareas
          ListTile(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: CkColors.warning500.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                HugeIcons.strokeRoundedTask01,
                color: CkColors.warning500,
                size: 20,
              ),
            ),
            title: const Text(
              'Ver mis tareas',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('Vista del empleado — tareas asignadas'),
            trailing: const Icon(HugeIcons.strokeRoundedArrowRight01),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EmployeeTaskViewPage(
                    employeeId: widget.employeeId,
                    businessId: widget.businessId,
                    employeeName: name,
                    employeeImageUrl: imageUrl.isNotEmpty ? imageUrl : null,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 4),

          // Action: Ver perfil
          ListTile(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                HugeIcons.strokeRoundedUser,
                color: theme.colorScheme.onPrimaryContainer,
                size: 20,
              ),
            ),
            title: const Text(
              'Ver perfil completo',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('Detalles, evaluaciones y rendimiento'),
            trailing: const Icon(HugeIcons.strokeRoundedArrowRight01),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onTap: () {
              Navigator.pop(context);
              showEmployeeDetailsSheet(
                context,
                businessId: widget.businessId,
                employeeId: widget.employeeId,
                employee: widget.employee,
              );
            },
          ),
          const SizedBox(height: 4),

          // Action: Editar
          ListTile(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                HugeIcons.strokeRoundedEdit01,
                color: theme.colorScheme.onSecondaryContainer,
                size: 20,
              ),
            ),
            title: const Text(
              'Editar empleado',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('Cambiar nombre, rol o foto'),
            trailing: const Icon(HugeIcons.strokeRoundedArrowRight01),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onTap: () {
              Navigator.pop(context);
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useRootNavigator: true,
                backgroundColor: Theme.of(context).colorScheme.surface,
                builder: (_) => _EditEmployeeSheet(
                  employee: widget.employee,
                  businessId: widget.businessId,
                  employeeId: widget.employeeId,
                  onSaved: widget.onChanged,
                ),
              );
            },
          ),
          const SizedBox(height: 4),

          // Action: Suspender / Reactivar
          ListTile(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isActive
                    ? CkColors.error500.withValues(alpha: 0.1)
                    : CkColors.success500.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: _toggling
                  ? const Padding(
                      padding: EdgeInsets.all(10),
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      isActive
                          ? HugeIcons.strokeRoundedPauseCircle
                          : HugeIcons.strokeRoundedPlayCircle,
                      color: isActive
                          ? CkColors.error700
                          : CkColors.success600,
                      size: 20,
                    ),
            ),
            title: Text(
              isActive ? 'Suspender empleado' : 'Reactivar empleado',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: isActive ? CkColors.error700 : CkColors.success600,
              ),
            ),
            subtitle: Text(
              isActive
                  ? 'El empleado no podrá iniciar sesión'
                  : 'Restaurar acceso al empleado',
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onTap: _toggling ? null : _toggleStatus,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Add Employee Bottom Sheet — with image upload
// ─────────────────────────────────────────────────────────────────────────────
class _AddEmployeeSheet extends StatefulWidget {
  final int businessId;
  final VoidCallback onCreated;

  const _AddEmployeeSheet({required this.businessId, required this.onCreated});

  @override
  State<_AddEmployeeSheet> createState() => _AddEmployeeSheetState();
}

class _AddEmployeeSheetState extends State<_AddEmployeeSheet> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  String _role = 'Colaborador';
  bool _saving = false;
  Uint8List? _imageBytes;
  String? _imageFileName;
  bool _pickingImage = false;
  bool _obscurePassword = true;

  static const _roles = [
    'Administrador',
    'Supervisor',
    'Vendedor',
    'Técnico',
    'Conductor',
    'Almacén',
    'Colaborador',
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    setState(() => _pickingImage = true);
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 600,
        maxHeight: 600,
        imageQuality: 80,
      );
      if (picked != null && mounted) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _imageBytes = bytes;
          _imageFileName = picked.name;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  Future<String?> _uploadImage() async {
    if (_imageBytes == null) return null;
    try {
      final ext = (_imageFileName ?? 'photo.jpg').split('.').last;
      final path =
          '${widget.businessId}/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await Supabase.instance.client.storage
          .from('employees')
          .uploadBinary(path, _imageBytes!);
      return Supabase.instance.client.storage
          .from('employees')
          .getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text.trim();

    setState(() => _saving = true);
    try {
      final imageUrl = await _uploadImage();

      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      final headers = {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

      http.Response response;

      if (email.isNotEmpty) {
        // Create employee + auth user in one backend call
        response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/employees/create-with-user'),
          headers: headers,
          body: jsonEncode({
            'business_id': widget.businessId,
            'name': name,
            'role': _role,
            'type': 'human',
            'status': 'Activo',
            'skills': '',
            'price': 0,
            'currency': 'USD',
            'frequency': 'monthly',
            if (imageUrl != null) 'image': imageUrl,
            'email': email,
            if (password.isNotEmpty) 'password': password,
            'auth_mode': password.isNotEmpty ? 'password' : 'invite',
          }),
        );
      } else {
        // No email — create employee record only
        response = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/employees/create'),
          headers: headers,
          body: jsonEncode({
            'business_id': widget.businessId,
            'name': name,
            'role': _role,
            'type': 'human',
            'status': 'Activo',
            'skills': '',
            'price': 0,
            'currency': 'USD',
            'frequency': 'monthly',
            if (imageUrl != null) 'image': imageUrl,
          }),
        );
      }

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['success'] == true) {
        if (mounted) {
          widget.onCreated();
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                email.isNotEmpty
                    ? '✅ Empleado creado y ${password.isNotEmpty ? 'contraseña asignada' : 'invitación enviada'}'
                    : '✅ Empleado creado',
              ),
              duration: const Duration(seconds: 3),
            ),
          );
        }
      } else {
        final errMsg = body['error']?.toString() ?? 'Error al crear empleado';
        if (mounted) {
          setState(() => _saving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('❌ $errMsg'),
              backgroundColor: CkColors.error700,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: CkColors.error700,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [CkColors.primary500, CkColors.primary700],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedUserAdd01,
                      color: CkColors.neutral0,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nueva persona',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Agrega un miembro a tu equipo',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Photo picker
              Center(
                child: GestureDetector(
                  onTap: _pickingImage ? null : _pickImage,
                  child: Stack(
                    children: [
                      Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: theme.colorScheme.primaryContainer,
                          image: _imageBytes != null
                              ? DecorationImage(
                                  image: MemoryImage(_imageBytes!),
                                  fit: BoxFit.cover,
                                )
                              : null,
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                            width: 2,
                          ),
                        ),
                        child: _imageBytes == null
                            ? Icon(
                                HugeIcons.strokeRoundedUser,
                                size: 40,
                                color: theme.colorScheme.onPrimaryContainer,
                              )
                            : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: theme.colorScheme.surface,
                              width: 2,
                            ),
                          ),
                          child: _pickingImage
                              ? const Padding(
                                  padding: EdgeInsets.all(5),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: CkColors.neutral0,
                                  ),
                                )
                              : const Icon(
                                  HugeIcons.strokeRoundedCamera01,
                                  color: CkColors.neutral0,
                                  size: 14,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: Text(
                  'Toca para subir foto',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Name
              AppLabel(
                text: 'Nombre completo',
                isRequired: true,
                child: AppInput.text(
                  controller: _nameCtrl,
                  placeholder: 'Ej. María García',
                ),
              ),
              const SizedBox(height: 14),

              // Role chips
              AppLabel(
                text: 'Cargo',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _roles.map((r) {
                    final selected = _role == r;
                    return GestureDetector(
                      onTap: () => setState(() => _role = r),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? CkColors.secondary500
                              : theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(50),
                          border: Border.all(
                            color: selected
                                ? CkColors.secondary500
                                : theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: Text(
                          r,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: selected
                                ? CkColors.neutral0
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),

              // Email (optional — used to invite the employee)
              AppLabel(
                text: 'Email de acceso (opcional)',
                child: AppInput.text(
                  controller: _emailCtrl,
                  placeholder: 'empleado@empresa.com',
                  keyboardType: TextInputType.emailAddress,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Si ingresas un email y contraseña, el empleado recibirá una invitación y podrá iniciar sesión.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),

              // Password — only shown when an email has been entered
              if (_emailCtrl.text.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                AppLabel(
                  text: 'Contraseña inicial',
                  isRequired: true,
                  child: TextFormField(
                    controller: _passwordCtrl,
                    obscureText: _obscurePassword,
                    style: theme.textTheme.bodyMedium,
                    decoration: InputDecoration(
                      hintText: 'Mín. 8 caracteres',
                      hintStyle: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? HugeIcons.strokeRoundedViewOff
                              : HugeIcons.strokeRoundedEye,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                      filled: true,
                      fillColor: theme.colorScheme.surfaceContainerHighest,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: theme.colorScheme.primary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'El empleado podrá cambiar su contraseña después.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 24),

              // Buttons
              Row(
                children: [
                  Expanded(
                    child: AppButton.outline(
                      text: 'Cancelar',
                      onPressed: _saving ? null : () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppButton.primary(
                      text: 'Agregar',
                      icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                      isLoading: _saving,
                      onPressed: _saving ? null : _save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Create Team Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────
class _CreateTeamSheet extends StatefulWidget {
  final int businessId;

  const _CreateTeamSheet({required this.businessId});

  @override
  State<_CreateTeamSheet> createState() => _CreateTeamSheetState();
}

class _CreateTeamSheetState extends State<_CreateTeamSheet> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    final ok = await context.read<TeamsProvider>().createTeam(
      widget.businessId,
      name,
      _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
    );
    if (mounted) {
      if (ok) {
        Navigator.pop(context);
      } else {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: CkColors.success500.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedUserAdd01,
                    color: CkColors.success500,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Nuevo grupo',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            AppLabel(
              text: 'Nombre del grupo',
              isRequired: true,
              child: AppInput.text(
                controller: _nameCtrl,
                placeholder: 'Ej. Equipo de ventas',
              ),
            ),
            const SizedBox(height: 14),
            AppLabel(
              text: 'Descripción (opcional)',
              child: AppInput.area(
                controller: _descCtrl,
                placeholder: '¿Qué hace este grupo?',
                minLines: 2,
                maxLines: 4,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: AppButton.outline(
                    text: 'Cancelar',
                    onPressed: _saving ? null : () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton.primary(
                    text: 'Crear grupo',
                    icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                    isLoading: _saving,
                    onPressed: _saving ? null : _save,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Create Task Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────
class _CreateTaskSheet extends StatefulWidget {
  final int businessId;

  const _CreateTaskSheet({required this.businessId});

  @override
  State<_CreateTaskSheet> createState() => _CreateTaskSheetState();
}

class _CreateTaskSheetState extends State<_CreateTaskSheet> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _priority = 'medium';
  bool _saving = false;

  List<Map<String, dynamic>> _employees = [];
  final List<int> _assignedIds = [];
  bool _loadingEmployees = true;

  List<Team> _teams = [];
  int? _selectedTeamId;
  bool _loadingTeams = true;

  static const _priorities = [
    ('low', '⚪ Baja', CkColors.neutral500),
    ('medium', '🟢 Media', CkColors.success500),
    ('high', '🟡 Alta', CkColors.warning500),
    ('urgent', '🔴 Urgente', CkColors.error500),
  ];

  @override
  void initState() {
    super.initState();
    _loadEmployees();
    _loadTeams();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    try {
      final res = await Supabase.instance.client
          .from('employees')
          .select('id, name, image')
          .eq('business_id', widget.businessId)
          .eq('status', 'Activo')
          .order('name');
      if (mounted) {
        setState(() {
          _employees = List<Map<String, dynamic>>.from(res);
          _loadingEmployees = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingEmployees = false);
    }
  }

  Future<void> _loadTeams() async {
    try {
      final teams = context.read<TeamsProvider>().teams;
      if (mounted) {
        setState(() {
          _teams = teams;
          _loadingTeams = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingTeams = false);
    }
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    setState(() => _saving = true);
    final provider = context.read<TasksProvider>();
    final task = await provider.createTask(
      businessId: widget.businessId,
      title: title,
      description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
      priority: _priority,
      teamId: _selectedTeamId,
    );
    if (task == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.error ?? 'Error al crear la tarea'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
      setState(() => _saving = false);
      return;
    }

    if (_assignedIds.isNotEmpty) {
      final failed = <int>[];
      for (final empId in _assignedIds) {
        final ok = await provider.assignTask(task.id, empId);
        if (!ok) failed.add(empId);
      }

      if (failed.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              provider.error ??
                  'La tarea se creo, pero no se pudo asignar a ${failed.length} empleado(s).',
            ),
            duration: const Duration(seconds: 4),
          ),
        );
        setState(() => _saving = false);
        return;
      }
    }

    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: CkColors.warning500.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedTaskAdd01,
                      color: CkColors.warning500,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Nueva tarea',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              AppLabel(
                text: 'Título de la tarea',
                isRequired: true,
                child: AppInput.text(
                  controller: _titleCtrl,
                  placeholder: 'Ej. Revisar inventario',
                ),
              ),
              const SizedBox(height: 14),

              AppLabel(
                text: 'Descripción (opcional)',
                child: AppInput.area(
                  controller: _descCtrl,
                  placeholder: 'Detalles de la tarea…',
                  minLines: 2,
                  maxLines: 4,
                ),
              ),
              const SizedBox(height: 14),

              // Priority chips
              AppLabel(
                text: 'Prioridad',
                child: Row(
                  children: _priorities.map((p) {
                    final isSelected = _priority == p.$1;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _priority = p.$1),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? p.$3.withValues(alpha: 0.15)
                                : theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(50),
                            border: Border.all(
                              color: isSelected
                                  ? p.$3
                                  : theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: Text(
                            p.$2,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? p.$3
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),

              // Assign to team
              AppLabel(
                text: 'Asignar a grupo (opcional)',
                child: _loadingTeams
                    ? const SizedBox(
                        height: 2,
                        child: LinearProgressIndicator(),
                      )
                    : _teams.isEmpty
                    ? Text(
                        'Sin grupos creados',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            // "Ninguno" option
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => _selectedTeamId = null),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _selectedTeamId == null
                                        ? theme.colorScheme.primary.withValues(
                                            alpha: 0.12,
                                          )
                                        : theme
                                              .colorScheme
                                              .surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(50),
                                    border: Border.all(
                                      color: _selectedTeamId == null
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.outlineVariant,
                                    ),
                                  ),
                                  child: Text(
                                    'Ninguno',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: _selectedTeamId == null
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: _selectedTeamId == null
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            ..._teams.map((t) {
                              const teamColor = CkColors.success500;
                              final isSelected = _selectedTeamId == t.id;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: GestureDetector(
                                  onTap: () => setState(
                                    () => _selectedTeamId = isSelected
                                        ? null
                                        : t.id,
                                  ),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    padding: const EdgeInsets.only(
                                      left: 8,
                                      right: 12,
                                      top: 7,
                                      bottom: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? teamColor.withValues(alpha: 0.12)
                                          : theme
                                                .colorScheme
                                                .surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(50),
                                      border: Border.all(
                                        color: isSelected
                                            ? teamColor
                                            : theme.colorScheme.outlineVariant,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          HugeIcons.strokeRoundedUserGroup,
                                          size: 14,
                                          color: isSelected
                                              ? teamColor
                                              : theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          t.name,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: isSelected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: isSelected
                                                ? teamColor
                                                : theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                          ),
                                        ),
                                        if (t.memberCount > 0) ...[
                                          const SizedBox(width: 4),
                                          Text(
                                            '· ${t.memberCount}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isSelected
                                                  ? teamColor.withValues(
                                                      alpha: 0.7,
                                                    )
                                                  : theme
                                                        .colorScheme
                                                        .onSurfaceVariant
                                                        .withValues(alpha: 0.6),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 14),

              // Assign to employees
              AppLabel(
                text: 'Asignar a personas (opcional)',
                child: _loadingEmployees
                    ? const SizedBox(
                        height: 2,
                        child: LinearProgressIndicator(),
                      )
                    : _employees.isEmpty
                    ? Text(
                        'Sin empleados activos',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _employees.map((emp) {
                            final id = (emp['id'] as num).toInt();
                            final name = (emp['name'] ?? '').toString();
                            final img = (emp['image'] ?? '').toString();
                            final initials = name.isNotEmpty
                                ? name.substring(0, 1).toUpperCase()
                                : '?';
                            final isSelected = _assignedIds.contains(id);
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: () => setState(() {
                                  if (isSelected) {
                                    _assignedIds.remove(id);
                                  } else {
                                    _assignedIds.add(id);
                                  }
                                }),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  padding: const EdgeInsets.only(
                                    left: 4,
                                    right: 10,
                                    top: 4,
                                    bottom: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? CkColors.warning500
                                        : theme
                                              .colorScheme
                                              .surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(50),
                                    border: Border.all(
                                      color: isSelected
                                          ? CkColors.warning500
                                          : theme.colorScheme.outlineVariant,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CircleAvatar(
                                        radius: 12,
                                        backgroundImage: _isValidUrl(img)
                                            ? NetworkImage(img)
                                            : null,
                                        backgroundColor: isSelected
                                            ? CkColors.neutral0.withValues(
                                                alpha: 0.3,
                                              )
                                            : theme
                                                  .colorScheme
                                                  .primaryContainer,
                                        child: !_isValidUrl(img)
                                            ? Text(
                                                initials,
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.w700,
                                                  color: isSelected
                                                      ? CkColors.warning500
                                                      : theme
                                                            .colorScheme
                                                            .onPrimaryContainer,
                                                ),
                                              )
                                            : null,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        name,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: isSelected
                                              ? CkColors.neutral0
                                              : theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
              ),
              const SizedBox(height: 24),

              Row(
                children: [
                  Expanded(
                    child: AppButton.outline(
                      text: 'Cancelar',
                      onPressed: _saving ? null : () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppButton.primary(
                      text: 'Crear tarea',
                      icon: HugeIcons.strokeRoundedTaskAdd01,
                      isLoading: _saving,
                      onPressed: _saving ? null : _save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Edit Employee Bottom Sheet
// ─────────────────────────────────────────────────────────────────────────────
class _EditEmployeeSheet extends StatefulWidget {
  final Map<String, dynamic> employee;
  final int businessId;
  final int employeeId;
  final VoidCallback? onSaved;

  const _EditEmployeeSheet({
    required this.employee,
    required this.businessId,
    required this.employeeId,
    this.onSaved,
  });

  @override
  State<_EditEmployeeSheet> createState() => _EditEmployeeSheetState();
}

class _EditEmployeeSheetState extends State<_EditEmployeeSheet> {
  late final TextEditingController _nameCtrl;
  late String _role;
  bool _saving = false;
  Uint8List? _imageBytes;
  String? _imageFileName;
  bool _pickingImage = false;

  static const _roles = [
    'Administrador',
    'Supervisor',
    'Vendedor',
    'Técnico',
    'Conductor',
    'Almacén',
    'Colaborador',
  ];

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: (widget.employee['name'] ?? '').toString(),
    );
    _role = (widget.employee['role'] ?? 'Colaborador').toString();
    if (!_roles.contains(_role)) _role = 'Colaborador';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    setState(() => _pickingImage = true);
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 600,
        maxHeight: 600,
        imageQuality: 80,
      );
      if (picked != null && mounted) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _imageBytes = bytes;
          _imageFileName = picked.name;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  Future<String?> _uploadImage() async {
    if (_imageBytes == null) return null;
    try {
      final ext = (_imageFileName ?? 'photo.jpg').split('.').last;
      final path =
          '${widget.businessId}/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await Supabase.instance.client.storage
          .from('employees')
          .uploadBinary(path, _imageBytes!);
      return Supabase.instance.client.storage
          .from('employees')
          .getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    setState(() => _saving = true);
    try {
      String? newImageUrl;
      if (_imageBytes != null) {
        newImageUrl = await _uploadImage();
      }
      final updates = <String, dynamic>{
        'name': name,
        'role': _role,
        if (newImageUrl != null) 'image': newImageUrl,
      };
      await Supabase.instance.client
          .from('employees')
          .update(updates)
          .eq('id', widget.employeeId);
      // Update local map so parent rebuilds correctly
      widget.employee['name'] = name;
      widget.employee['role'] = _role;
      if (newImageUrl != null) widget.employee['image'] = newImageUrl;
      if (mounted) {
        widget.onSaved?.call();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Empleado actualizado'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: CkColors.error700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final existingImageUrl = (widget.employee['image'] ?? '').toString();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Editar empleado',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),

            // Avatar picker
            Center(
              child: GestureDetector(
                onTap: _pickingImage ? null : _pickImage,
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundImage: _imageBytes != null
                          ? MemoryImage(_imageBytes!)
                          : (_isValidUrl(existingImageUrl)
                                    ? NetworkImage(existingImageUrl)
                                    : null)
                                as ImageProvider?,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child:
                          (_imageBytes == null &&
                              !_isValidUrl(existingImageUrl))
                          ? Text(
                              _nameCtrl.text.isNotEmpty
                                  ? _nameCtrl.text[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : null,
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.surface,
                            width: 2,
                          ),
                        ),
                        child: _pickingImage
                            ? const Padding(
                                padding: EdgeInsets.all(4),
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                  color: CkColors.neutral0,
                                ),
                              )
                            : const Icon(
                                HugeIcons.strokeRoundedCamera01,
                                size: 12,
                                color: CkColors.neutral0,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Name
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: 'Nombre',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),

            // Role
            DropdownButtonFormField<String>(
              initialValue: _role,
              decoration: InputDecoration(
                labelText: 'Rol',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                isDense: true,
              ),
              items: _roles
                  .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _role = v);
              },
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: CkColors.neutral0,
                        ),
                      )
                    : const Icon(HugeIcons.strokeRoundedFloppyDisk, size: 18),
                label: const Text('Guardar cambios'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Overview helpers
// ─────────────────────────────────────────────────────────────────────────────
// ignore: unused_element
class _TaskStatChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _TaskStatChip({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontSize: 10,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Shifts Management View — live board + history + approve/close
// ═════════════════════════════════════════════════════════════════════════════
class _ShiftsManagementView extends StatefulWidget {
  final int businessId;
  final List<Map<String, dynamic>> employees;

  const _ShiftsManagementView({
    required this.businessId,
    required this.employees,
  });

  @override
  State<_ShiftsManagementView> createState() => _ShiftsManagementViewState();
}

class _ShiftsManagementViewState extends State<_ShiftsManagementView> {
  int _historyPeriod = 7;
  int? _filterEmployeeId;
  List<WorkSession> _history = [];
  bool _historyLoading = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    if (!mounted) return;
    setState(() => _historyLoading = true);
    try {
      final provider = context.read<WorkAttendanceProvider>();
      final fromDate = DateTime.now()
          .subtract(Duration(days: _historyPeriod))
          .toIso8601String();
      final sessions = await provider.fetchHistory(
        businessId: widget.businessId,
        employeeId: _filterEmployeeId,
        fromDate: fromDate,
      );
      if (mounted) setState(() => _history = sessions);
    } finally {
      if (mounted) setState(() => _historyLoading = false);
    }
  }

  double _toHourly(double price, String freq) {
    switch (freq.toLowerCase()) {
      case 'hourly':
        return price;
      case 'daily':
        return price / 8;
      case 'weekly':
        return price / 40;
      case 'annual':
        return price / (160 * 12);
      default:
        return price / 160;
    }
  }

  String _fmtDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  String _fmtDateTime(DateTime dt) {
    final local = dt.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Consumer<WorkAttendanceProvider>(
      builder: (ctx, attendance, _) {
        final active = attendance.activeSessions;
        return CustomScrollView(
          slivers: [
            // Live board header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: CkColors.success500,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Ahora mismo — ${active.length} activo${active.length != 1 ? 's' : ''}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (active.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Text(
                    'Ningún empleado en turno ahora mismo.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),

            SliverList(
              delegate: SliverChildBuilderDelegate((ctx2, i) {
                final s = active[i];
                final emp = s.employee ?? {};
                final name = (emp['name'] as String?) ?? 'Empleado';
                final role = (emp['role'] as String?) ?? '';
                final image = emp['image'] as String?;
                final price = (emp['price'] as num?)?.toDouble() ?? 0;
                final freq = (emp['frequency'] as String?) ?? 'monthly';
                final currency = (emp['currency'] as String?) ?? 'USD';
                final hourly = _toHourly(price, freq);
                final cost = s.elapsed.inMinutes / 60.0 * hourly;
                final initials = name.isNotEmpty ? name[0].toUpperCase() : '?';

                return Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: CkColors.success500.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: CkColors.success500.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundImage: image != null
                            ? NetworkImage(image)
                            : null,
                        backgroundColor: theme.colorScheme.primaryContainer,
                        child: image == null
                            ? Text(
                                initials,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (role.isNotEmpty)
                              Text(
                                role,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            s.formattedElapsed,
                            style: const TextStyle(
                              color: CkColors.success500,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            '$currency \$${cost.toStringAsFixed(2)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(
                          HugeIcons.strokeRoundedLocation01,
                          color: CkColors.success500,
                          size: 20,
                        ),
                        tooltip: 'Ver GPS',
                        onPressed: () => showModalBottomSheet(
                          context: ctx2,
                          isScrollControlled: true,
                          useRootNavigator: true,
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.surface,
                          builder: (_) => DraggableScrollableSheet(
                            initialChildSize: 0.85,
                            minChildSize: 0.5,
                            maxChildSize: 0.95,
                            builder: (_, sc) => EmployeeGpsSheet(
                              employeeId: s.employeeId,
                              businessId: widget.businessId,
                              employeeName: name,
                              employeeImage: image,
                              employeeRole: role,
                            ),
                          ),
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: const Icon(
                          HugeIcons.strokeRoundedStopCircle,
                          color: CkColors.error500,
                          size: 20,
                        ),
                        tooltip: 'Cerrar turno',
                        onPressed: () => _confirmClose(ctx2, s),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                );
              }, childCount: active.length),
            ),

            // History section
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Historial de turnos',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final entry in [
                          ('Hoy', 1),
                          ('7 días', 7),
                          ('30 días', 30),
                          ('90 días', 90),
                        ])
                          FilterChip(
                            label: Text(entry.$1),
                            selected: _historyPeriod == entry.$2,
                            onSelected: (v) {
                              if (v) {
                                setState(() => _historyPeriod = entry.$2);
                                _loadHistory();
                              }
                            },
                            labelStyle: const TextStyle(fontSize: 12),
                            padding: EdgeInsets.zero,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int?>(
                      value: _filterEmployeeId,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        isDense: true,
                      ),
                      hint: const Text(
                        'Todos los empleados',
                        style: TextStyle(fontSize: 13),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Todos', style: TextStyle(fontSize: 13)),
                        ),
                        ...widget.employees
                            .where((e) => e['type'] != 'bot')
                            .map(
                              (e) => DropdownMenuItem<int?>(
                                value: (e['id'] as num).toInt(),
                                child: Text(
                                  (e['name'] as String?) ?? 'Empleado',
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            ),
                      ],
                      onChanged: (v) {
                        setState(() => _filterEmployeeId = v);
                        _loadHistory();
                      },
                    ),
                  ],
                ),
              ),
            ),

            if (_historyLoading)
              const SliverToBoxAdapter(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_history.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  child: Text(
                    'Sin turnos en este período.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx2, i) => _buildHistoryCard(theme, ctx2, _history[i]),
                  childCount: _history.length,
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        );
      },
    );
  }

  Widget _buildHistoryCard(ThemeData theme, BuildContext ctx, WorkSession s) {
    final emp = s.employee ?? {};
    final name = (emp['name'] as String?) ?? 'Empleado';
    final image = emp['image'] as String?;
    final price = (emp['price'] as num?)?.toDouble() ?? 0;
    final freq = (emp['frequency'] as String?) ?? 'monthly';
    final currency = (emp['currency'] as String?) ?? 'USD';
    final hourly = _toHourly(price, freq);
    final elapsed = s.elapsed;
    final pay = elapsed.inMinutes / 60.0 * hourly;
    final initials = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final isActive = s.isActive;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundImage: image != null ? NetworkImage(image) : null,
            backgroundColor: theme.colorScheme.primaryContainer,
            child: image == null
                ? Text(
                    initials,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  _fmtDateTime(s.clockedInAt) +
                      (s.clockedOutAt != null
                          ? ' → ${_fmtDateTime(s.clockedOutAt!)}'
                          : ' → En curso'),
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _fmtDuration(elapsed),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$currency \$${pay.toStringAsFixed(2)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(width: 6),
          if (!isActive)
            IconButton(
              icon: Icon(
                HugeIcons.strokeRoundedCheckmarkCircle01,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              tooltip: 'Aprobar turno',
              onPressed: () => _approveShift(ctx, s),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          if (isActive)
            IconButton(
              icon: const Icon(
                HugeIcons.strokeRoundedStopCircle,
                size: 18,
                color: CkColors.error500,
              ),
              tooltip: 'Cerrar turno',
              onPressed: () => _confirmClose(ctx, s),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
        ],
      ),
    );
  }

  Future<void> _approveShift(BuildContext ctx, WorkSession s) async {
    final ok = await context.read<WorkAttendanceProvider>().approveShift(s.id);
    if (!ctx.mounted) return;
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Text(ok ? '✅ Turno aprobado' : '❌ Error al aprobar'),
        duration: const Duration(seconds: 2),
      ),
    );
    if (ok) _loadHistory();
  }

  Future<void> _confirmClose(BuildContext ctx, WorkSession s) async {
    final confirmed = await showDialog<bool>(
      context: ctx,
      builder: (dCtx) => AlertDialog(
        title: const Text('¿Cerrar turno?'),
        content: const Text(
          'Se registrará la hora actual como salida del empleado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            style: FilledButton.styleFrom(backgroundColor: CkColors.error500),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !ctx.mounted) return;
    final ok = await context.read<WorkAttendanceProvider>().closeShift(
      s.id,
      DateTime.now(),
    );
    if (!mounted || !ctx.mounted) return;
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Text(ok ? '🛑 Turno cerrado' : '❌ Error'),
        duration: const Duration(seconds: 2),
      ),
    );
    if (ok) {
      _loadHistory();
      context.read<WorkAttendanceProvider>().fetchTodaySessions(
        widget.businessId,
      );
    }
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Create Employee Sheet — 3-step multi-page bottom sheet
// ═════════════════════════════════════════════════════════════════════════════
class _CreateEmployeeSheet extends StatefulWidget {
  final int businessId;
  final VoidCallback? onCreated;

  const _CreateEmployeeSheet({required this.businessId, this.onCreated});

  @override
  State<_CreateEmployeeSheet> createState() => _CreateEmployeeSheetState();
}

class _CreateEmployeeSheetState extends State<_CreateEmployeeSheet> {
  final _pageCtrl = PageController();
  int _step = 0;
  bool _saving = false;

  // Step 1 — Basic info
  final _nameCtrl = TextEditingController();
  final _roleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String? _imageUrl;

  // Step 2 — Compensation
  final _priceCtrl = TextEditingController(text: '0');
  String _currency = 'USD';
  String _frequency = 'monthly';
  final _goalCtrl = TextEditingController(text: '0');

  // Step 3 — Access
  String _authMode = 'invite';
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  // Confirmation result
  Map<String, dynamic>? _result;
  String? _uiStatusMessage;
  bool _uiStatusIsError = false;

  @override
  void dispose() {
    _pageCtrl.dispose();
    _nameCtrl.dispose();
    _roleCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _goalCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _nextStep() {
    if (_step < 3) {
      setState(() => _step++);
      _pageCtrl.animateToPage(
        _step,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _prevStep() {
    if (_step > 0) {
      setState(() => _step--);
      _pageCtrl.animateToPage(
        _step,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  bool _step1Valid() =>
      _nameCtrl.text.trim().isNotEmpty && _roleCtrl.text.trim().isNotEmpty;
  bool _step3Valid() =>
      _authMode == 'none' || _emailCtrl.text.trim().isNotEmpty;

  String _friendlyAuthError(String? raw) {
    final msg = (raw ?? '').trim();
    if (msg.isEmpty) return 'No se pudo crear el acceso del empleado.';
    final lower = msg.toLowerCase();
    if (lower.contains('user not allowed')) {
      return 'Supabase bloqueo este tipo de alta. Activa SUPABASE_SERVICE_KEY en backend o habilita Email/Password en Auth.';
    }
    if (lower.contains('invalid login credentials')) {
      return 'Credenciales invalidas para completar la creacion del acceso.';
    }
    return msg;
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _uiStatusMessage = null;
      _uiStatusIsError = false;
    });
    try {
      final price = int.tryParse(_priceCtrl.text) ?? 0;
      final goal = int.tryParse(_goalCtrl.text) ?? 0;

      final baseBody = <String, dynamic>{
        'business_id': widget.businessId,
        'name': _nameCtrl.text.trim(),
        'role': _roleCtrl.text.trim(),
        'description': _descCtrl.text.trim(),
        'skills': '',
        'image': _imageUrl,
        'price': price,
        'frequency': _frequency,
        'currency': _currency,
        'status': 'Activo',
        'type': 'human',
      };

      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      Map<String, dynamic>? res;
      int? statusCode;

      Future<Map<String, dynamic>?> decodeResponse(
        http.Response response,
      ) async {
        try {
          return jsonDecode(response.body) as Map<String, dynamic>?;
        } catch (_) {
          return {
            'success': false,
            'error':
                'Respuesta invalida del servidor (HTTP ${response.statusCode}): ${response.body}',
          };
        }
      }

      if (_authMode == 'none') {
        final httpRes = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/employees/create'),
          headers: ApiConfig.getAuthHeaders(token),
          body: jsonEncode(baseBody),
        );
        statusCode = httpRes.statusCode;
        res = await decodeResponse(httpRes);
      } else {
        final withUserBody = <String, dynamic>{
          ...baseBody,
          'email': _emailCtrl.text.trim(),
          'auth_mode': _authMode,
          if (_authMode == 'password' && _passwordCtrl.text.isNotEmpty)
            'password': _passwordCtrl.text,
        };

        final httpRes = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/employees/create-with-user'),
          headers: ApiConfig.getAuthHeaders(token),
          body: jsonEncode(withUserBody),
        );
        statusCode = httpRes.statusCode;
        res = await decodeResponse(httpRes);
      }

      if (res != null && res['success'] == true) {
        final resData = res['data'];
        final dataMap = resData is Map<String, dynamic> ? resData : null;
        // Save monthly goal if set
        if (goal > 0) {
          final employeeId = (dataMap?['employee']?['id'] as num?)?.toInt();
          if (employeeId != null) {
            await Supabase.instance.client.from('employee_income_goals').upsert(
              {'employee_id': employeeId, 'monthly_goal_cents': goal * 100},
            );
          }
        }
        setState(() {
          _result = dataMap;
          _step = 3;
        });
        _pageCtrl.animateToPage(
          3,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
        widget.onCreated?.call();

        final authMap = dataMap?['auth'] as Map<String, dynamic>?;
        final authOk = authMap?['success'] == true;
        if (_authMode != 'none' && !authOk && mounted) {
          final authErr = _friendlyAuthError(authMap?['error']?.toString());
          setState(() {
            _uiStatusIsError = true;
            _uiStatusMessage =
                'Empleado creado, pero el acceso de usuario fallo: $authErr';
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Empleado creado, pero acceso pendiente: $authErr'),
              duration: const Duration(seconds: 5),
            ),
          );
        } else if (authMap?['recovered_existing_user'] == true && mounted) {
          setState(() {
            _uiStatusIsError = false;
            _uiStatusMessage =
                'Empleado creado y vinculado a una cuenta existente.';
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Se vinculó una cuenta existente al nuevo empleado.',
              ),
              duration: Duration(seconds: 4),
            ),
          );
        } else if (mounted) {
          setState(() {
            _uiStatusIsError = false;
            _uiStatusMessage = 'Empleado y acceso creados correctamente.';
          });
        }
      } else {
        if (mounted) {
          final errMsg = res != null
              ? (res['error']?.toString() ?? 'desconocido')
              : 'desconocido';
          setState(() {
            _uiStatusIsError = true;
            _uiStatusMessage = 'No se pudo crear el empleado: $errMsg';
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('❌ Error: $errMsg (HTTP $statusCode)'),
              backgroundColor: CkColors.error700,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _uiStatusIsError = true;
          _uiStatusMessage = 'Error inesperado: $e';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error: $e'),
            backgroundColor: CkColors.error700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = MediaQuery.of(context).size.height * 0.88;

    return Container(
      height: h,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          const SizedBox(height: 8),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Row(
              children: [
                if (_step > 0 && _step < 3)
                  IconButton(
                    onPressed: _prevStep,
                    icon: const Icon(HugeIcons.strokeRoundedArrowLeft01),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Nuevo empleado',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _stepLabel(),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(HugeIcons.strokeRoundedCancel01),
                ),
              ],
            ),
          ),
          // Step dots
          if (_step < 3)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  3,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _step ? 20 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i <= _step
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: PageView(
              controller: _pageCtrl,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _buildStep1(theme),
                _buildStep2(theme),
                _buildStep3(theme),
                _buildConfirmation(theme),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _stepLabel() {
    switch (_step) {
      case 0:
        return 'Paso 1 de 3 — Datos básicos';
      case 1:
        return 'Paso 2 de 3 — Compensación';
      case 2:
        return 'Paso 3 de 3 — Acceso a la app';
      default:
        return '¡Listo!';
    }
  }

  Widget _buildStep1(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar placeholder
          Center(
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 40,
                  backgroundImage: _imageUrl != null
                      ? NetworkImage(_imageUrl!)
                      : null,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: _imageUrl == null
                      ? Icon(
                          HugeIcons.strokeRoundedUser,
                          size: 40,
                          color: theme.colorScheme.onPrimaryContainer,
                        )
                      : null,
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: GestureDetector(
                    onTap: () async {
                      final picker = ImagePicker();
                      final file = await picker.pickImage(
                        source: ImageSource.gallery,
                        maxWidth: 400,
                      );
                      if (file == null || !mounted) return;
                      final bytes = await file.readAsBytes();
                      final path =
                          'employees/${DateTime.now().millisecondsSinceEpoch}.jpg';
                      await Supabase.instance.client.storage
                          .from('employees')
                          .uploadBinary(
                            path,
                            bytes,
                            fileOptions: const FileOptions(upsert: true),
                          );
                      final url = Supabase.instance.client.storage
                          .from('employees')
                          .getPublicUrl(path);
                      if (mounted) setState(() => _imageUrl = url);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        HugeIcons.strokeRoundedCamera01,
                        size: 14,
                        color: CkColors.neutral0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Nombre completo *',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _roleCtrl,
            decoration: const InputDecoration(
              labelText: 'Cargo / Rol *',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _descCtrl,
            decoration: const InputDecoration(
              labelText: 'Descripción (opcional)',
              border: OutlineInputBorder(),
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _step1Valid() ? _nextStep : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2(ThemeData theme) {
    const freqs = [
      ('hourly', '⏱ Por hora'),
      ('daily', '📅 Diario'),
      ('weekly', '📆 Semanal'),
      ('monthly', '🗓 Mensual'),
      ('annual', '📊 Anual'),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Salario',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 110,
                child: DropdownButtonFormField<String>(
                  value: _currency,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 14,
                    ),
                  ),
                  items: ['USD', 'MXN', 'CAD', 'EUR']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _currency = v);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _priceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Monto',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Periodicidad',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: freqs
                .map(
                  (f) => ChoiceChip(
                    label: Text(f.$2),
                    selected: _frequency == f.$1,
                    onSelected: (v) {
                      if (v) setState(() => _frequency = f.$1);
                    },
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _goalCtrl,
            decoration: InputDecoration(
              labelText:
                  'Meta mensual en $_currency (opcional, para gamification)',
              border: const OutlineInputBorder(),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _nextStep,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
  }

  Widget _buildStep3(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Acceso a la app',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '¿Cómo quieres que el empleado inicie sesión?',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),

          _AuthModeCard(
            icon: '📧',
            title: 'Invitar por email',
            subtitle: 'Se envía un link de invitación al correo del empleado.',
            selected: _authMode == 'invite',
            onTap: () => setState(() => _authMode = 'invite'),
          ),
          const SizedBox(height: 8),
          _AuthModeCard(
            icon: '🔑',
            title: 'Crear con contraseña',
            subtitle: 'Define una contraseña que le puedas compartir.',
            selected: _authMode == 'password',
            onTap: () => setState(() => _authMode = 'password'),
          ),
          const SizedBox(height: 8),
          _AuthModeCard(
            icon: '🚫',
            title: 'Sin acceso a la app',
            subtitle: 'Solo registro interno, sin cuenta de empleado.',
            selected: _authMode == 'none',
            onTap: () => setState(() => _authMode = 'none'),
          ),

          if (_authMode != 'none') ...[
            const SizedBox(height: 16),
            TextField(
              controller: _emailCtrl,
              decoration: const InputDecoration(
                labelText: 'Email del empleado *',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.emailAddress,
              onChanged: (_) => setState(() {}),
            ),
          ],
          if (_authMode == 'password') ...[
            const SizedBox(height: 12),
            TextField(
              controller: _passwordCtrl,
              decoration: const InputDecoration(
                labelText: 'Contraseña (dejar vacío para auto-generar)',
                border: OutlineInputBorder(),
              ),
              obscureText: true,
            ),
          ],

          const SizedBox(height: 24),
          if (_uiStatusMessage != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _uiStatusIsError
                    ? theme.colorScheme.errorContainer.withValues(alpha: 0.6)
                    : theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.45,
                      ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _uiStatusIsError
                      ? theme.colorScheme.error.withValues(alpha: 0.5)
                      : theme.colorScheme.primary.withValues(alpha: 0.35),
                ),
              ),
              child: Text(_uiStatusMessage!, style: theme.textTheme.bodySmall),
            ),
            const SizedBox(height: 14),
          ],
          FilledButton(
            onPressed: _step3Valid() && !_saving ? _save : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: CkColors.neutral0,
                    ),
                  )
                : const Text('Agregar empleado'),
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmation(ThemeData theme) {
    final authData = _result?['auth'] as Map?;
    final mode = authData?['mode'] as String? ?? _authMode;
    final employeeName = _nameCtrl.text;
    final authSuccess = mode == 'none' || authData?['success'] == true;
    final authError = _friendlyAuthError(authData?['error']?.toString());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(authSuccess ? '✅' : '⚠️', style: const TextStyle(fontSize: 48)),
          const SizedBox(height: 16),
          Text(
            authSuccess
                ? '¡Empleado creado!'
                : 'Empleado creado con incidencias',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            employeeName,
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),

          if (mode == 'invite')
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: authSuccess
                    ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5)
                    : theme.colorScheme.errorContainer.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    authSuccess
                        ? '📧 Invitación enviada'
                        : '⚠️ Invitación pendiente',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    authSuccess
                        ? 'Se envió un link de acceso a ${_emailCtrl.text}'
                        : 'No se pudo enviar invitación. $authError',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),

          if (mode == 'password') ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: authSuccess
                    ? theme.colorScheme.secondaryContainer.withValues(
                        alpha: 0.5,
                      )
                    : theme.colorScheme.errorContainer.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    authSuccess
                        ? '🔑 Credenciales creadas'
                        : '⚠️ Credenciales pendientes',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Email: ${_emailCtrl.text}',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (_passwordCtrl.text.isNotEmpty)
                    Text(
                      'Contraseña: ${_passwordCtrl.text}',
                      style: theme.textTheme.bodySmall,
                    ),
                  if (!authSuccess) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Detalle: $authError',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ],

          if (mode == 'none')
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                '📋 Empleado registrado sin acceso a la app.',
                textAlign: TextAlign.center,
              ),
            ),

          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Listo'),
          ),
        ],
      ),
    );
  }
}

class _AuthModeCard extends StatelessWidget {
  final String icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _AuthModeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5)
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Text(icon, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(
                HugeIcons.strokeRoundedCheckmarkCircle01,
                color: theme.colorScheme.primary,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// OPS Module page — wraps each sub-view with AppBar + 80px top
// ─────────────────────────────────────────────────────────────────────────────

class _OpsModulePage extends StatelessWidget {
  final String title;
  final Widget child;

  const _OpsModulePage({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 50, 16, 8),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: textColor),
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(width: 4),
                Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: textColor)),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// OPS Module card — navigation hub tile
// ─────────────────────────────────────────────────────────────────────────────
class _OpsModuleCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final int badge;
  final VoidCallback onTap;

  const _OpsModuleCard({
    required this.icon,
    required this.color,
    required this.title,
    this.badge = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral0,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral200,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isDark ? 0.18 : 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 20, color: color),
                ),
                if (badge > 0)
                  Positioned(
                    top: -4,
                    right: -8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$badge',
                        style: const TextStyle(color: CkColors.neutral0, fontSize: 9, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.neutral0 : CkColors.neutral700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Page header — matches leads page pattern (HeaderText + subtitle + ActionButton)
// ─────────────────────────────────────────────────────────────────────────────
class _OpsPageHeader extends StatelessWidget {
  final bool isDark;
  final VoidCallback onAdd;

  const _OpsPageHeader({
    required this.isDark,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const HeaderText('Operaciones'),
                const SizedBox(height: 3),
                Text(
                  'Centro de operaciones',
                  style: TextStyle(
                    fontSize: 12,
                    color: CkColors.neutral500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ActionButton(
            icon: HugeIcons.strokeRoundedAdd01,
            label: 'Tarea',
            onTap: onAdd,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// KPI chip — compact stat pill for the command center
// ─────────────────────────────────────────────────────────────────────────────
class _KpiChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool isDark;

  const _KpiChip({required this.label, required this.value, required this.color, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.10 : 0.06),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: color.withValues(alpha: 0.7)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Quick action — one-tap creation button
// ─────────────────────────────────────────────────────────────────────────────
class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral100,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isDark ? CkColors.white70 : CkColors.neutral700),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.white70 : CkColors.neutral700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
