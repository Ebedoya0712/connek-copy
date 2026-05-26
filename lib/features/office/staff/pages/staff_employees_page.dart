import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/team_model.dart';
import '../widgets/employee_details_sheet.dart';
import '../widgets/create_employee_wizard.dart';
import 'package:provider/provider.dart' as pkg_provider;
import '../../widgets/office_gps_map_widget.dart';
import '../providers/work_attendance_provider.dart';
import 'attendance_dashboard_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isValidUrl(String? url) =>
    url != null && url.isNotEmpty && (url.startsWith('http://') || url.startsWith('https://'));

const _indigo = CkColors.primary600;
const _purple = CkColors.secondary600;
const _green = CkColors.success500;
const _red = CkColors.error500;
const _amber = CkColors.warning500;
const _blue = CkColors.info500;

class StaffEmployeesPage extends StatefulWidget {
  final int businessId;
  final int? currentEmployeeId;
  const StaffEmployeesPage({super.key, required this.businessId, this.currentEmployeeId});
  @override
  State<StaffEmployeesPage> createState() => _StaffEmployeesPageState();
}

class _StaffEmployeesPageState extends State<StaffEmployeesPage> {
  List<Map<String, dynamic>> _employees = [];
  Map<int, double>? _hoursThisWeekRaw;
  Map<int, double> get _hoursThisWeek => _hoursThisWeekRaw ?? {};
  bool _isLoading = true;
  String _search = '';
  String? _filterRaw;
  String get _filter => _filterRaw ?? 'all';
  set _filter(String v) => _filterRaw = v;
  bool? _gridModeRaw;
  bool get _gridMode => _gridModeRaw ?? false;
  set _gridMode(bool v) => _gridModeRaw = v;
  int _tab = 0; // 0 = Empleados, 1 = Equipos
  List<Team> _teams = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final db = Supabase.instance.client;
      final res = await db.from('employees').select().eq('business_id', widget.businessId).order('created_at', ascending: false);
      final employees = List<Map<String, dynamic>>.from(res);

      // Fetch hours this week for all employees
      final now = DateTime.now();
      final weekStart = DateTime(now.year, now.month, now.day - now.weekday + 1).toUtc().toIso8601String();
      final Map<int, double> hours = {};
      try {
        final sessions = await db
            .from('work_sessions')
            .select('employee_id, clocked_in_at, clocked_out_at')
            .eq('business_id', widget.businessId)
            .gte('clocked_in_at', weekStart);
        for (final s in sessions as List) {
          final empId = (s['employee_id'] as num).toInt();
          final inAt = DateTime.parse(s['clocked_in_at']);
          final outAt = s['clocked_out_at'] != null ? DateTime.parse(s['clocked_out_at']) : DateTime.now();
          hours[empId] = (hours[empId] ?? 0) + outAt.difference(inAt).inMinutes / 60.0;
        }
      } catch (_) {}

      // Fetch teams
      List<Team> teams = [];
      try {
        final teamsRes = await db.from('teams').select('*, team_members(*, employees(id, name, role, image, status))').eq('business_id', widget.businessId).order('created_at', ascending: false);
        teams = (teamsRes as List).map((t) => Team.fromJson(t as Map<String, dynamic>)).toList();
      } catch (_) {}

      if (!mounted) return;
      setState(() { _employees = employees; _hoursThisWeekRaw = hours; _teams = teams; _isLoading = false; });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    var list = _employees;

    // Category filter
    if (_filter == 'active') list = list.where((e) => e['status'] == 'Activo').toList();
    else if (_filter == 'inactive') list = list.where((e) => e['status'] != 'Activo').toList();
    else if (_filter == 'bot') list = list.where((e) => e['type'] == 'bot').toList();
    else if (_filter == 'human') list = list.where((e) => e['type'] != 'bot').toList();

    // Search
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      list = list.where((e) {
        final name = (e['name'] ?? '').toString().toLowerCase();
        final role = (e['role'] ?? '').toString().toLowerCase();
        return name.contains(q) || role.contains(q);
      }).toList();
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final subClr = isDark ? CkColors.white54 : CkColors.neutral500!;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderClr = isDark ? CkColors.neutral0.withValues(alpha: 0.07) : CkColors.neutral1000.withValues(alpha: 0.06);
    final active = _employees.where((e) => e['status'] == 'Activo').length;
    final bots = _employees.where((e) => e['type'] == 'bot').length;
    final totalHours = _hoursThisWeek.values.fold<double>(0, (a, b) => a + b);
    final filtered = _filtered;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // ── Header ─────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: 40, height: 40,
                            decoration: BoxDecoration(color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral0, borderRadius: BorderRadius.circular(12)),
                            child: Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: textClr),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text('Equipo', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 26, fontWeight: FontWeight.w800, color: textClr, letterSpacing: -0.5)),
                        ),
                        // View toggle
                        GestureDetector(
                          onTap: () => setState(() => _gridMode = !_gridMode),
                          child: Container(
                            width: 38, height: 38,
                            decoration: BoxDecoration(color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral0, borderRadius: BorderRadius.circular(10)),
                            child: Icon(_gridMode ? HugeIcons.strokeRoundedMenu01 : HugeIcons.strokeRoundedDashboardSquare01, size: 18, color: subClr),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _loadAll,
                          child: Container(
                            width: 38, height: 38,
                            decoration: BoxDecoration(color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral0, borderRadius: BorderRadius.circular(10)),
                            child: Icon(HugeIcons.strokeRoundedRefresh, size: 18, color: subClr),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => _tab == 0 ? _showCreateDialog() : _showCreateTeam(context),
                          child: Container(
                            width: 38, height: 38,
                            decoration: BoxDecoration(gradient: const LinearGradient(colors: [_indigo, _purple]), borderRadius: BorderRadius.circular(10)),
                            child: const Icon(HugeIcons.strokeRoundedAdd01, size: 18, color: CkColors.neutral0),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // ── Tab pills ──────────────────────────────────────
                    Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral200,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          _TabPill(label: 'Empleados', active: _tab == 0, onTap: () => setState(() => _tab = 0), isDark: isDark),
                          _TabPill(label: 'Equipos', active: _tab == 1, onTap: () => setState(() => _tab = 1), isDark: isDark),
                          _TabPill(label: 'GPS', active: _tab == 2, onTap: () => setState(() => _tab = 2), isDark: isDark),
                          _TabPill(label: 'Asistencia', active: false, onTap: () => _openAttendance(), isDark: isDark),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── Stats row (only for Empleados/Equipos tabs) ──
                    if (_tab <= 1) ...[
                    SizedBox(
                      height: 76,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _StatCard(label: 'Total', value: '${_employees.length}', icon: HugeIcons.strokeRoundedUserGroup, color: _indigo, isDark: isDark),
                          const SizedBox(width: 8),
                          _StatCard(label: 'Activos', value: '$active', icon: HugeIcons.strokeRoundedCheckmarkCircle01, color: _green, isDark: isDark),
                          const SizedBox(width: 8),
                          _StatCard(label: 'Bots', value: '$bots', icon: HugeIcons.strokeRoundedRobot01, color: _blue, isDark: isDark),
                          const SizedBox(width: 8),
                          _StatCard(label: 'Hrs/Semana', value: totalHours.toStringAsFixed(1), icon: HugeIcons.strokeRoundedClock01, color: _amber, isDark: isDark),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── Search ─────────────────────────────────────────
                    Container(
                      decoration: BoxDecoration(color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral100, borderRadius: BorderRadius.circular(14)),
                      child: TextField(
                        style: TextStyle(color: textClr, fontSize: 14),
                        onChanged: (v) => setState(() => _search = v),
                        decoration: InputDecoration(
                          hintText: 'Buscar por nombre o rol...',
                          hintStyle: TextStyle(color: subClr, fontSize: 13),
                          prefixIcon: Icon(HugeIcons.strokeRoundedSearch01, color: subClr, size: 18),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ── Filter chips ───────────────────────────────────
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          _FilterChip(label: 'Todos', active: _filter == 'all', onTap: () => setState(() => _filter = 'all'), isDark: isDark),
                          const SizedBox(width: 6),
                          _FilterChip(label: 'Activos', active: _filter == 'active', color: _green, onTap: () => setState(() => _filter = 'active'), isDark: isDark),
                          const SizedBox(width: 6),
                          _FilterChip(label: 'Humanos', active: _filter == 'human', color: _indigo, onTap: () => setState(() => _filter = 'human'), isDark: isDark),
                          const SizedBox(width: 6),
                          _FilterChip(label: 'Bots', active: _filter == 'bot', color: _blue, onTap: () => setState(() => _filter = 'bot'), isDark: isDark),
                          const SizedBox(width: 6),
                          _FilterChip(label: 'Inactivos', active: _filter == 'inactive', color: CkColors.neutral500, onTap: () => setState(() => _filter = 'inactive'), isDark: isDark),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    ], // end if (_tab <= 1) stats/search
                  ],
                ),
              ),
            ),

            // ── Content ────────────────────────────────────────────
            if (_isLoading)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
            else if (_tab == 1) ...[
              // ── Teams tab ──────────────────────────────────────
              if (_teams.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 64, height: 64, decoration: BoxDecoration(color: _blue.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)), child: const Icon(HugeIcons.strokeRoundedUserStar01, size: 28, color: _blue)),
                      const SizedBox(height: 16),
                      Text('Sin equipos', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w600, color: subClr)),
                      const SizedBox(height: 12),
                      GestureDetector(
                        onTap: () => _showCreateTeam(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          decoration: BoxDecoration(gradient: const LinearGradient(colors: [_indigo, _purple]), borderRadius: BorderRadius.circular(12)),
                          child: Text('Crear Equipo', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700, color: CkColors.neutral0)),
                        ),
                      ),
                    ]),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (ctx, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _TeamCard(team: _teams[i], isDark: isDark, cardBg: cardBg, borderClr: borderClr, textClr: textClr, subClr: subClr, onAddMember: () => _showAddMember(context, _teams[i])),
                      ),
                      childCount: _teams.length,
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ]
            else if (_tab == 2) ...[
              // ── GPS Live Map ─────────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(children: [
                    SizedBox(
                      height: MediaQuery.of(context).size.height * 0.55,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: const OfficeGpsMapWidget(),
                      ),
                    ),
                    const SizedBox(height: 100),
                  ]),
                ),
              ),
            ]
            // Tab 3 (Asistencia) navigates directly from onTap, nothing to render here
            else ...[
            if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(width: 64, height: 64, decoration: BoxDecoration(color: _indigo.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)), child: const Icon(HugeIcons.strokeRoundedUserGroup, size: 28, color: _indigo)),
                      const SizedBox(height: 16),
                      Text(_search.isNotEmpty ? 'Sin resultados' : 'Sin empleados', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w600, color: subClr)),
                    ],
                  ),
                ),
              )
            else if (_gridMode)
              // ── Grid view ──────────────────────────────────────
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 0.85, crossAxisSpacing: 10, mainAxisSpacing: 10),
                  delegate: SliverChildBuilderDelegate(
                    (ctx, i) => _EmployeeGridCard(
                      employee: filtered[i],
                      hours: _hoursThisWeek[(filtered[i]['id'] as num?)?.toInt() ?? 0] ?? 0,
                      isDark: isDark, cardBg: cardBg, borderClr: borderClr, textClr: textClr, subClr: subClr,
                      onTap: () => _openProfile(filtered[i]),
                    ),
                    childCount: filtered.length,
                  ),
                ),
              )
            else
              // ── List view ──────────────────────────────────────
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (ctx, i) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _EmployeeListCard(
                        employee: filtered[i],
                        hours: _hoursThisWeek[(filtered[i]['id'] as num?)?.toInt() ?? 0] ?? 0,
                        isDark: isDark, cardBg: cardBg, borderClr: borderClr, textClr: textClr, subClr: subClr,
                        onTap: () => _openProfile(filtered[i]),
                        onEdit: () => _showEditDialog(filtered[i]),
                        onDelete: () => _confirmDelete(filtered[i]),
                      ),
                    ),
                    childCount: filtered.length,
                  ),
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ],
        ),
      ),
    );
  }

  void _openProfile(Map<String, dynamic> emp) {
    final empId = (emp['id'] as num?)?.toInt();
    if (empId != null) {
      showEmployeeDetailsSheet(context, businessId: widget.businessId, employeeId: empId, evaluatorEmployeeId: widget.currentEmployeeId, employee: emp);
    }
  }

  void _openAttendance() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => pkg_provider.ChangeNotifierProvider(
        create: (_) => WorkAttendanceProvider(),
        child: AttendanceDashboardPage(businessId: widget.businessId),
      )),
    );
  }

  void _showCreateDialog() {
    showModalBottomSheet(context: context, isScrollControlled: true, useRootNavigator: true, backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => CreateEmployeeWizard(businessId: widget.businessId, onCreated: _loadAll));
  }

  void _showEditDialog(Map<String, dynamic> emp) {
    final nameCtrl = TextEditingController(text: emp['name'] ?? '');
    final roleCtrl = TextEditingController(text: emp['role'] ?? '');
    final priceCtrl = TextEditingController(text: (emp['price'] ?? '').toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Editar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w800)),
        content: SizedBox(width: 400, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nameCtrl, decoration: InputDecoration(labelText: 'Nombre', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: roleCtrl, decoration: InputDecoration(labelText: 'Rol', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          const SizedBox(height: 12),
          TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Costo/hora', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () async {
            Navigator.pop(ctx);
            await Supabase.instance.client.from('employees').update({
              'name': nameCtrl.text.trim(), 'role': roleCtrl.text.trim(), 'price': int.tryParse(priceCtrl.text.trim()) ?? 0,
            }).eq('id', emp['id']);
            _loadAll();
          }, child: const Text('Guardar')),
        ],
      ),
    );
  }

  void _confirmDelete(Map<String, dynamic> emp) {
    showDialog(context: context, builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Eliminar'),
      content: Text('¿Eliminar a "${emp['name']}"?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(onPressed: () async { Navigator.pop(ctx); await Supabase.instance.client.from('employees').delete().eq('id', emp['id']); _loadAll(); },
          style: FilledButton.styleFrom(backgroundColor: _red), child: const Text('Eliminar')),
      ],
    ));
  }

  void _showCreateTeam(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) {
        final nameCtrl = TextEditingController();
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Crear Equipo', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w800)),
          content: TextField(controller: nameCtrl, decoration: InputDecoration(labelText: 'Nombre del equipo', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              try {
                await Supabase.instance.client.from('teams').insert({'business_id': widget.businessId, 'name': nameCtrl.text.trim()});
                _loadAll();
              } catch (_) {}
            }, child: const Text('Crear')),
          ],
        );
      },
    );
  }

  void _showAddMember(BuildContext context, Team team) {
    showDialog(
      context: context,
      builder: (ctx) {
        final available = _employees.where((e) => !team.members.any((m) => m.employee?.id == (e['id'] as num?)?.toInt())).toList();
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Agregar a ${team.name}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w800)),
          content: SizedBox(
            width: 300, height: 300,
            child: available.isEmpty
                ? Center(child: Text('Todos los empleados ya son miembros', style: TextStyle(color: CkColors.neutral500)))
                : ListView.builder(
                    itemCount: available.length,
                    itemBuilder: (_, i) {
                      final emp = available[i];
                      return ListTile(
                        title: Text(emp['name'] ?? ''),
                        subtitle: Text(emp['role'] ?? ''),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        onTap: () async {
                          Navigator.pop(ctx);
                          try {
                            await Supabase.instance.client.from('team_members').insert({'team_id': team.id, 'employee_id': emp['id']});
                            _loadAll();
                          } catch (_) {}
                        },
                      );
                    },
                  ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
        );
      },
    );
  }
}

// ── Tab Pill ─────────────────────────────────────────────────────────────────

class _TabPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool isDark;
  const _TabPill({required this.label, required this.active, required this.onTap, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            gradient: active ? const LinearGradient(colors: [_indigo, _purple]) : null,
            borderRadius: BorderRadius.circular(12),
            boxShadow: active ? [BoxShadow(color: _purple.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 2))] : null,
          ),
          child: Center(
            child: Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700, color: active ? CkColors.neutral0 : (isDark ? CkColors.white54 : CkColors.neutral600))),
          ),
        ),
      ),
    );
  }
}

// ── Team Card ────────────────────────────────────────────────────────────────

class _TeamCard extends StatelessWidget {
  final Team team;
  final bool isDark;
  final Color cardBg, borderClr, textClr, subClr;
  final VoidCallback onAddMember;
  const _TeamCard({required this.team, required this.isDark, required this.cardBg, required this.borderClr, required this.textClr, required this.subClr, required this.onAddMember});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: borderClr)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(color: _blue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                  child: const Icon(HugeIcons.strokeRoundedUserStar01, size: 20, color: _blue),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(team.name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w700, color: textClr)),
                    Text('${team.members.length} miembro${team.members.length == 1 ? '' : 's'}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subClr)),
                  ]),
                ),
                GestureDetector(
                  onTap: onAddMember,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: _indigo.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(HugeIcons.strokeRoundedAdd01, size: 14, color: _indigo),
                      const SizedBox(width: 4),
                      Text('Agregar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: _indigo)),
                    ]),
                  ),
                ),
              ],
            ),
            if (team.members.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8, runSpacing: 8,
                children: team.members.map((m) {
                  final emp = m.employee;
                  final name = emp?.name ?? 'Empleado';
                  final img = emp?.profileImage;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral100, borderRadius: BorderRadius.circular(8)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      CircleAvatar(
                        radius: 10,
                        backgroundImage: _isValidUrl(img) ? CachedNetworkImageProvider(img!) : null,
                        backgroundColor: isDark ? CkColors.neutral0.withValues(alpha: 0.1) : CkColors.neutral200,
                        child: !_isValidUrl(img) ? Text(name.isNotEmpty ? name[0] : '?', style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w700)) : null,
                      ),
                      const SizedBox(width: 6),
                      Text(name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: textClr)),
                    ]),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Stat Card ────────────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  final bool isDark;
  const _StatCard({required this.label, required this.value, required this.icon, required this.color, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 110, padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Icon(icon, size: 16, color: color),
          Text(value, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w800, color: isDark ? CkColors.neutral0 : CkColors.neutral800)),
        ]),
        Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w500, color: isDark ? CkColors.white54 : CkColors.neutral500)),
      ]),
    );
  }
}

// ── Filter Chip ──────────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  final String label;
  final bool active;
  final Color? color;
  final VoidCallback onTap;
  final bool isDark;
  const _FilterChip({required this.label, required this.active, this.color, required this.onTap, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final c = color ?? _indigo;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? c : (isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral200),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: active ? CkColors.neutral0 : (isDark ? CkColors.white54 : CkColors.neutral600))),
      ),
    );
  }
}

// ── List Card ────────────────────────────────────────────────────────────────

class _EmployeeListCard extends StatelessWidget {
  final Map<String, dynamic> employee;
  final double hours;
  final bool isDark;
  final Color cardBg, borderClr, textClr, subClr;
  final VoidCallback onTap, onEdit, onDelete;
  const _EmployeeListCard({required this.employee, required this.hours, required this.isDark, required this.cardBg, required this.borderClr, required this.textClr, required this.subClr, required this.onTap, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final name = (employee['name'] ?? 'Sin nombre').toString();
    final role = (employee['role'] ?? '').toString();
    final isActive = employee['status'] == 'Activo';
    final isBot = employee['type'] == 'bot';
    final imageUrl = (employee['image'] ?? '').toString();
    final h = hours.floor();
    final m = ((hours - h) * 60).round();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: borderClr)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Stack(children: [
                CircleAvatar(radius: 24,
                  backgroundImage: _isValidUrl(imageUrl) ? CachedNetworkImageProvider(imageUrl) : null,
                  backgroundColor: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral100,
                  child: !_isValidUrl(imageUrl) ? Icon(isBot ? HugeIcons.strokeRoundedRobot01 : HugeIcons.strokeRoundedUser, size: 20, color: subClr) : null,
                ),
                Positioned(bottom: 0, right: 0, child: Container(width: 12, height: 12, decoration: BoxDecoration(color: isActive ? _green : CkColors.neutral500, shape: BoxShape.circle, border: Border.all(color: cardBg, width: 2)))),
              ]),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w700, color: textClr), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  if (isBot) Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: _blue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                    child: Text('Bot', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w700, color: _blue))),
                ]),
                if (role.isNotEmpty) Text(role, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: _indigo)),
                const SizedBox(height: 6),
                // Hours this week
                Row(children: [
                  Icon(HugeIcons.strokeRoundedClock01, size: 12, color: _amber),
                  const SizedBox(width: 4),
                  Text('${h}h ${m}m esta semana', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: subClr)),
                ]),
              ])),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                icon: Icon(HugeIcons.strokeRoundedMoreVertical, size: 18, color: subClr),
                onSelected: (v) { if (v == 'edit') onEdit(); if (v == 'delete') onDelete(); },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(value: 'delete', child: Text('Eliminar', style: TextStyle(color: _red))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Grid Card ────────────────────────────────────────────────────────────────

class _EmployeeGridCard extends StatelessWidget {
  final Map<String, dynamic> employee;
  final double hours;
  final bool isDark;
  final Color cardBg, borderClr, textClr, subClr;
  final VoidCallback onTap;
  const _EmployeeGridCard({required this.employee, required this.hours, required this.isDark, required this.cardBg, required this.borderClr, required this.textClr, required this.subClr, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final name = (employee['name'] ?? 'Sin nombre').toString();
    final role = (employee['role'] ?? '').toString();
    final isActive = employee['status'] == 'Activo';
    final isBot = employee['type'] == 'bot';
    final imageUrl = (employee['image'] ?? '').toString();
    final h = hours.floor();
    final m = ((hours - h) * 60).round();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(18), border: Border.all(color: borderClr)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              // Avatar
              Stack(children: [
                CircleAvatar(radius: 30,
                  backgroundImage: _isValidUrl(imageUrl) ? CachedNetworkImageProvider(imageUrl) : null,
                  backgroundColor: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral100,
                  child: !_isValidUrl(imageUrl) ? Icon(isBot ? HugeIcons.strokeRoundedRobot01 : HugeIcons.strokeRoundedUser, size: 26, color: subClr) : null,
                ),
                Positioned(bottom: 0, right: 0, child: Container(width: 14, height: 14, decoration: BoxDecoration(color: isActive ? _green : CkColors.neutral500, shape: BoxShape.circle, border: Border.all(color: cardBg, width: 2)))),
              ]),
              const SizedBox(height: 10),
              // Name
              Text(name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w700, color: textClr), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
              if (role.isNotEmpty) Text(role, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: _indigo), maxLines: 1, overflow: TextOverflow.ellipsis),
              const Spacer(),
              // Hours
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(color: _amber.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(HugeIcons.strokeRoundedClock01, size: 12, color: _amber),
                  const SizedBox(width: 4),
                  Text('${h}h ${m}m', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: _amber)),
                ]),
              ),
              // Tags
              if (isBot) ...[
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(color: _blue.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                  child: Center(child: Text('Bot', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: _blue))),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
