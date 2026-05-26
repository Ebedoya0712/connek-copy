import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers/work_attendance_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isValidUrl(String? url) =>
    url != null &&
    url.isNotEmpty &&
    (url.startsWith('http://') || url.startsWith('https://'));

class AttendanceDashboardPage extends StatefulWidget {
  final int businessId;
  const AttendanceDashboardPage({super.key, required this.businessId});

  @override
  State<AttendanceDashboardPage> createState() => _AttendanceDashboardPageState();
}

class _AttendanceDashboardPageState extends State<AttendanceDashboardPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  List<Map<String, dynamic>> _employees = [];
  bool _loadingEmployees = true;
  Map<int, double> _weeklyHours = {};
  bool _loadingWeekly = true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadData();
        context.read<WorkAttendanceProvider>().subscribeRealtime(widget.businessId);
      }
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final provider = context.read<WorkAttendanceProvider>();
    await Future.wait([
      provider.fetchTodaySessions(widget.businessId),
      _loadEmployees(),
      _loadWeeklyHours(provider),
    ]);
  }

  Future<void> _loadEmployees() async {
    try {
      final res = await Supabase.instance.client
          .from('employees')
          .select('id, name, image, role, price, frequency')
          .eq('business_id', widget.businessId)
          .eq('status', 'Activo')
          .order('name');
      if (mounted) setState(() { _employees = List<Map<String, dynamic>>.from(res); _loadingEmployees = false; });
    } catch (_) {
      if (mounted) setState(() => _loadingEmployees = false);
    }
  }

  Future<void> _loadWeeklyHours(WorkAttendanceProvider provider) async {
    final hours = await provider.fetchWeeklyHours(widget.businessId);
    if (mounted) setState(() { _weeklyHours = hours; _loadingWeekly = false; });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral50;
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral900;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: textClr),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Text('Asistencia', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w800, color: textClr)),
                  const Spacer(),
                  GestureDetector(
                    onTap: _loadData,
                    child: Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(
                        color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(HugeIcons.strokeRoundedRefresh, size: 16, color: isDark ? CkColors.white54 : CkColors.black45),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Tabs
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              height: 44,
              decoration: BoxDecoration(
                color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: TabBar(
                controller: _tabCtrl,
                indicator: BoxDecoration(
                  color: isDark ? CkColors.white12 : CkColors.neutral0,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: isDark ? [] : [BoxShadow(color: CkColors.neutral1000.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 1))],
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                indicatorPadding: const EdgeInsets.all(3),
                dividerHeight: 0,
                labelColor: textClr,
                unselectedLabelColor: isDark ? CkColors.white38 : CkColors.black38,
                labelStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700),
                unselectedLabelStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w500),
                tabs: const [Tab(text: 'Hoy'), Tab(text: 'Esta semana')],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  _TodayTab(businessId: widget.businessId, employees: _employees, loadingEmployees: _loadingEmployees, isDark: isDark),
                  _WeeklyTab(employees: _employees, weeklyHours: _weeklyHours, loading: _loadingWeekly || _loadingEmployees, isDark: isDark),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Today Tab
// ─────────────────────────────────────────────────────────────────────────────
class _TodayTab extends StatelessWidget {
  final int businessId;
  final List<Map<String, dynamic>> employees;
  final bool loadingEmployees;
  final bool isDark;

  const _TodayTab({required this.businessId, required this.employees, required this.loadingEmployees, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final subClr = isDark ? CkColors.white54 : CkColors.black45;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderClr = isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral1000.withValues(alpha: 0.06);

    return Consumer<WorkAttendanceProvider>(
      builder: (ctx, provider, _) {
        if (provider.sessionsLoading || loadingEmployees) {
          return const Center(child: CircularProgressIndicator());
        }

        final activeSessions = provider.activeSessions;
        final allSessions = provider.todaySessions;

        final Map<int, WorkSession> latestSessions = {};
        for (final s in allSessions) {
          final existing = latestSessions[s.employeeId];
          if (existing == null || s.clockedInAt.isAfter(existing.clockedInAt)) {
            latestSessions[s.employeeId] = s;
          }
        }

        // All sessions per employee (for detail view)
        final Map<int, List<WorkSession>> allSessionsByEmployee = {};
        for (final s in allSessions) {
          allSessionsByEmployee.putIfAbsent(s.employeeId, () => []).add(s);
        }
        for (final list in allSessionsByEmployee.values) {
          list.sort((a, b) => b.clockedInAt.compareTo(a.clockedInAt));
        }

        double totalHoursToday = 0;
        for (final s in allSessions) {
          totalHoursToday += s.elapsed.inMinutes / 60.0;
        }

        final now = DateTime.now();
        final dateStr = '${_weekdayName(now.weekday)}, ${now.day}/${now.month}/${now.year}';

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            // Stats
            Row(
              children: [
                _StatCard(value: '${activeSessions.length}', label: 'Activos', icon: HugeIcons.strokeRoundedCheckmarkCircle01, color: CkColors.success500, isDark: isDark),
                const SizedBox(width: 10),
                _StatCard(value: _formatHours(totalHoursToday), label: 'Horas hoy', icon: HugeIcons.strokeRoundedClock01, color: CkColors.info500, isDark: isDark),
                const SizedBox(width: 10),
                _StatCard(value: '${allSessions.length}', label: 'Registros', icon: HugeIcons.strokeRoundedTask01, color: CkColors.secondary500, isDark: isDark),
              ],
            ),
            const SizedBox(height: 8),
            Center(child: Text(dateStr, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: subClr))),
            const SizedBox(height: 20),

            // Employee list
            Text('Equipo', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w800, color: textClr)),
            const SizedBox(height: 10),
            if (employees.isEmpty)
              Center(child: Text('Sin empleados activos', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: subClr)))
            else
              ...employees.map((emp) {
                final id = (emp['id'] as num).toInt();
                final session = latestSessions[id];
                final isActive = session?.isActive == true;
                final sessions = allSessionsByEmployee[id] ?? [];
                return _EmployeeAttendanceCard(
                  employee: emp, session: session, isActive: isActive,
                  allSessions: sessions, isDark: isDark, cardBg: cardBg, borderClr: borderClr,
                  textClr: textClr, subClr: subClr,
                );
              }),
          ],
        );
      },
    );
  }

  String _formatHours(double h) {
    final hrs = h.truncate();
    final mins = ((h - hrs) * 60).round();
    if (hrs > 0) return '${hrs}h ${mins}m';
    return '${mins}m';
  }

  String _weekdayName(int wd) {
    const names = ['', 'Lun', 'Mar', 'Mie', 'Jue', 'Vie', 'Sab', 'Dom'];
    return names[wd];
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Employee Attendance Card — expandable with session details
// ─────────────────────────────────────────────────────────────────────────────
class _EmployeeAttendanceCard extends StatefulWidget {
  final Map<String, dynamic> employee;
  final WorkSession? session;
  final bool isActive;
  final List<WorkSession> allSessions;
  final bool isDark;
  final Color cardBg, borderClr, textClr, subClr;

  const _EmployeeAttendanceCard({
    required this.employee, required this.session, required this.isActive,
    required this.allSessions, required this.isDark, required this.cardBg,
    required this.borderClr, required this.textClr, required this.subClr,
  });

  @override
  State<_EmployeeAttendanceCard> createState() => _EmployeeAttendanceCardState();
}

class _EmployeeAttendanceCardState extends State<_EmployeeAttendanceCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final emp = widget.employee;
    final name = (emp['name'] ?? '').toString();
    final role = (emp['role'] ?? '').toString();
    final img = (emp['image'] ?? '').toString();
    final initials = name.isNotEmpty ? name[0].toUpperCase() : '?';

    String statusText;
    Color statusColor;
    if (widget.isActive && widget.session != null) {
      statusText = 'Activo · ${widget.session!.formattedElapsed}';
      statusColor = CkColors.success500;
    } else if (widget.session != null && !widget.session!.isActive) {
      final out = widget.session!.clockedOutAt!;
      statusText = 'Salio ${out.hour}:${out.minute.toString().padLeft(2, '0')}';
      statusColor = widget.isDark ? CkColors.white38 : CkColors.black38;
    } else {
      statusText = 'Sin registro';
      statusColor = widget.isDark ? CkColors.white24 : CkColors.black26;
    }

    // Total hours today for this employee
    double totalHours = 0;
    for (final s in widget.allSessions) {
      totalHours += s.elapsed.inMinutes / 60.0;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: widget.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: widget.isActive
                ? CkColors.success500.withValues(alpha: 0.3)
                : widget.borderClr,
          ),
        ),
        child: Column(
          children: [
            // Main row — tap to expand
            GestureDetector(
              onTap: widget.allSessions.isNotEmpty ? () => setState(() => _expanded = !_expanded) : null,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    // Avatar with status dot
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundImage: _isValidUrl(img) ? NetworkImage(img) : null,
                          backgroundColor: widget.isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral100,
                          child: !_isValidUrl(img)
                              ? Text(initials, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w700, color: widget.textClr))
                              : null,
                        ),
                        Positioned(
                          bottom: 0, right: 0,
                          child: Container(
                            width: 12, height: 12,
                            decoration: BoxDecoration(
                              color: widget.isActive ? CkColors.success500 : (widget.isDark ? CkColors.white24 : CkColors.neutral300),
                              shape: BoxShape.circle,
                              border: Border.all(color: widget.cardBg, width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    // Name + role
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w700, color: widget.textClr)),
                          if (role.isNotEmpty)
                            Text(role, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: widget.subClr)),
                        ],
                      ),
                    ),
                    // Status + hours
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(statusText, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: statusColor)),
                        ),
                        if (totalHours > 0) ...[
                          const SizedBox(height: 4),
                          Text('${totalHours.toStringAsFixed(1)}h total', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w600, color: CkColors.info500)),
                        ],
                      ],
                    ),
                    if (widget.allSessions.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(HugeIcons.strokeRoundedArrowDown01, size: 16, color: widget.subClr),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // Expanded detail — list of all sessions today
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 200),
              crossFadeState: _expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              firstChild: const SizedBox.shrink(),
              secondChild: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Divider(color: widget.borderClr, height: 1),
                    const SizedBox(height: 10),
                    Text('Registros de hoy', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: widget.subClr)),
                    const SizedBox(height: 8),
                    ...widget.allSessions.map((s) => _SessionRow(session: s, isDark: widget.isDark, textClr: widget.textClr, subClr: widget.subClr)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Session detail row
// ─────────────────────────────────────────────────────────────────────────────
class _SessionRow extends StatelessWidget {
  final WorkSession session;
  final bool isDark;
  final Color textClr, subClr;

  const _SessionRow({required this.session, required this.isDark, required this.textClr, required this.subClr});

  @override
  Widget build(BuildContext context) {
    final inAt = session.clockedInAt.toLocal();
    final outAt = session.clockedOutAt?.toLocal();
    final inStr = '${inAt.hour.toString().padLeft(2, '0')}:${inAt.minute.toString().padLeft(2, '0')}';
    final outStr = outAt != null
        ? '${outAt.hour.toString().padLeft(2, '0')}:${outAt.minute.toString().padLeft(2, '0')}'
        : 'En curso';
    final elapsed = session.elapsed;
    final h = elapsed.inHours;
    final m = elapsed.inMinutes.remainder(60);
    final durationStr = h > 0 ? '${h}h ${m}m' : '${m}m';
    final isActive = session.isActive;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark
              ? (isActive ? CkColors.success500.withValues(alpha: 0.08) : CkColors.neutral0.withValues(alpha: 0.03))
              : (isActive ? CkColors.success500.withValues(alpha: 0.05) : CkColors.neutral50),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive
                ? CkColors.success500.withValues(alpha: 0.2)
                : (isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral1000.withValues(alpha: 0.04)),
          ),
        ),
        child: Row(
          children: [
            // Timeline dot
            Container(
              width: 8, height: 8,
              decoration: BoxDecoration(
                color: isActive ? CkColors.success500 : CkColors.info500,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            // In time
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Entrada', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: subClr)),
                Text(inStr, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700, color: textClr)),
              ],
            ),
            const SizedBox(width: 16),
            // Arrow
            Icon(HugeIcons.strokeRoundedArrowRight01, size: 14, color: subClr),
            const SizedBox(width: 16),
            // Out time
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Salida', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: subClr)),
                Text(outStr, style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13, fontWeight: FontWeight.w700,
                    color: isActive ? CkColors.success500 : textClr)),
              ],
            ),
            const Spacer(),
            // Duration
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: CkColors.info500.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(durationStr, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: CkColors.info500)),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Weekly Tab
// ─────────────────────────────────────────────────────────────────────────────
class _WeeklyTab extends StatelessWidget {
  final List<Map<String, dynamic>> employees;
  final Map<int, double> weeklyHours;
  final bool loading;
  final bool isDark;

  const _WeeklyTab({required this.employees, required this.weeklyHours, required this.loading, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final subClr = isDark ? CkColors.white54 : CkColors.black45;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderClr = isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral1000.withValues(alpha: 0.06);

    if (loading) return const Center(child: CircularProgressIndicator());

    final ranked = [...employees];
    ranked.sort((a, b) {
      final hA = weeklyHours[(a['id'] as num).toInt()] ?? 0;
      final hB = weeklyHours[(b['id'] as num).toInt()] ?? 0;
      return hB.compareTo(hA);
    });

    final maxHours = ranked.isNotEmpty ? (weeklyHours[(ranked.first['id'] as num).toInt()] ?? 1.0) : 1.0;
    final totalPay = _totalWeeklyPay(ranked);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        // Total pay card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [CkColors.neutral900, CkColors.success900]
                  : [CkColors.success100, CkColors.success50],
              begin: Alignment.topLeft, end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CkColors.success500.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: CkColors.success500.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(HugeIcons.strokeRoundedMoney01, color: CkColors.success500, size: 22),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Estimado nomina', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? CkColors.success400 : CkColors.success800)),
                  Text('\$${totalPay.toStringAsFixed(2)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 26, fontWeight: FontWeight.w900, color: isDark ? CkColors.neutral0 : CkColors.neutral900)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        Text('Ranking semanal', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w800, color: textClr)),
        const SizedBox(height: 4),
        Text('Horas trabajadas · mayor a menor', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subClr)),
        const SizedBox(height: 14),

        ...ranked.asMap().entries.map((entry) {
          final rank = entry.key + 1;
          final emp = entry.value;
          final id = (emp['id'] as num).toInt();
          final hours = weeklyHours[id] ?? 0;
          final price = (emp['price'] as num?)?.toDouble() ?? 0;
          final frequency = (emp['frequency'] as String?) ?? 'monthly';
          final hourlyRate = _hourlyRate(price, frequency);
          final estPay = hours * hourlyRate;

          return _RankedRow(
            rank: rank, employee: emp, hours: hours, maxHours: maxHours > 0 ? maxHours : 1,
            estimatedPay: estPay, isDark: isDark, cardBg: cardBg, borderClr: borderClr,
            textClr: textClr, subClr: subClr,
          );
        }),
      ],
    );
  }

  double _hourlyRate(double price, String frequency) {
    switch (frequency) {
      case 'hourly': return price;
      case 'daily': return price / 8;
      case 'weekly': return price / 40;
      case 'monthly': return price / 160;
      default: return price / 160;
    }
  }

  double _totalWeeklyPay(List<Map<String, dynamic>> employees) {
    double total = 0;
    for (final emp in employees) {
      final id = (emp['id'] as num).toInt();
      final hours = weeklyHours[id] ?? 0;
      final price = (emp['price'] as num?)?.toDouble() ?? 0;
      final freq = (emp['frequency'] as String?) ?? 'monthly';
      total += hours * _hourlyRate(price, freq);
    }
    return total;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Stat Card
// ─────────────────────────────────────────────────────────────────────────────
class _StatCard extends StatelessWidget {
  final String value, label;
  final IconData icon;
  final Color color;
  final bool isDark;

  const _StatCard({required this.value, required this.label, required this.icon, required this.color, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(height: 6),
            Text(value, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w800, color: color)),
            Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: isDark ? CkColors.white54 : CkColors.black45)),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Ranked row
// ─────────────────────────────────────────────────────────────────────────────
class _RankedRow extends StatelessWidget {
  final int rank;
  final Map<String, dynamic> employee;
  final double hours, maxHours, estimatedPay;
  final bool isDark;
  final Color cardBg, borderClr, textClr, subClr;

  const _RankedRow({
    required this.rank, required this.employee, required this.hours,
    required this.maxHours, required this.estimatedPay, required this.isDark,
    required this.cardBg, required this.borderClr, required this.textClr, required this.subClr,
  });

  @override
  Widget build(BuildContext context) {
    final name = (employee['name'] ?? '').toString();
    final img = (employee['image'] ?? '').toString();
    final initials = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final barWidth = hours > 0 ? (hours / maxHours).clamp(0.0, 1.0) : 0.0;
    final hStr = hours > 0 ? '${hours.truncate()}h ${((hours - hours.truncate()) * 60).round()}m' : '0m';

    Color rankColor;
    if (rank == 1) rankColor = CkColors.warning400;
    else if (rank == 2) rankColor = CkColors.neutral300;
    else if (rank == 3) rankColor = CkColors.warning600;
    else rankColor = subClr;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderClr),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(
                    color: rankColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text('$rank', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w800, color: rankColor)),
                  ),
                ),
                const SizedBox(width: 10),
                CircleAvatar(
                  radius: 18,
                  backgroundImage: _isValidUrl(img) ? NetworkImage(img) : null,
                  backgroundColor: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral100,
                  child: !_isValidUrl(img)
                      ? Text(initials, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w700, color: textClr))
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700, color: textClr)),
                      Text(hStr, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: CkColors.info500)),
                    ],
                  ),
                ),
                if (estimatedPay > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: CkColors.success500.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('\$${estimatedPay.toStringAsFixed(0)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: CkColors.success500)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(50),
              child: LinearProgressIndicator(
                value: barWidth,
                minHeight: 5,
                backgroundColor: CkColors.info500.withValues(alpha: 0.1),
                color: CkColors.info500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
