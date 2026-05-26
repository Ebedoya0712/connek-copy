import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/office/providers/office_provider.dart';
import 'package:connek_frontend/features/office/staff/widgets/create_employee_wizard.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_create_booking.dart';
import 'package:connek_frontend/features/sell/presentation/views/finances/business_invoice_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_proposal_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_create_lead.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Office Dashboard Widget — Panel de control con KPIs y alertas
// ─────────────────────────────────────────────────────────────────────────────
class OfficeDashboardWidget extends ConsumerStatefulWidget {
  const OfficeDashboardWidget({super.key});

  @override
  ConsumerState<OfficeDashboardWidget> createState() =>
      _OfficeDashboardWidgetState();
}

class _OfficeDashboardWidgetState extends ConsumerState<OfficeDashboardWidget> {
  Future<Map<String, dynamic>>? _metricsFuture;
  int? _lastBusinessId;

  Future<List<Map<String, dynamic>>> _safeSelect(
    Future<dynamic> Function() query,
    String label,
    {Future<dynamic> Function()? fallbackQuery}
  ) async {
    try {
      final rows = await query();
      if (rows is List) {
        return rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      if (rows is Map) {
        return [Map<String, dynamic>.from(rows)];
      }
      return const <Map<String, dynamic>>[];
    } catch (e) {
      if (fallbackQuery != null) {
        try {
          final rows = await fallbackQuery();
          if (rows is List) {
            return rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          }
          if (rows is Map) {
            return [Map<String, dynamic>.from(rows)];
          }
        } catch (_) {
          // Keep original error log below if fallback also fails.
        }
      }
      debugPrint('OfficeDashboard query failed ($label): $e');
      return const <Map<String, dynamic>>[];
    }
  }

  void _ensureLoaded(int businessId) {
    if (_lastBusinessId == businessId && _metricsFuture != null) return;
    _lastBusinessId = businessId;
    _metricsFuture = _fetchMetrics(businessId);
  }

  Future<Map<String, dynamic>> _fetchMetrics(int businessId) async {
    final db = Supabase.instance.client;
    final now = DateTime.now();
    final startOfMonth =
        DateTime(now.year, now.month, 1).toUtc().toIso8601String();
    final startOfDay =
        DateTime(now.year, now.month, now.day).toUtc().toIso8601String();
    final endOfDay = DateTime(now.year, now.month, now.day, 23, 59, 59)
        .toUtc()
        .toIso8601String();

    final results = await Future.wait<List<Map<String, dynamic>>>([
      // 1. Invoices this month
      _safeSelect(
        () => db
            .from('booking_invoices')
            .select('total_amount_cents, payment_status')
            .eq('business_id', businessId)
            .gte('created_at', startOfMonth),
        'booking_invoices',
      ),
      // 2. All bookings (for status counts)
      _safeSelect(
        () => db.from('bookings').select('status').eq('business_id', businessId),
        'bookings-status',
      ),
      // 3. Resources with low stock
      _safeSelect(
        () => db
            .from('resources')
            .select('id, name, stock_quantity, min_stock_level, resource_type')
            .eq('business_id', businessId)
            .eq('track_stock', true)
            .eq('active', true),
        'resources',
        fallbackQuery: () => db
            .from('resources')
            .select('id, name, stock_quantity, resource_type')
            .eq('business_id', businessId)
            .eq('track_stock', true)
            .eq('active', true),
      ),
      // 4. Today's bookings
      _safeSelect(
        () => db
            .from('bookings')
            .select(
                'id, start_time_utc, end_time_utc, status, '
                'client:client_id(first_name, last_name), '
                'service:service_id(name), resource:resource_id(name)')
            .eq('business_id', businessId)
            .gte('start_time_utc', startOfDay)
            .lte('start_time_utc', endOfDay)
            .order('start_time_utc'),
        'bookings-today',
      ),
      // 5. Active employees
      _safeSelect(
        () => db
            .from('employees')
            .select('id, name, image, status')
            .eq('business_id', businessId)
            .eq('status', 'Activo'),
        'employees',
      ),
    ]);

    final invoices = results[0];
    final bookings = results[1];
    final resources = results[2];
    final todayBookings = results[3];
    final activeEmployees = results[4];

    // Revenue & invoice stats
    double revenueMonth = 0;
    int pendingVerification = 0;
    int pendingPayment = 0;
    for (final inv in invoices) {
      final status = (inv['payment_status'] ?? 'pending').toString();
      if (status == 'verified' || status == 'wallet_paid') {
        revenueMonth +=
            (inv['total_amount_cents'] as num?)?.toDouble() ?? 0;
      }
      if (status == 'proof_submitted') pendingVerification++;
      if (status == 'pending') pendingPayment++;
    }

    // Booking counts
    int bookingsPending = 0, bookingsActive = 0;
    for (final b in bookings) {
      switch ((b['status'] ?? '').toString()) {
        case 'pending':
          bookingsPending++;
          break;
        case 'confirmed':
        case 'in_progress':
          bookingsActive++;
          break;
      }
    }

    // Low stock: stock_quantity <= min_stock_level (default 5)
    final lowStock = resources.where((r) {
      final qty = (r['stock_quantity'] as num?)?.toInt() ?? 0;
      final min = (r['min_stock_level'] as num?)?.toInt() ?? 5;
      return qty <= min;
    }).toList();

    return {
      'revenueMonth': revenueMonth,
      'pendingVerification': pendingVerification,
      'pendingPayment': pendingPayment,
      'bookingsPending': bookingsPending,
      'bookingsActive': bookingsActive,
      'lowStock': lowStock,
      'todayBookings': todayBookings,
      'activeEmployees': activeEmployees,
    };
  }

  void _refresh(int businessId) {
    setState(() {
      _metricsFuture = _fetchMetrics(businessId);
      _lastBusinessId = businessId;
    });
  }

  void _goToTab(int index) {
    final safeIndex = (index >= 0 && index <= 3) ? index : 1;
    ref.read(officeSelectedIndexProvider.notifier).updateIndex(safeIndex);
  }

  @override
  Widget build(BuildContext context) {
    final businessAsync = ref.watch(businessProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (businessAsync.hasError) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(HugeIcons.strokeRoundedAlert01, color: CkColors.error500, size: 42),
                const SizedBox(height: 10),
                Text(
                  'No se pudo cargar el dashboard',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  '${businessAsync.error}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                AppButton.outline(
                  text: 'Reintentar',
                  icon: HugeIcons.strokeRoundedRefresh,
                  onPressed: () => ref.invalidate(businessProvider),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (businessAsync.isLoading && !businessAsync.hasValue) {
      return const Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final businessId = businessAsync.value?.businessProfile?['id'] as int?;
    if (businessId != null && businessId != 0) _ensureLoaded(businessId);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Positioned(
            top: -120,
            right: -90,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CkColors.info500.withValues(alpha: isDark ? 0.11 : 0.16),
              ),
            ),
          ),
          Positioned(
            top: 170,
            left: -70,
            child: Container(
              width: 210,
              height: 210,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CkColors.success500.withValues(alpha: isDark ? 0.10 : 0.13),
              ),
            ),
          ),
          Column(
            children: [
              const SizedBox(height: 40),
              Expanded(
                child: businessId == null || businessId == 0
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(HugeIcons.strokeRoundedStore01, size: 38),
                              const SizedBox(height: 10),
                              const Text(
                                'No encontramos un negocio activo para este usuario.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              AppButton.outline(
                                text: 'Reintentar',
                                icon: HugeIcons.strokeRoundedRefresh,
                                onPressed: () => ref.invalidate(businessProvider),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () async => _refresh(businessId),
                        child: FutureBuilder<Map<String, dynamic>>(
                          future: _metricsFuture,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            if (snapshot.hasError) {
                              return Center(
                                  child: Text('Error: ${snapshot.error}'));
                            }
                            return _buildContent(
                                context, snapshot.data ?? {}, businessId);
                          },
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, int? businessId, Map<String, dynamic> m) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final now = DateTime.now();
    const days = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
    const months = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
    final dateStr = '${days[now.weekday - 1]}, ${now.day} ${months[now.month - 1]}';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Backoffice',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                dateStr,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  color: isDark ? CkColors.white38 : CkColors.neutral400,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Actualizar',
          onPressed: businessId == null ? null : () => _refresh(businessId),
          icon: Icon(HugeIcons.strokeRoundedRefresh, size: 18,
              color: isDark ? CkColors.white38 : CkColors.neutral400),
        ),
      ],
    );
  }

  Widget _buildContent(
      BuildContext context, Map<String, dynamic> m, int businessId) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
      children: [
        const SizedBox(height: 120),
        _buildHeader(context, businessId, m),
        const SizedBox(height: 20),
        _buildKpiStrip(context, m),
        const SizedBox(height: 24),
        _buildAlertsInline(context, m),
        _buildTodayFlat(context, m),
        const SizedBox(height: 24),
        _buildQuickActions(context),
        const SizedBox(height: 24),
        _buildTeamStrip(context, m),
      ],
    );
  }

  // ─── KPI row ────────────────────────────────────────────────────────────────

  // ignore: unused_element
  Widget _buildKpiRow(BuildContext context, Map<String, dynamic> m) {
    final revenue = (m['revenueMonth'] as double? ?? 0) / 100;
    final pendingVerif = m['pendingVerification'] as int? ?? 0;
    final bookingsActive = m['bookingsActive'] as int? ?? 0;
    final lowStockCount = (m['lowStock'] as List? ?? []).length;

    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.55,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _KpiCard(
          icon: HugeIcons.strokeRoundedMoney01,
          color: CkColors.success500,
          label: 'Ingresos',
          value: '\$${revenue.toStringAsFixed(0)}',
          sub: 'Este mes',
          onTap: () => _goToTab(1),
        ),
        _KpiCard(
          icon: HugeIcons.strokeRoundedCalendar01,
          color: CkColors.info500,
          label: 'Activas',
          value: '$bookingsActive',
          sub: 'Reservaciones',
          onTap: () => _goToTab(1),
        ),
        _KpiCard(
          icon: HugeIcons.strokeRoundedReceiptDollar,
          color: CkColors.secondary500,
          label: 'Facturas',
          value: '$pendingVerif',
          sub: 'Por verificar',
          hasBadge: pendingVerif > 0,
          onTap: () => _goToTab(1),
        ),
        _KpiCard(
          icon: HugeIcons.strokeRoundedPackage,
          color: CkColors.warning500,
          label: 'Stock bajo',
          value: '$lowStockCount',
          sub: 'Recursos',
          hasBadge: lowStockCount > 0,
          onTap: () => _goToTab(1),
        ),
      ],
    );
  }

  // ─── Alerts ─────────────────────────────────────────────────────────────────

  Widget _buildAlertsInline(BuildContext context, Map<String, dynamic> m) {
    final pendingVerif  = m['pendingVerification'] as int? ?? 0;
    final bookingsPend  = m['bookingsPending']     as int? ?? 0;
    final lowStock      = m['lowStock']            as List? ?? [];

    if (pendingVerif == 0 && bookingsPend == 0 && lowStock.isEmpty) {
      return const SizedBox.shrink();
    }

    final alerts = <({Color color, String text})>[];
    if (pendingVerif > 0) {
      alerts.add((color: CkColors.secondary500, text: '$pendingVerif comprobante${pendingVerif > 1 ? 's' : ''} por verificar'));
    }
    if (bookingsPend > 0) {
      alerts.add((color: CkColors.warning500, text: '$bookingsPend reservación${bookingsPend > 1 ? 'es' : ''} sin confirmar'));
    }
    for (final r in lowStock.take(2)) {
      final name = (r['name'] ?? 'Recurso').toString();
      final qty  = (r['stock_quantity'] as num?)?.toInt() ?? 0;
      alerts.add((color: CkColors.error500, text: 'Stock bajo: $name ($qty)'));
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel(label: 'ALERTAS', icon: HugeIcons.strokeRoundedAlert01, color: CkColors.error500),
          const SizedBox(height: 10),
          ...alerts.map((a) => GestureDetector(
            onTap: () => _goToTab(1),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 30,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      color: a.color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Expanded(
                    child: Text(a.text,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: a.color)),
                  ),
                  Icon(HugeIcons.strokeRoundedArrowRight01, size: 14, color: a.color.withValues(alpha: 0.5)),
                ],
              ),
            ),
          )),
        ],
      ),
    );
  }

  // ─── KPI strip ──────────────────────────────────────────────────────────────

  Widget _buildKpiStrip(BuildContext context, Map<String, dynamic> m) {
    final revenue       = (m['revenueMonth']       as double? ?? 0) / 100;
    final bookingsActive= m['bookingsActive']       as int? ?? 0;
    final pendingPayment= m['pendingPayment']       as int? ?? 0;
    final lowStockCount = (m['lowStock'] as List? ?? []).length;

    final items = [
      (icon: HugeIcons.strokeRoundedMoney01,       color: CkColors.success500, value: '\$${revenue.toStringAsFixed(0)}', label: 'Ingresos',   alert: false),
      (icon: HugeIcons.strokeRoundedCalendar01,    color: CkColors.info500, value: '$bookingsActive',                  label: 'Activas',    alert: false),
      (icon: HugeIcons.strokeRoundedReceiptDollar, color: CkColors.secondary500, value: '$pendingPayment',                  label: 'Por cobrar', alert: pendingPayment > 0),
      (icon: HugeIcons.strokeRoundedPackage,       color: CkColors.warning500, value: '$lowStockCount',                   label: 'Stock bajo', alert: lowStockCount > 0),
    ];

    return SizedBox(
      height: 78,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final it = items[i];
          return _KpiChip(icon: it.icon, color: it.color, value: it.value, label: it.label, alert: it.alert);
        },
      ),
    );
  }

  // ─── Today's bookings ───────────────────────────────────────────────────────

  Widget _buildTodayFlat(BuildContext context, Map<String, dynamic> m) {
    final theme    = Theme.of(context);
    final isDark   = theme.brightness == Brightness.dark;
    final bookings = m['todayBookings'] as List? ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(
          label: 'HOY',
          icon: HugeIcons.strokeRoundedCalendar01,
          color: CkColors.info500,
          trailing: bookings.isEmpty ? null : '${bookings.length} reservacion${bookings.length != 1 ? 'es' : ''}',
        ),
        const SizedBox(height: 10),
        if (bookings.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('Sin reservaciones hoy',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          )
        else
          ...bookings.take(5).map<Widget>((b) {
            final client  = b['client']  as Map<String, dynamic>?;
            final name    = '${client?['first_name'] ?? ''} ${client?['last_name'] ?? ''}'.trim();
            final service = (b['service'] as Map<String, dynamic>?)?['name'] as String? ?? '';
            String time   = '--:--';
            final raw = b['start_time_utc'];
            if (raw != null) {
              try {
                final dt = DateTime.parse(raw.toString()).toLocal();
                time = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
              } catch (_) {}
            }
            return _BookingRow(
              time: time,
              name: name.isEmpty ? 'Cliente' : name,
              service: service,
              status: (b['status'] ?? 'pending').toString(),
              isDark: isDark,
            );
          }),
        if (bookings.length > 5)
          GestureDetector(
            onTap: () => _goToTab(1),
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Ver todas (${bookings.length}) →',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: theme.colorScheme.primary),
              ),
            ),
          ),
      ],
    );
  }

  // ─── Quick actions ──────────────────────────────────────────────────────────

  void _openSheet(BuildContext context, Widget sheet) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => sheet,
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final items = [
      (icon: HugeIcons.strokeRoundedCalendar01,    color: CkColors.info500, label: 'Reserva',   onTap: () => _openSheet(context, const BusinessSheetCreateBooking())),
      (icon: HugeIcons.strokeRoundedReceiptDollar, color: CkColors.secondary500, label: 'Factura',    onTap: () => _openSheet(context, const BusinessInvoiceSheet())),
      (icon: HugeIcons.strokeRoundedFile01,        color: CkColors.info500, label: 'Cotización', onTap: () => _openSheet(context, const BusinessProposalSheet())),
      (icon: HugeIcons.strokeRoundedUser,          color: CkColors.success500, label: 'Cliente',    onTap: () => _openSheet(context, const BusinessSheetCreateLead())),
      (icon: HugeIcons.strokeRoundedUserAdd01,     color: CkColors.warning500, label: 'Empleado',   onTap: () {
        final bId = _lastBusinessId;
        if (bId != null) {
          _openSheet(context, CreateEmployeeWizard(businessId: bId));
        }
      }),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(label: 'ACCIONES', icon: HugeIcons.strokeRoundedFlash, color: CkColors.secondary500),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: items.map((it) => _ActionIcon(
            icon: it.icon, color: it.color, label: it.label,
            onTap: it.onTap, isDark: isDark,
          )).toList(),
        ),
      ],
    );
  }

  // ─── Team strip ─────────────────────────────────────────────────────────────

  Widget _buildTeamStrip(BuildContext context, Map<String, dynamic> m) {
    final theme     = Theme.of(context);
    final employees = m['activeEmployees'] as List? ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(
          label: 'EQUIPO ACTIVO',
          icon: HugeIcons.strokeRoundedUserGroup,
          color: CkColors.success500,
          trailing: '${employees.length} disponible${employees.length != 1 ? 's' : ''}',
        ),
        const SizedBox(height: 14),
        if (employees.isEmpty)
          Text('Sin empleados activos',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant))
        else
          SizedBox(
            height: 74,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: employees.length > 10 ? 10 : employees.length,
              separatorBuilder: (_, __) => const SizedBox(width: 16),
              itemBuilder: (_, i) {
                final emp      = employees[i] as Map<String, dynamic>;
                final name     = (emp['name'] ?? '').toString();
                final first    = name.split(' ').first;
                final initials = name.isNotEmpty
                    ? name.split(' ').map((w) => w.isNotEmpty ? w[0] : '').take(2).join().toUpperCase()
                    : '?';
                final imageUrl = emp['image'] as String?;
                return Column(
                  children: [
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          backgroundImage: (imageUrl != null && imageUrl.isNotEmpty) ? NetworkImage(imageUrl) : null,
                          child: (imageUrl == null || imageUrl.isEmpty)
                              ? Text(initials, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: theme.colorScheme.onPrimaryContainer))
                              : null,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 10, height: 10,
                            decoration: BoxDecoration(
                              color: CkColors.success500,
                              shape: BoxShape.circle,
                              border: Border.all(color: theme.colorScheme.surface, width: 1.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(first, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-widgets
// ─────────────────────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final String? trailing;

  const _SectionLabel({required this.label, required this.icon, required this.color, this.trailing});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lineColor = (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.07);
    return Row(
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 5),
        Text(label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: isDark ? CkColors.white38 : CkColors.neutral400,
            )),
        const SizedBox(width: 8),
        Expanded(child: Container(height: 1, color: lineColor)),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          Text(trailing!,
              style: TextStyle(
                fontSize: 11,
                color: isDark ? CkColors.white24 : CkColors.neutral300,
              )),
        ],
      ],
    );
  }
}

class _KpiChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final bool alert;

  const _KpiChip({required this.icon, required this.color, required this.value, required this.label, this.alert = false});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 112,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.13 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.22 : 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, size: 14, color: color),
              if (alert)
                Container(width: 6, height: 6, decoration: const BoxDecoration(color: CkColors.error500, shape: BoxShape.circle)),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color, height: 1.1)),
              Text(label,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.white60 : CkColors.neutral700)),
            ],
          ),
        ],
      ),
    );
  }
}

class _BookingRow extends StatelessWidget {
  final String time;
  final String name;
  final String service;
  final String status;
  final bool isDark;

  const _BookingRow({required this.time, required this.name, required this.service, required this.status, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          SizedBox(
            width: 46,
            child: Text(time,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                    color: isDark ? CkColors.white54 : CkColors.neutral500)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                if (service.isNotEmpty)
                  Text(service, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          _StatusDot(status: status),
        ],
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  final bool isDark;

  const _ActionIcon({required this.icon, required this.color, required this.label, required this.onTap, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52, height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.15 : 0.09),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: isDark ? 0.25 : 0.14)),
            ),
            child: Icon(icon, size: 22, color: color),
          ),
          const SizedBox(height: 6),
          Text(label,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600,
                  color: isDark ? CkColors.white60 : CkColors.neutral700)),
        ],
      ),
    );
  }
}

// ignore: unused_element
class _KpiCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String sub;
  final bool hasBadge;
  final VoidCallback? onTap;

  const _KpiCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.sub,
    this.hasBadge = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: color, size: 18),
                if (hasBadge)
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                        color: CkColors.error500,
                        shape: BoxShape.circle),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(value,
              style: TextStyle(
                fontSize: 20,
                height: 1.0,
                fontWeight: FontWeight.w900,
                color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
            Text(sub,
                style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 10),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

Widget _buildSectionCard(
  BuildContext context, {
  required Color color,
  required String title,
  required String description,
  required IconData icon,
  required Widget child,
}) {
  final theme = Theme.of(context);
  return Container(
    padding: const EdgeInsets.all(14),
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
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 7),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          description,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );
}

class _StatusDot extends StatelessWidget {
  final String status;
  const _StatusDot({required this.status});

  Color get _color {
    switch (status) {
      case 'pending':
        return CkColors.warning500;
      case 'confirmed':
        return CkColors.info500;
      case 'in_progress':
        return CkColors.secondary500;
      case 'completed':
        return CkColors.success500;
      case 'cancelled':
        return CkColors.error500;
      default:
        return CkColors.neutral500;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Chip: colored dot + label — same style as business sell page
// ─────────────────────────────────────────────────────────────────────────────
class _OfficeChip extends StatelessWidget {
  final String label;
  final Color color;

  const _OfficeChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.20)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
