import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import '../../providers/business_dashboard_overview_provider.dart';
import '../../providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # BusinessDashboardOverview
///
/// Pantalla principal del modo business. **Composición pura** —
/// toda la lógica visual vive en componentes de `core/ui/`:
///
/// - `EarningsSummaryCard` — total earnings + delta %.
/// - `QuickActionsRow` — atajos a New service / Leads / Invoices /
///   Schedule.
/// - `GradientStatCard` (×4 en grid 2×2) — KPIs con gradient icon.
/// - `DsCountToggle` — toggle Recents leads / Today's Schedule.
/// - `LeadRowItem` (×N) — lista de leads recientes.
/// - `WeeklyEarningsChart` — bar chart Mon-Sun.
/// - `ActivityLogItem` (×N) — feed de actividad reciente.
///
/// La page solo lee providers y mapea data → props. Cero markup
/// inline tipo `Container(decoration: BoxDecoration(...))`.
class BusinessDashboardOverview extends ConsumerStatefulWidget {
  const BusinessDashboardOverview({super.key});

  @override
  ConsumerState<BusinessDashboardOverview> createState() =>
      _BusinessDashboardOverviewState();
}

class _BusinessDashboardOverviewState
    extends ConsumerState<BusinessDashboardOverview> {
  /// `recents` | `today` — toggle de la sección leads/schedule.
  String _leadsTab = 'recents';

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(businessOverviewProvider);
    final businessData = ref.watch(businessProvider).valueOrNull;
    final t = ref.watch(translationProvider).value ?? {};

    return RefreshIndicator(
      onRefresh: () =>
          ref.read(businessOverviewProvider.notifier).refresh(),
      child: summaryAsync.when(
        loading: () => const _OverviewLoading(),
        error: (e, _) => _OverviewError(
          error: e.toString(),
          onRetry: () =>
              ref.read(businessOverviewProvider.notifier).refresh(),
        ),
        data: (s) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
          // Bouncing physics — feel iOS-like, mas comodo cuando se
          // hace scroll hasta los bordes (overscroll con rebote).
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          children: [
            const EmptySpace(),
            // ── Total earnings hero ──
            EarningsSummaryCard(
              label: '${t['total_earnings'] ?? 'Total Earnings'} '
                  '(${_currentMonthAbbrev(t)})',
              amount: s.lastMonthEarnings,
              changePercent: _computeMonthDelta(businessData, s),
            ),
            const SizedBox(height: 4),
            // ── Quick actions ──
            QuickActionsRow(
              items: [
                QuickActionItem(
                  icon: HugeIcons.strokeRoundedAdd01,
                  label: t['new_service'] ?? 'New service',
                  primary: true,
                  onTap: () => context.push('/business/add-services'),
                ),
                QuickActionItem(
                  icon: HugeIcons.strokeRoundedUserSearch01,
                  label: t['view_leads'] ?? 'View leads',
                  onTap: () => context.go('/business/leads'),
                ),
                QuickActionItem(
                  icon: HugeIcons.strokeRoundedInvoice01,
                  label: t['invoices'] ?? 'Invoices',
                  onTap: () => context.push('/business/accounting'),
                ),
                QuickActionItem(
                  icon: HugeIcons.strokeRoundedCalendar03,
                  label: t['schedule'] ?? 'Schedule',
                  onTap: () => context.push('/business/agenda'),
                ),
              ],
            ),
            const SizedBox(height: 28),
            // ── Actividad (2×2 grid de KPIs) ──
            const DsSectionHeader(text: 'Actividad', horizontalPadding: 0),
            const SizedBox(height: 12),
            _StatsGrid(
              connektorsCount: _safeConnektors(businessData),
              bookingsCount: s.upcomingBookingsCount,
              leadsCount: businessData?.recentLeads.length ?? 0,
              clientsCount: businessData?.clients.length ?? 0,
              onConnektorsTap: () => context.push('/business/marketing'),
              onBookingsTap: () => context.go('/business/agenda'),
              onLeadsTap: () => context.go('/business/leads'),
              onClientsTap: () => context.go('/business/clients'),
            ),
            const SizedBox(height: 28),
            // ── Toggle Recents leads / Today's Schedule ──
            DsCountToggle(
              selected: _leadsTab,
              onChange: (v) => setState(() => _leadsTab = v),
              left: DsToggleSide(
                value: 'recents',
                label: t['recent_leads'] ?? 'Recents leads',
              ),
              right: DsToggleSide(
                value: 'today',
                label: t['today_schedule'] ?? "Today's Schedule",
                count: s.upcomingBookingsCount,
              ),
            ),
            const SizedBox(height: 14),
            // ── Leads list / Schedule list ──
            if (_leadsTab == 'recents')
              ..._buildLeadsList(context, s, t)
            else
              ..._buildScheduleList(context, s, t),
            const SizedBox(height: 32),
            // ── Ganancias section ──
            const DsSectionHeader(text: 'Ganancias', horizontalPadding: 0),
            const SizedBox(height: 14),
            EarningsSummaryCard(
              label: '${t['total_earnings'] ?? 'Total Earnings'} '
                  '(${_currentMonthAbbrev(t)})',
              amount: s.lastMonthEarnings,
              changePercent: _computeMonthDelta(businessData, s),
              padding: EdgeInsets.zero,
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
              decoration: BoxDecoration(
                color: CkColors.neutral50,
                borderRadius: BorderRadius.circular(18),
              ),
              child: WeeklyEarningsChart(
                values: _weeklyChartValues(businessData),
                labels: const [
                  'Mon',
                  'Tue',
                  'Wed',
                  'Thu',
                  'Fri',
                  'Sat',
                  'Sun'
                ],
              ),
            ),
            const SizedBox(height: 32),
            // ── Actividad reciente ──
            const DsSectionHeader(
                text: 'Actividad reciente', horizontalPadding: 0),
            const SizedBox(height: 8),
            ..._buildActivityFeed(context, s, businessData, t),
          ],
        ),
      ),
    );
  }

  // ── Builders ──────────────────────────────────────────────────────

  List<Widget> _buildLeadsList(
    BuildContext context,
    BusinessOverviewSummary s,
    Map<String, dynamic> t,
  ) {
    final leads = s.pendingLeads.take(3).toList();
    if (leads.isEmpty) {
      return [
        DsEmptyState(text: t['no_leads_yet'] ?? 'No leads yet'),
      ];
    }
    return [
      for (final l in leads) ...[
        LeadRowItem(
          name: '${l.clientFirstName} ${l.clientLastName}'.trim(),
          role: l.requestDescription.isEmpty
              ? null
              : l.requestDescription,
          avatarUrl: l.clientImageUrl,
          onTap: () => context.push('/business/leads/details', extra: {'lead': l}),
        ),
        const SizedBox(height: 8),
      ],
    ];
  }

  List<Widget> _buildScheduleList(
    BuildContext context,
    BusinessOverviewSummary s,
    Map<String, dynamic> t,
  ) {
    final bookings = s.upcomingBookings.take(3).toList();
    if (bookings.isEmpty) {
      return [
        DsEmptyState(
          text: t['no_bookings_today'] ?? 'No bookings scheduled',
        ),
      ];
    }
    return [
      for (final b in bookings) ...[
        LeadRowItem(
          name: (b['service_title'] ?? b['title'] ?? 'Booking').toString(),
          role: (b['client_name'] ??
                  b['client_first_name'] ??
                  b['start_time_utc'] ??
                  '')
              .toString(),
          avatarUrl: b['client_image_url']?.toString(),
          onTap: () {
            final id = b['id']?.toString();
            if (id != null) {
              context.push('/business/bookings/$id');
            }
          },
        ),
        const SizedBox(height: 8),
      ],
    ];
  }

  List<Widget> _buildActivityFeed(
    BuildContext context,
    BusinessOverviewSummary s,
    BusinessDashboardData? bd,
    Map<String, dynamic> t,
  ) {
    // Mezcla leads recientes + bookings + reviews en un feed temporal
    // ordenado por fecha. Para no over-engineer, tomamos los 4 mas
    // recientes con un mapping simple.
    final items = <_ActivityEntry>[];

    for (final l in s.pendingLeads.take(2)) {
      items.add(_ActivityEntry(
        icon: HugeIcons.strokeRoundedUserAdd01,
        title:
            'New lead from ${l.clientFirstName} ${l.clientLastName}'.trim(),
        time: _timeAgo(l.createdAt),
        onTap: () => context.push('/business/leads/details', extra: {'lead': l}),
      ));
    }
    for (final b in s.upcomingBookings.take(1)) {
      final name = (b['client_name'] ?? b['client_first_name'] ?? 'a client')
          .toString();
      items.add(_ActivityEntry(
        icon: HugeIcons.strokeRoundedCalendar03,
        title: 'Booking confirmed by $name',
        time: _bookingTimeLabel(b),
      ));
    }
    final reviews = bd?.reviews ?? const <Map<String, dynamic>>[];
    for (final r in reviews.take(1)) {
      final by = (r['client_name'] ?? r['author'] ?? 'a client').toString();
      items.add(_ActivityEntry(
        icon: HugeIcons.strokeRoundedStar,
        title: 'New review from $by',
        time: '—',
      ));
    }

    if (items.isEmpty) {
      return [DsEmptyState(text: t['no_recent_activity'] ?? 'No activity yet')];
    }
    return [
      for (final i in items)
        ActivityLogItem(
          icon: i.icon,
          title: i.title,
          time: i.time,
          onTap: i.onTap,
        ),
    ];
  }

  // ── Helpers ───────────────────────────────────────────────────────

  String _currentMonthAbbrev(Map<String, dynamic> t) {
    const en = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    final m = DateTime.now().month;
    return en[m - 1];
  }

  /// Heurística — si tenemos `bd.monthEarnings` (mes actual) y
  /// `s.lastMonthEarnings` (mes pasado), calcula el delta %. Si falta
  /// data, devuelve null (no se muestra badge).
  double? _computeMonthDelta(
    BusinessDashboardData? bd,
    BusinessOverviewSummary s,
  ) {
    final now = bd?.monthEarnings ?? 0;
    final prev = s.lastMonthEarnings;
    if (prev == 0) return null;
    return ((now - prev) / prev) * 100;
  }

  int _safeConnektors(BusinessDashboardData? bd) {
    // Placeholder until los connektores tienen su propio provider.
    // Por ahora usamos cantidad de servicios como proxy.
    return bd?.services.length ?? 0;
  }

  List<double> _weeklyChartValues(BusinessDashboardData? bd) {
    final chart = bd?.activityChart ?? const <double>[];
    if (chart.length >= 7) return chart.take(7).toList();
    // Pad con ceros para tener exactamente 7 valores
    return [...chart, ...List.filled(7 - chart.length, 0.0)];
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  String _bookingTimeLabel(Map<String, dynamic> b) {
    final raw = (b['start_time_utc'] ?? b['start_time'])?.toString();
    if (raw == null) return '—';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return '—';
    final now = DateTime.now();
    final diff = dt.difference(now);
    if (diff.isNegative) return _timeAgo(dt);
    if (diff.inHours < 24) return 'in ${diff.inHours}h';
    return 'in ${diff.inDays}d';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Grid 2×2 de KPIs — wraps GradientStatCard con los 4 stats principales
// ─────────────────────────────────────────────────────────────────────────────

class _StatsGrid extends StatelessWidget {
  final int connektorsCount;
  final int bookingsCount;
  final int leadsCount;
  final int clientsCount;
  final VoidCallback? onConnektorsTap;
  final VoidCallback? onBookingsTap;
  final VoidCallback? onLeadsTap;
  final VoidCallback? onClientsTap;

  const _StatsGrid({
    required this.connektorsCount,
    required this.bookingsCount,
    required this.leadsCount,
    required this.clientsCount,
    this.onConnektorsTap,
    this.onBookingsTap,
    this.onLeadsTap,
    this.onClientsTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: GradientStatCard(
                icon: HugeIcons.strokeRoundedConnect,
                value: connektorsCount.toString(),
                label: 'Connektores',
                gradient: const [Color(0xFFDF40FF), Color(0xFFFF0974)],
                onTap: onConnektorsTap,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GradientStatCard(
                icon: HugeIcons.strokeRoundedCalendar03,
                value: bookingsCount.toString(),
                label: 'Bookings',
                gradient: const [CkColors.info500, CkColors.primary700],
                onTap: onBookingsTap,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: GradientStatCard(
                icon: HugeIcons.strokeRoundedUserSearch01,
                value: leadsCount.toString(),
                label: 'Leads',
                gradient: const [CkColors.success300, CkColors.success500],
                onTap: onLeadsTap,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GradientStatCard(
                icon: HugeIcons.strokeRoundedUserGroup,
                value: clientsCount.toString(),
                label: 'Clients',
                gradient: const [CkColors.warning300, CkColors.warning500],
                onTap: onClientsTap,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Entry interno para feed de actividad reciente
// ─────────────────────────────────────────────────────────────────────────────

class _ActivityEntry {
  final IconData icon;
  final String title;
  final String time;
  final VoidCallback? onTap;
  const _ActivityEntry({
    required this.icon,
    required this.title,
    required this.time,
    this.onTap,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Loading / error states
// ─────────────────────────────────────────────────────────────────────────────

class _OverviewLoading extends StatelessWidget {
  const _OverviewLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(),
    );
  }
}

class _OverviewError extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _OverviewError({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: DsErrorState(
          text: 'No se pudo cargar el overview',
          detail: error,
          onRetry: onRetry,
        ),
      ),
    );
  }
}
