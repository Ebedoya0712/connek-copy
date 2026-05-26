import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isValidUrl(String? url) =>
    url != null &&
    url.isNotEmpty &&
    (url.startsWith('http://') || url.startsWith('https://'));

// ─────────────────────────────────────────────────────────────────────────────
// Payroll Period
// ─────────────────────────────────────────────────────────────────────────────
enum _PayrollPeriod { week, biweekly, month }

// ─────────────────────────────────────────────────────────────────────────────
// PayrollPage — 100 % real-time via Supabase Realtime
// ─────────────────────────────────────────────────────────────────────────────
class PayrollPage extends StatefulWidget {
  final int businessId;

  const PayrollPage({super.key, required this.businessId});

  @override
  State<PayrollPage> createState() => _PayrollPageState();
}

class _PayrollPageState extends State<PayrollPage> {
  _PayrollPeriod _period = _PayrollPeriod.week;

  List<Map<String, dynamic>> _employees = [];

  // Raw sessions from DB — used both for initial calc and ticker updates
  List<Map<String, dynamic>> _rawSessions = [];

  // Computed hours per employee (recalculated every tick)
  Map<int, double> _periodHours = {};

  bool _loading = true;
  bool _liveConnected = false;

  RealtimeChannel? _realtimeChannel;
  Timer? _ticker;
  bool _disposed = false;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _loadData();
    _subscribeRealtime();
    // Recalc live hours every 30 s (active sessions have no clocked_out_at)
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) _recalcHours();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _removeRealtimeChannel();
    super.dispose();
  }

  // ── Realtime ──────────────────────────────────────────────────────────────

  void _subscribeRealtime() {
    _removeRealtimeChannel(); // safety: remove previous if any
    _realtimeChannel = Supabase.instance.client
        .channel('payroll_ws_${widget.businessId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'work_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'business_id',
            value: widget.businessId,
          ),
          callback: (_) => _loadData(), // full reload on any session event
        )
        .subscribe((status, [_]) {
          if (_disposed || !mounted) return;
          setState(() {
            _liveConnected = status == RealtimeSubscribeStatus.subscribed;
          });
        });
  }

  void _removeRealtimeChannel() {
    if (_realtimeChannel != null) {
      Supabase.instance.client.removeChannel(_realtimeChannel!);
      _realtimeChannel = null;
    }
  }

  // ── Date range helpers ────────────────────────────────────────────────────

  (DateTime, DateTime) _dateRange() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_period) {
      case _PayrollPeriod.week:
        return (today.subtract(Duration(days: now.weekday - 1)), now);
      case _PayrollPeriod.biweekly:
        final start = now.day <= 15
            ? DateTime(now.year, now.month, 1)
            : DateTime(now.year, now.month, 16);
        return (start, now);
      case _PayrollPeriod.month:
        return (DateTime(now.year, now.month, 1), now);
    }
  }

  // ── Data loading ──────────────────────────────────────────────────────────

  Future<void> _loadData() async {
    if (mounted) setState(() => _loading = true);
    try {
      final db = Supabase.instance.client;
      final (rangeStart, _) = _dateRange();

      final results = await Future.wait([
        db
            .from('employees')
            .select('id, name, image, role, price, frequency, currency')
            .eq('business_id', widget.businessId)
            .eq('status', 'Activo')
            .order('name'),
        db
            .from('work_sessions')
            .select('employee_id, clocked_in_at, clocked_out_at')
            .eq('business_id', widget.businessId)
            .gte('clocked_in_at', rangeStart.toIso8601String()),
      ]);

      if (!mounted) return;
      _employees = List<Map<String, dynamic>>.from(results[0] as List);
      _rawSessions = List<Map<String, dynamic>>.from(results[1] as List);
      _recalcHours();
      setState(() => _loading = false);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Recalculate hours from cache (no API call) ────────────────────────────
  //   Called both after loadData and every 30 s by ticker so active sessions
  //   (no clocked_out_at) keep accumulating in real-time.

  void _recalcHours() {
    final now = DateTime.now();
    final Map<int, double> hours = {};

    for (final s in _rawSessions) {
      final empId = (s['employee_id'] as num).toInt();
      final inAt = DateTime.parse(s['clocked_in_at'] as String);
      final outAt = s['clocked_out_at'] != null
          ? DateTime.parse(s['clocked_out_at'] as String)
          : now; // active session: count up to now
      final h = outAt.difference(inAt).inMinutes / 60.0;
      hours[empId] = (hours[empId] ?? 0) + h;
    }

    if (mounted) setState(() => _periodHours = hours);
  }

  // ── Pay calculations ──────────────────────────────────────────────────────

  double _hourlyRate(double price, String frequency) {
    switch (frequency) {
      case 'hourly':
        return price;
      case 'daily':
        return price / 8;
      case 'weekly':
        return price / 40;
      case 'monthly':
        return price / 160;
      default:
        return price / 160;
    }
  }

  double _empPay(Map<String, dynamic> emp) {
    final id = (emp['id'] as num).toInt();
    final hours = _periodHours[id] ?? 0;
    final price = (emp['price'] as num?)?.toDouble() ?? 0;
    final freq = (emp['frequency'] as String?) ?? 'monthly';
    return hours * _hourlyRate(price, freq);
  }

  double get _totalPay => _employees.fold(0.0, (s, e) => s + _empPay(e));

  double get _totalHours => _periodHours.values.fold(0.0, (s, h) => s + h);

  // ── Formatting ────────────────────────────────────────────────────────────

  String _formatCurrency(double amount) {
    if (amount >= 1000000) return '\$${(amount / 1000000).toStringAsFixed(1)}M';
    if (amount >= 1000) return '\$${(amount / 1000).toStringAsFixed(1)}k';
    return '\$${amount.toStringAsFixed(0)}';
  }

  String _formatHours(double h) {
    final hrs = h.truncate();
    final mins = ((h - hrs) * 60).round();
    if (hrs > 0) return '${hrs}h ${mins}m';
    return '${mins}m';
  }

  String _periodLabel() {
    switch (_period) {
      case _PayrollPeriod.week:
        return 'Esta semana';
      case _PayrollPeriod.biweekly:
        return 'Esta quincena';
      case _PayrollPeriod.month:
        return 'Este mes';
    }
  }

  String _dateRangeLabel() {
    final (start, end) = _dateRange();
    const months = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
                    'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
    final s = '${start.day} ${months[start.month - 1]}';
    final e = '${end.day} ${months[end.month - 1]}';
    return '$s – $e';
  }

  Future<void> _exportPdf() async {
    final sorted = [..._employees];
    sorted.sort((a, b) => _empPay(b).compareTo(_empPay(a)));

    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          // Header
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Nómina — ${_periodLabel()}',
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    _dateRangeLabel(),
                    style: const pw.TextStyle(
                      fontSize: 12,
                      color: PdfColors.grey600,
                    ),
                  ),
                ],
              ),
              pw.Text(
                'Total: ${_formatCurrency(_totalPay)}',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.green800,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            '${sorted.length} empleado${sorted.length != 1 ? 's' : ''} · ${_formatHours(_totalHours)} horas registradas',
            style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey600),
          ),
          pw.SizedBox(height: 16),
          pw.Divider(),
          pw.SizedBox(height: 8),
          // Table header
          pw.Container(
            color: PdfColors.grey200,
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: pw.Row(
              children: [
                pw.Expanded(
                    flex: 3,
                    child: pw.Text('#  Empleado',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10))),
                pw.Expanded(
                    child: pw.Text('Rol',
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10))),
                pw.Expanded(
                    child: pw.Text('Horas',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10))),
                pw.Expanded(
                    child: pw.Text('Tarifa/h',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10))),
                pw.Expanded(
                    child: pw.Text('Total',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 10))),
              ],
            ),
          ),
          // Rows
          ...sorted.asMap().entries.map((entry) {
            final i = entry.key;
            final emp = entry.value;
            final id = (emp['id'] as num).toInt();
            final hours = _periodHours[id] ?? 0;
            final price = (emp['price'] as num?)?.toDouble() ?? 0;
            final freq = (emp['frequency'] as String?) ?? 'monthly';
            final rate = _hourlyRate(price, freq);
            final pay = _empPay(emp);
            final bg = i.isEven ? PdfColors.white : PdfColors.grey50;

            return pw.Container(
              color: bg,
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: pw.Row(
                children: [
                  pw.Expanded(
                    flex: 3,
                    child: pw.Text(
                      '${i + 1}.  ${emp['name'] ?? '—'}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Text(
                      (emp['role'] ?? '—').toString(),
                      style: const pw.TextStyle(
                          fontSize: 9, color: PdfColors.grey600),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Text(
                      _formatHours(hours),
                      textAlign: pw.TextAlign.right,
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Text(
                      '\$${rate.toStringAsFixed(2)}/h',
                      textAlign: pw.TextAlign.right,
                      style: const pw.TextStyle(
                          fontSize: 9, color: PdfColors.grey700),
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Text(
                      _formatCurrency(pay),
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color:
                            pay > 0 ? PdfColors.green800 : PdfColors.grey500,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          pw.SizedBox(height: 8),
          pw.Divider(),
          // Total row
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'TOTAL NÓMINA',
                  style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold, fontSize: 12),
                ),
                pw.Text(
                  _formatCurrency(_totalPay),
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 14,
                    color: PdfColors.green800,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 24),
          pw.Text(
            'Generado el ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year} · Connek',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey500),
          ),
        ],
      ),
    );

    await Printing.layoutPdf(
      onLayout: (_) async => pdf.save(),
      name: 'nomina_${_period.name}_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final sorted = [..._employees];
    sorted.sort((a, b) => _empPay(b).compareTo(_empPay(a)));
    final maxPay = sorted.isNotEmpty ? _empPay(sorted.first) : 1.0;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      floatingActionButton: sorted.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: _loading ? null : _exportPdf,
              icon: const Icon(HugeIcons.strokeRoundedFile01),
              label: const Text('Exportar PDF'),
              backgroundColor: CkColors.success600,
              foregroundColor: CkColors.neutral0,
            )
          : null,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: theme.colorScheme.onSurface),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Text('Nómina', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: _HeroCard(
                loading: _loading,
                liveConnected: _liveConnected,
                totalPay: _totalPay,
                totalHours: _totalHours,
                employeeCount: _employees.length,
                periodLabel: _periodLabel(),
                dateRangeLabel: _dateRangeLabel(),
                onRefresh: _loadData,
                formatCurrency: _formatCurrency,
                formatHours: _formatHours,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _PeriodSelector(
              selected: _period,
              onChanged: (p) {
                setState(() {
                  _period = p;
                  _rawSessions = [];
                  _periodHours = {};
                });
                _loadData();
              },
            ),
          ),
          if (_loading)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else if (sorted.isEmpty)
            SliverFillRemaining(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('💼', style: TextStyle(fontSize: 48)),
                    const SizedBox(height: 12),
                    Text(
                      'Sin empleados activos',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Agrega empleados en OPS para ver su nómina',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Text(
                      '${sorted.length} persona${sorted.length != 1 ? 's' : ''}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _periodLabel(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((ctx, i) {
                  final emp = sorted[i];
                  final id = (emp['id'] as num).toInt();
                  final price = (emp['price'] as num?)?.toDouble() ?? 0;
                  final freq = (emp['frequency'] as String?) ?? 'monthly';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _EmployeePayCard(
                      rank: i + 1,
                      employee: emp,
                      hours: _periodHours[id] ?? 0,
                      estimatedPay: _empPay(emp),
                      maxPay: maxPay > 0 ? maxPay : 1,
                      hourlyRate: _hourlyRate(price, freq),
                      formatHours: _formatHours,
                      formatCurrency: _formatCurrency,
                    ),
                  );
                }, childCount: sorted.length),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Hero Card
// ─────────────────────────────────────────────────────────────────────────────
class _HeroCard extends StatelessWidget {
  final bool loading;
  final bool liveConnected;
  final double totalPay;
  final double totalHours;
  final int employeeCount;
  final String periodLabel;
  final String dateRangeLabel;
  final VoidCallback onRefresh;
  final String Function(double) formatCurrency;
  final String Function(double) formatHours;

  const _HeroCard({
    required this.loading,
    required this.liveConnected,
    required this.totalPay,
    required this.totalHours,
    required this.employeeCount,
    required this.periodLabel,
    required this.dateRangeLabel,
    required this.onRefresh,
    required this.formatCurrency,
    required this.formatHours,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [CkColors.neutral800, CkColors.neutral800]
              : [CkColors.success600, CkColors.success600],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: isDark ? CkBnk.bnk1.withValues(alpha: 0.4)
                : CkColors.success600.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: CkColors.neutral0.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('💰', style: TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Nóminas',
                      style: TextStyle(
                        color: CkColors.neutral0,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                        height: 1.1,
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          periodLabel,
                          style: TextStyle(
                            color: CkColors.neutral0.withValues(alpha: 0.65),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '($dateRangeLabel)',
                          style: TextStyle(
                            color: CkColors.neutral0.withValues(alpha: 0.45),
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Live indicator
                        _LiveDot(connected: liveConnected),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onRefresh,
                icon: Icon(
                  HugeIcons.strokeRoundedRefresh,
                  color: CkColors.neutral0.withValues(alpha: 0.8),
                ),
                style: IconButton.styleFrom(
                  backgroundColor: CkColors.neutral0.withValues(alpha: 0.1),
                  minimumSize: const Size(36, 36),
                  padding: const EdgeInsets.all(6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (loading)
            SizedBox(
              height: 56,
              child: Center(
                child: CircularProgressIndicator(
                  color: CkColors.neutral0.withValues(alpha: 0.8),
                  strokeWidth: 2,
                ),
              ),
            )
          else ...[
            Text(
              formatCurrency(totalPay),
              style: const TextStyle(
                color: CkColors.neutral0,
                fontSize: 44,
                fontWeight: FontWeight.w900,
                letterSpacing: -1.5,
                height: 1,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'estimado · ${formatHours(totalHours)} registradas',
              style: TextStyle(
                color: CkColors.neutral0.withValues(alpha: 0.65),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 20),
            Container(height: 1, color: CkColors.neutral0.withValues(alpha: 0.15)),
            const SizedBox(height: 16),
            Row(
              children: [
                _HeroStat(
                  emoji: '👤',
                  label: 'Empleados',
                  value: '$employeeCount',
                ),
                _HeroVDivider(),
                _HeroStat(
                  emoji: '⏱️',
                  label: 'Horas totales',
                  value: formatHours(totalHours),
                ),
                _HeroVDivider(),
                _HeroStat(
                  emoji: '📊',
                  label: 'Promedio/h',
                  value: employeeCount == 0 || totalHours == 0
                      ? '—'
                      : formatCurrency(totalPay / totalHours),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Live dot indicator
// ─────────────────────────────────────────────────────────────────────────────
class _LiveDot extends StatefulWidget {
  final bool connected;
  const _LiveDot({required this.connected});

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _anim = Tween(
      begin: 0.4,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.connected) {
      return Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: CkColors.warning500,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'conectando…',
            style: TextStyle(
              color: CkColors.neutral0.withValues(alpha: 0.5),
              fontSize: 10,
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        FadeTransition(
          opacity: _anim,
          child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: CkColors.success400,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          'En vivo',
          style: TextStyle(
            color: CkColors.neutral0.withValues(alpha: 0.7),
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String emoji;
  final String label;
  final String value;

  const _HeroStat({
    required this.emoji,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 12)),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: CkColors.neutral0.withValues(alpha: 0.55),
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              color: CkColors.neutral0,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroVDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 32,
      color: CkColors.neutral0.withValues(alpha: 0.15),
      margin: const EdgeInsets.symmetric(horizontal: 12),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Period Selector
// ─────────────────────────────────────────────────────────────────────────────
class _PeriodSelector extends StatelessWidget {
  final _PayrollPeriod selected;
  final void Function(_PayrollPeriod) onChanged;

  const _PeriodSelector({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Row(
        children: [
          _PeriodChip(
            label: '📅 Semana',
            active: selected == _PayrollPeriod.week,
            onTap: () => onChanged(_PayrollPeriod.week),
          ),
          const SizedBox(width: 8),
          _PeriodChip(
            label: '🗓 Quincena',
            active: selected == _PayrollPeriod.biweekly,
            onTap: () => onChanged(_PayrollPeriod.biweekly),
          ),
          const SizedBox(width: 8),
          _PeriodChip(
            label: '📆 Mes',
            active: selected == _PayrollPeriod.month,
            onTap: () => onChanged(_PayrollPeriod.month),
          ),
        ],
      ),
    );
  }
}

class _PeriodChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _PeriodChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? theme.colorScheme.primary
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(100),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: theme.colorScheme.primary.withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active
                ? theme.colorScheme.onPrimary
                : theme.colorScheme.onSurfaceVariant,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Employee Pay Card
// ─────────────────────────────────────────────────────────────────────────────
class _EmployeePayCard extends StatelessWidget {
  final int rank;
  final Map<String, dynamic> employee;
  final double hours;
  final double estimatedPay;
  final double maxPay;
  final double hourlyRate;
  final String Function(double) formatHours;
  final String Function(double) formatCurrency;

  const _EmployeePayCard({
    required this.rank,
    required this.employee,
    required this.hours,
    required this.estimatedPay,
    required this.maxPay,
    required this.hourlyRate,
    required this.formatHours,
    required this.formatCurrency,
  });

  static const _gold = CkColors.warning500;
  static const _silver = CkColors.neutral400;
  static const _bronze = CkColors.warning600;
  static const _blue = CkColors.info500;
  static const _green = CkColors.success500;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (employee['name'] ?? '').toString();
    final role = (employee['role'] ?? '').toString();
    final img = (employee['image'] ?? '').toString();
    final currency = (employee['currency'] as String?) ?? 'USD';
    final frequency = (employee['frequency'] as String?) ?? 'monthly';
    final initials = name.isNotEmpty ? name[0].toUpperCase() : '?';

    final medalEmoji = rank == 1
        ? '🥇'
        : rank == 2
        ? '🥈'
        : rank == 3
        ? '🥉'
        : null;

    final barColor = rank == 1
        ? _gold
        : rank == 2
        ? _silver
        : rank == 3
        ? _bronze
        : _blue;

    final payRatio = maxPay > 0 ? (estimatedPay / maxPay).clamp(0.0, 1.0) : 0.0;

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 30,
                child: medalEmoji != null
                    ? Text(
                        medalEmoji,
                        style: const TextStyle(fontSize: 20),
                        textAlign: TextAlign.center,
                      )
                    : Center(
                        child: Text(
                          '$rank',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              Stack(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundImage: _isValidUrl(img)
                        ? NetworkImage(img)
                        : null,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: !_isValidUrl(img)
                        ? Text(
                            initials,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          )
                        : null,
                  ),
                  if (hours > 0)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: _green,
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
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      role.isNotEmpty ? role : _frequencyLabel(frequency),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: estimatedPay > 0
                          ? _green.withValues(alpha: 0.12)
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      estimatedPay > 0 ? formatCurrency(estimatedPay) : '—',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: estimatedPay > 0
                            ? CkColors.success600
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    hours > 0
                        ? '${formatHours(hours)} · $currency${hourlyRate.toStringAsFixed(0)}/h'
                        : 'Sin horas · $currency${hourlyRate.toStringAsFixed(0)}/h',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(50),
            child: LinearProgressIndicator(
              value: payRatio,
              minHeight: 5,
              backgroundColor: barColor.withValues(alpha: 0.1),
              valueColor: AlwaysStoppedAnimation(barColor),
            ),
          ),
        ],
      ),
    );
  }

  String _frequencyLabel(String freq) {
    switch (freq) {
      case 'hourly':
        return 'Por hora';
      case 'daily':
        return 'Por día';
      case 'weekly':
        return 'Semanal';
      case 'monthly':
        return 'Mensual';
      default:
        return freq;
    }
  }
}
