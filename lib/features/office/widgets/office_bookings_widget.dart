import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/page_top_clearance.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/office/providers/office_provider.dart';
import 'package:connek_frontend/features/booking/widgets/booking_filter_chips.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Office Bookings Widget — agenda del negocio
// ─────────────────────────────────────────────────────────────────────────────
class OfficeBookingsWidget extends ConsumerStatefulWidget {
  const OfficeBookingsWidget({super.key});

  @override
  ConsumerState<OfficeBookingsWidget> createState() =>
      _OfficeBookingsWidgetState();
}

class _OfficeBookingsWidgetState
    extends ConsumerState<OfficeBookingsWidget> {
  // 'upcoming' | 'past' | 'calendar'
  String _segment = 'upcoming';

  // Calendar state
  DateTime _calendarMonth =
      DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _selectedCalendarDay;

  // List filters (only when in upcoming/past)
  String _statusFilter = 'all';
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();

  Future<List<Map<String, dynamic>>>? _bookingsFuture;
  int? _lastBusinessId;

  static const _statusTabs = [
    (key: 'all', label: 'Todos', emoji: '📅'),
    (key: 'pending', label: 'Pendiente', emoji: '⏳'),
    (key: 'confirmed', label: 'Confirmado', emoji: '✅'),
    (key: 'in_progress', label: 'En proceso', emoji: '🔄'),
    (key: 'completed', label: 'Completado', emoji: '🏁'),
    (key: 'cancelled', label: 'Cancelado', emoji: '❌'),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _ensureLoaded(int businessId) {
    if (_lastBusinessId == businessId && _bookingsFuture != null) return;
    _lastBusinessId = businessId;
    _bookingsFuture = _fetchBookings(businessId);
  }

  Future<List<Map<String, dynamic>>> _fetchBookings(int businessId) async {
    final res = await Supabase.instance.client
        .from('bookings')
        .select(
            '*, quote(*), client:client_id(first_name, last_name, image), resource:resource_id(name, resource_type)')
        .eq('business_id', businessId)
        .order('start_time_utc', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }

  void _refresh(int businessId) {
    setState(() {
      _bookingsFuture = _fetchBookings(businessId);
      _lastBusinessId = businessId;
    });
  }

  // ── Filtering ───────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _applySegment(List<Map<String, dynamic>> all) {
    final now = DateTime.now();
    return all.where((b) {
      final dt = _parseStart(b);
      if (dt == null) return _segment != 'past';
      if (_segment == 'upcoming') return !dt.isBefore(_startOfDay(now));
      return dt.isBefore(_startOfDay(now));
    }).toList();
  }

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> all) {
    var list = all;

    if (_statusFilter != 'all') {
      list = list.where((b) => (b['status'] ?? '') == _statusFilter).toList();
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((b) {
        final client = b['client'] as Map<String, dynamic>?;
        final firstName =
            (client?['first_name'] ?? '').toString().toLowerCase();
        final lastName = (client?['last_name'] ?? '').toString().toLowerCase();
        final id = (b['id'] ?? '').toString();
        final desc = ((b['quote'] as Map<String, dynamic>?)?['description'] ??
                '')
            .toString()
            .toLowerCase();
        return firstName.contains(q) ||
            lastName.contains(q) ||
            id.contains(q) ||
            desc.contains(q);
      }).toList();
    }

    return list;
  }

  DateTime? _parseStart(Map<String, dynamic> b) {
    final raw = b['start_time_utc'];
    if (raw == null) return null;
    return DateTime.tryParse(raw.toString())?.toLocal();
  }

  DateTime _startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

  // ── Status updates ─────────────────────────────────────────────────────

  Future<void> _updateStatus(int bookingId, String status, int businessId,
      {String? previousStatus}) async {
    try {
      await Supabase.instance.client
          .from('bookings')
          .update({'status': status}).eq('id', bookingId);
      _refresh(businessId);
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Estado: ${_statusLabel(status)}'),
          duration: const Duration(seconds: 4),
          action: previousStatus != null
              ? SnackBarAction(
                  label: 'Deshacer',
                  onPressed: () =>
                      _updateStatus(bookingId, previousStatus, businessId),
                )
              : null,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: CkColors.error500,
        ));
      }
    }
  }

  // ── Display helpers ─────────────────────────────────────────────────────

  String _statusLabel(String s) {
    const labels = {
      'pending': 'Pendiente',
      'confirmed': 'Confirmado',
      'in_progress': 'En proceso',
      'completed': 'Completado',
      'cancelled': 'Cancelado',
    };
    return labels[s] ?? s;
  }

  Color _statusColor(String s) {
    switch (s) {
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

  String _formatDateTime(dynamic dt) {
    if (dt == null) return '—';
    try {
      final d = DateTime.parse(dt.toString()).toLocal();
      const months = [
        'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
        'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
      ];
      final h = d.hour.toString().padLeft(2, '0');
      final m = d.minute.toString().padLeft(2, '0');
      return '${d.day} ${months[d.month - 1]} · $h:$m';
    } catch (_) {
      return dt.toString().substring(0, 16);
    }
  }

  String _clientName(Map<String, dynamic> booking) {
    final client = booking['client'] as Map<String, dynamic>?;
    if (client == null) return 'Cliente desconocido';
    final first = (client['first_name'] ?? '').toString();
    final last = (client['last_name'] ?? '').toString();
    final full = '$first $last'.trim();
    return full.isEmpty ? 'Sin nombre' : full;
  }

  String? _clientImage(Map<String, dynamic> booking) {
    final client = booking['client'] as Map<String, dynamic>?;
    final url = client?['image']?.toString();
    if (url == null || url.isEmpty) return null;
    if (!url.startsWith('http')) return null;
    return url;
  }

  String _serviceLine(Map<String, dynamic> b) {
    final quote = b['quote'] as Map<String, dynamic>?;
    final resource = b['resource'] as Map<String, dynamic>?;
    final desc = quote?['description']?.toString();
    if (desc != null && desc.isNotEmpty) return desc;
    if (resource?['name'] != null) return resource!['name'].toString();
    return 'Reservación';
  }

  // ── Sheets ──────────────────────────────────────────────────────────────

  void _showDetailSheet(
      BuildContext context, Map<String, dynamic> booking, int businessId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BookingDetailSheet(
        booking: booking,
        businessId: businessId,
        onStatusChanged: (status) => _updateStatus(
            (booking['id'] as num).toInt(), status, businessId),
        onDeleted: () => _refresh(businessId),
        onEdited: () => _refresh(businessId),
        onCreateInvoice: () => _goToInvoicesTab(),
      ),
    );
  }

  void _goToInvoicesTab() {
    final businessAsync = ref.read(businessProvider);
    final businessId = businessAsync.value?.businessProfile?['id'] as int?;
    if (businessId != null) _refresh(businessId);
    ref.read(officeSelectedIndexProvider.notifier).updateIndex(8);
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final businessAsync = ref.watch(businessProvider);
    final businessId = businessAsync.value?.businessProfile?['id'] as int?;

    if (businessId != null && businessId != 0) {
      _ensureLoaded(businessId);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageTopSpacer(),
          _buildHeader(context, businessId),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: BookingFilterChips(
              selected: _segment,
              onSelected: (v) => setState(() {
                _segment = v;
                _selectedCalendarDay = null;
              }),
              options: const [
                (value: 'upcoming', label: 'Próximas'),
                (value: 'past', label: 'Pasadas'),
                (value: 'calendar', label: 'Calendario'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_segment != 'calendar') ...[
            _buildSearch(context),
            const SizedBox(height: 10),
            _buildStatusPills(context),
            const SizedBox(height: 12),
          ],
          Expanded(child: _buildContent(context, businessId)),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, int? businessId) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Agenda',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color:
                        isDark ? CkColors.neutral0 : CkColors.neutral800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Gestiona las reservaciones de tu negocio.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.55)
                        : CkColors.neutral500,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed:
                businessId == null ? null : () => _refresh(businessId),
            icon: const Icon(HugeIcons.strokeRoundedRefresh, size: 20),
            tooltip: 'Actualizar',
          ),
        ],
      ),
    );
  }

  Widget _buildSearch(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextField(
        controller: _searchCtrl,
        onChanged: (v) => setState(() => _searchQuery = v.trim()),
        decoration: InputDecoration(
          hintText: 'Buscar cliente, servicio o # reserva…',
          prefixIcon: const Icon(HugeIcons.strokeRoundedSearch01, size: 18),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(HugeIcons.strokeRoundedCancel01, size: 16),
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide:
                BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide:
                BorderSide(color: theme.colorScheme.outlineVariant),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusPills(BuildContext context) {
    return SizedBox(
      height: 32,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _statusTabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final t = _statusTabs[i];
          return _StatusPill(
            emoji: t.emoji,
            label: t.label,
            isSelected: _statusFilter == t.key,
            color: t.key == 'all' ? null : _statusColor(t.key),
            onTap: () => setState(() => _statusFilter = t.key),
          );
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, int? businessId) {
    if (businessId == null || businessId == 0) {
      return const Center(child: CircularProgressIndicator());
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _bookingsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _buildError(context, snapshot.error.toString(), businessId);
        }

        final all = snapshot.data ?? [];

        if (_segment == 'calendar') {
          return _buildCalendarView(context, all, businessId);
        }

        final inSegment = _applySegment(all);
        final filtered = _applyFilter(inSegment);
        // Sort
        filtered.sort((a, b) {
          final da = _parseStart(a) ?? DateTime(1970);
          final db = _parseStart(b) ?? DateTime(1970);
          return _segment == 'upcoming'
              ? da.compareTo(db)
              : db.compareTo(da);
        });
        return _buildList(context, filtered, businessId);
      },
    );
  }

  // ── Calendar ────────────────────────────────────────────────────────────

  Map<String, List<Map<String, dynamic>>> _groupByDay(
      List<Map<String, dynamic>> bookings) {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final b in bookings) {
      final dt = _parseStart(b);
      if (dt == null) continue;
      (map[_dayKey(dt)] ??= []).add(b);
    }
    return map;
  }

  String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Widget _buildCalendarView(
    BuildContext context,
    List<Map<String, dynamic>> allBookings,
    int businessId,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final grouped = _groupByDay(allBookings);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final firstOfMonth =
        DateTime(_calendarMonth.year, _calendarMonth.month, 1);
    final daysInMonth =
        DateTime(_calendarMonth.year, _calendarMonth.month + 1, 0).day;
    final startOffset = (firstOfMonth.weekday - 1) % 7;
    final totalCells =
        (startOffset + daysInMonth + 6) ~/ 7 * 7;

    final selectedBookings = _selectedCalendarDay != null
        ? (grouped[_dayKey(_selectedCalendarDay!)] ?? [])
        : <Map<String, dynamic>>[];

    const dayLabels = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
    const monthNames = [
      'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
      'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
    ];

    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral100;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
      children: [
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor, width: 1.5),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: CkColors.neutral1000.withValues(alpha: 0.02),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 14),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(HugeIcons.strokeRoundedArrowLeft01,
                        size: 20),
                    onPressed: () => setState(() {
                      _calendarMonth = DateTime(
                          _calendarMonth.year, _calendarMonth.month - 1);
                      _selectedCalendarDay = null;
                    }),
                  ),
                  Expanded(
                    child: Text(
                      '${monthNames[_calendarMonth.month - 1]} ${_calendarMonth.year}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color:
                            isDark ? CkColors.neutral0 : CkColors.neutral800,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(HugeIcons.strokeRoundedArrowRight01,
                        size: 20),
                    onPressed: () => setState(() {
                      _calendarMonth = DateTime(
                          _calendarMonth.year, _calendarMonth.month + 1);
                      _selectedCalendarDay = null;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: dayLabels
                    .map((l) => Expanded(
                          child: Center(
                            child: Text(
                              l,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? CkColors.neutral0.withValues(alpha: 0.45)
                                    : CkColors.neutral500,
                              ),
                            ),
                          ),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 6),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  childAspectRatio: 1.0,
                ),
                itemCount: totalCells,
                itemBuilder: (context, index) {
                  final dayNum = index - startOffset + 1;
                  if (dayNum < 1 || dayNum > daysInMonth) {
                    return const SizedBox.shrink();
                  }
                  final cellDate = DateTime(
                      _calendarMonth.year, _calendarMonth.month, dayNum);
                  final key = _dayKey(cellDate);
                  final dayBookings = grouped[key] ?? [];
                  final isToday = cellDate == today;
                  final isSelected = _selectedCalendarDay == cellDate;

                  final dots = dayBookings
                      .take(3)
                      .map((b) => _statusColor(
                          (b['status'] ?? 'pending').toString()))
                      .toList();

                  return GestureDetector(
                    onTap: () => setState(() {
                      _selectedCalendarDay =
                          isSelected ? null : cellDate;
                    }),
                    child: Container(
                      margin: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? CkColors.info500
                            : isToday
                                ? CkColors.info500
                                    .withValues(alpha: 0.10)
                                : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$dayNum',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 13,
                              fontWeight: isToday || isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: isSelected
                                  ? CkColors.neutral0
                                  : isToday
                                      ? CkColors.info500
                                      : (isDark
                                          ? CkColors.neutral0
                                          : CkColors.neutral800),
                            ),
                          ),
                          if (dots.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: dots
                                    .map((c) => Container(
                                          width: 4,
                                          height: 4,
                                          margin: const EdgeInsets.symmetric(
                                              horizontal: 1),
                                          decoration: BoxDecoration(
                                            color: isSelected
                                                ? CkColors.neutral0
                                                    .withValues(alpha: 0.85)
                                                : c,
                                            shape: BoxShape.circle,
                                          ),
                                        ))
                                    .toList(),
                              ),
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
        if (_selectedCalendarDay != null) ...[
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Icon(HugeIcons.strokeRoundedCalendar03,
                    size: 16,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.6)
                        : CkColors.neutral500),
                const SizedBox(width: 8),
                Text(
                  _formatDateTime(_selectedCalendarDay!.toIso8601String())
                      .split('·')
                      .first
                      .trim(),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${selectedBookings.length} reservación${selectedBookings.length != 1 ? 'es' : ''}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.5)
                        : CkColors.neutral500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (selectedBookings.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  'Sin reservaciones este día.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.5)
                        : CkColors.neutral500,
                  ),
                ),
              ),
            )
          else
            for (final b in selectedBookings) ...[
              _BusinessBookingCard(
                booking: b,
                clientName: _clientName(b),
                clientImage: _clientImage(b),
                serviceLine: _serviceLine(b),
                dateLabel: _formatDateTime(b['start_time_utc']),
                status: (b['status'] ?? 'pending').toString(),
                statusLabel:
                    _statusLabel((b['status'] ?? 'pending').toString()),
                statusColor: _statusColor(
                    (b['status'] ?? 'pending').toString()),
                amountCents: ((b['quote'] as Map<String, dynamic>?)?[
                            'amountCents'] as num?)
                        ?.toInt() ??
                    0,
                onTap: () => _showDetailSheet(context, b, businessId),
                onConfirm: _actionFor(b, businessId, 'confirm'),
                onStart: _actionFor(b, businessId, 'start'),
                onComplete: _actionFor(b, businessId, 'complete'),
                onCancel: _actionFor(b, businessId, 'cancel'),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ],
    );
  }

  // Maps a booking to its action callback for the requested action key, or
  // null if the action is not applicable for the current status.
  VoidCallback? _actionFor(
      Map<String, dynamic> b, int businessId, String action) {
    final status = (b['status'] ?? 'pending').toString();
    final id = (b['id'] as num).toInt();
    switch (action) {
      case 'confirm':
        return status == 'pending'
            ? () => _updateStatus(id, 'confirmed', businessId,
                previousStatus: 'pending')
            : null;
      case 'start':
        return status == 'confirmed'
            ? () => _updateStatus(id, 'in_progress', businessId,
                previousStatus: 'confirmed')
            : null;
      case 'complete':
        return (status == 'confirmed' || status == 'in_progress')
            ? () => _updateStatus(id, 'completed', businessId,
                previousStatus: status)
            : null;
      case 'cancel':
        return (status != 'completed' && status != 'cancelled')
            ? () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Cancelar reservación'),
                    content: const Text('¿Confirmar cancelación?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text('No'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('Sí, cancelar',
                            style: TextStyle(color: CkColors.error500)),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await _updateStatus(id, 'cancelled', businessId);
                }
              }
            : null;
      default:
        return null;
    }
  }

  Widget _buildError(
      BuildContext context, String error, int businessId) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(HugeIcons.strokeRoundedWifiOff01,
                  size: 40, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text('No se pudieron cargar las reservaciones',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(error,
                  style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              AppButton.outline(
                text: 'Reintentar',
                icon: HugeIcons.strokeRoundedRefresh,
                onPressed: () => _refresh(businessId),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    List<Map<String, dynamic>> bookings,
    int businessId,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;

    if (bookings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(HugeIcons.strokeRoundedCalendar03,
                  size: 56, color: mutedColor),
              const SizedBox(height: 16),
              Text(
                _segment == 'upcoming'
                    ? 'Sin reservaciones próximas'
                    : 'Sin reservaciones pasadas',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _statusFilter != 'all' || _searchQuery.isNotEmpty
                    ? 'Prueba a quitar los filtros activos.'
                    : 'Las reservaciones de tus clientes aparecerán aquí.',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: mutedColor),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
      itemCount: bookings.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final b = bookings[index];
        final status = (b['status'] ?? 'pending').toString();
        final amountCents =
            ((b['quote'] as Map<String, dynamic>?)?['amountCents'] as num?)
                    ?.toInt() ??
                0;

        return _BusinessBookingCard(
          booking: b,
          clientName: _clientName(b),
          clientImage: _clientImage(b),
          serviceLine: _serviceLine(b),
          dateLabel: _formatDateTime(b['start_time_utc']),
          status: status,
          statusLabel: _statusLabel(status),
          statusColor: _statusColor(status),
          amountCents: amountCents,
          onTap: () => _showDetailSheet(context, b, businessId),
          onConfirm: _actionFor(b, businessId, 'confirm'),
          onStart: _actionFor(b, businessId, 'start'),
          onComplete: _actionFor(b, businessId, 'complete'),
          onCancel: _actionFor(b, businessId, 'cancel'),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Business Booking Card — clean look + status + amount + actions
// ─────────────────────────────────────────────────────────────────────────────
class _BusinessBookingCard extends StatelessWidget {
  final Map<String, dynamic> booking;
  final String clientName;
  final String? clientImage;
  final String serviceLine;
  final String dateLabel;
  final String status;
  final String statusLabel;
  final Color statusColor;
  final int amountCents;
  final VoidCallback onTap;
  final VoidCallback? onConfirm;
  final VoidCallback? onStart;
  final VoidCallback? onComplete;
  final VoidCallback? onCancel;

  const _BusinessBookingCard({
    required this.booking,
    required this.clientName,
    required this.clientImage,
    required this.serviceLine,
    required this.dateLabel,
    required this.status,
    required this.statusLabel,
    required this.statusColor,
    required this.amountCents,
    required this.onTap,
    this.onConfirm,
    this.onStart,
    this.onComplete,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final footerBg =
        isDark ? CkBnk.bnk2 : CkColors.neutral50;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral100;

    final hasActions = onConfirm != null ||
        onStart != null ||
        onComplete != null ||
        onCancel != null;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.02),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Material(
          color: cardBg,
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top: avatar + name + status badge + chevron
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _Avatar(
                        imageUrl: clientImage,
                        fallbackText: clientName,
                        bgColor: statusColor,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    clientName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: textColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _StatusChip(
                                    label: statusLabel, color: statusColor),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              serviceLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: mutedColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        HugeIcons.strokeRoundedArrowRight01,
                        size: 20,
                        color: mutedColor.withValues(alpha: 0.5),
                      ),
                    ],
                  ),
                ),
                // Footer: date + amount
                Ink(
                  color: footerBg,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Icon(HugeIcons.strokeRoundedCalendar03,
                          size: 16, color: mutedColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          dateLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: mutedColor,
                          ),
                        ),
                      ),
                      if (amountCents > 0)
                        Text(
                          '\$${(amountCents / 100).toStringAsFixed(2)}',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: CkColors.info500,
                          ),
                        ),
                    ],
                  ),
                ),
                // Actions row (only when something actionable)
                if (hasActions)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (onConfirm != null)
                          _ActionBtn(
                            label: 'Confirmar',
                            icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                            color: CkColors.info500,
                            onTap: onConfirm!,
                          ),
                        if (onStart != null)
                          _ActionBtn(
                            label: 'Iniciar',
                            icon: HugeIcons.strokeRoundedPlay,
                            color: CkColors.secondary500,
                            onTap: onStart!,
                          ),
                        if (onComplete != null)
                          _ActionBtn(
                            label: 'Completar',
                            icon: HugeIcons.strokeRoundedFlag01,
                            color: CkColors.success500,
                            onTap: onComplete!,
                          ),
                        if (onCancel != null)
                          _ActionBtn(
                            label: 'Cancelar',
                            icon: HugeIcons.strokeRoundedCancel01,
                            color: CkColors.error500,
                            onTap: onCancel!,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String? imageUrl;
  final String fallbackText;
  final Color bgColor;

  const _Avatar({
    required this.imageUrl,
    required this.fallbackText,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    final initial = fallbackText.trim().isNotEmpty
        ? fallbackText.trim()[0].toUpperCase()
        : '?';
    final usable = imageUrl != null && imageUrl!.isNotEmpty;

    return ClipOval(
      child: SizedBox(
        width: 48,
        height: 48,
        child: usable
            ? CachedNetworkImage(
                imageUrl: imageUrl!,
                fit: BoxFit.cover,
                placeholder: (_, __) => Container(color: bgColor),
                errorWidget: (_, __, ___) => _initialsFallback(initial),
              )
            : _initialsFallback(initial),
      ),
    );
  }

  Widget _initialsFallback(String initial) {
    return Container(
      color: bgColor,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: CkColors.neutral0,
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Status filter pill (secondary, smaller than card chip)
// ─────────────────────────────────────────────────────────────────────────────
class _StatusPill extends StatelessWidget {
  final String emoji;
  final String label;
  final bool isSelected;
  final Color? color;
  final VoidCallback onTap;

  const _StatusPill({
    required this.emoji,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = color ?? CkColors.info500;
    final bg = isSelected
        ? activeColor
        : (isDark
            ? CkColors.neutral0.withValues(alpha: 0.06)
            : CkColors.neutral100);
    final fg = isSelected
        ? CkColors.neutral0
        : (isDark
            ? CkColors.neutral0.withValues(alpha: 0.7)
            : CkColors.neutral500);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 12)),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Action Button (used inside cards & detail sheet status selector)
// ─────────────────────────────────────────────────────────────────────────────
class _ActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionBtn({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(50),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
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
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Booking Detail Sheet
// ─────────────────────────────────────────────────────────────────────────────
class _BookingDetailSheet extends StatefulWidget {
  final Map<String, dynamic> booking;
  final int businessId;
  final void Function(String status) onStatusChanged;
  final VoidCallback? onDeleted;
  final VoidCallback? onEdited;
  final VoidCallback? onCreateInvoice;

  const _BookingDetailSheet({
    required this.booking,
    required this.businessId,
    required this.onStatusChanged,
    this.onDeleted,
    this.onEdited,
    this.onCreateInvoice,
  });

  @override
  State<_BookingDetailSheet> createState() => _BookingDetailSheetState();
}

class _BookingDetailSheetState extends State<_BookingDetailSheet> {
  List<Map<String, dynamic>> _resourceUsages = [];
  bool _loadingUsages = true;

  List<Map<String, dynamic>> _teamAssignments = [];
  List<Map<String, dynamic>> _employees = [];
  bool _loadingTeam = true;
  int? _addingEmployeeId;
  bool _assigning = false;

  @override
  void initState() {
    super.initState();
    _loadResourceUsages();
    _loadTeamAssignments();
    _loadEmployees();
  }

  Future<void> _loadTeamAssignments() async {
    final bookingId = (widget.booking['id'] as num).toInt();
    try {
      final res = await Supabase.instance.client
          .from('booking_team_assignments')
          .select(
              'id, employee_id, role, employee:employee_id(id, name, role)')
          .eq('booking_id', bookingId);
      if (mounted) {
        setState(() {
          _teamAssignments = List<Map<String, dynamic>>.from(res);
          _loadingTeam = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingTeam = false);
    }
  }

  Future<void> _loadEmployees() async {
    try {
      final res = await Supabase.instance.client
          .from('employees')
          .select('id, name, role')
          .eq('business_id', widget.businessId)
          .eq('status', 'Activo')
          .eq('type', 'human')
          .order('name');
      if (mounted) {
        setState(() => _employees = List<Map<String, dynamic>>.from(res));
      }
    } catch (_) {}
  }

  Future<void> _assignEmployee() async {
    if (_addingEmployeeId == null) return;
    setState(() => _assigning = true);
    try {
      await Supabase.instance.client
          .from('booking_team_assignments')
          .insert({
        'booking_id': (widget.booking['id'] as num).toInt(),
        'employee_id': _addingEmployeeId,
      });
      setState(() => _addingEmployeeId = null);
      await _loadTeamAssignments();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: CkColors.error500),
        );
      }
    } finally {
      if (mounted) setState(() => _assigning = false);
    }
  }

  Future<void> _removeAssignment(int assignmentId) async {
    try {
      await Supabase.instance.client
          .from('booking_team_assignments')
          .delete()
          .eq('id', assignmentId);
      await _loadTeamAssignments();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: CkColors.error500),
        );
      }
    }
  }

  Future<void> _deleteBooking() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar reservación'),
        content: const Text(
            '¿Deseas eliminar esta reservación? Esta acción no se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style:
                FilledButton.styleFrom(backgroundColor: CkColors.error700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await Supabase.instance.client
          .from('bookings')
          .delete()
          .eq('id', (widget.booking['id'] as num).toInt());
      if (mounted) {
        Navigator.pop(context);
        widget.onDeleted?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🗑 Reservación eliminada'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('❌ Error: $e'),
          backgroundColor: CkColors.error700,
        ));
      }
    }
  }

  void _editBooking() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Edit booking — coming soon')),
    );
  }

  Future<void> _loadResourceUsages() async {
    final bookingId = (widget.booking['id'] as num).toInt();
    try {
      final res = await Supabase.instance.client
          .from('booking_resource_usages')
          .select('*, resources(name, resource_type, unit)')
          .eq('booking_id', bookingId)
          .order('created_at', ascending: false);
      if (mounted) {
        setState(() {
          _resourceUsages = List<Map<String, dynamic>>.from(res);
          _loadingUsages = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingUsages = false);
    }
  }

  String _formatDateTime(dynamic dt) {
    if (dt == null) return '—';
    try {
      final d = DateTime.parse(dt.toString()).toLocal();
      const months = [
        'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
        'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
      ];
      final h = d.hour.toString().padLeft(2, '0');
      final m = d.minute.toString().padLeft(2, '0');
      return '${d.day} ${months[d.month - 1]} ${d.year} · $h:$m';
    } catch (_) {
      return dt.toString();
    }
  }

  double get _totalResourceCost {
    double total = 0;
    for (final u in _resourceUsages) {
      final qty = (u['quantity'] as num?)?.toDouble() ?? 1;
      final price = (u['unit_price_cents'] as num?)?.toDouble() ?? 0;
      if (u['billable'] == true) total += qty * price;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = widget.booking;
    final status = (b['status'] ?? 'pending').toString();
    final quote = b['quote'] as Map<String, dynamic>?;
    final client = b['client'] as Map<String, dynamic>?;
    final resource = b['resource'] as Map<String, dynamic>?;
    final bookingId = (b['id'] as num).toInt();
    final amountCents = (quote?['amountCents'] as num?)?.toInt() ?? 0;

    final clientName = client != null
        ? '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'.trim()
        : 'Cliente desconocido';

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Booking #$bookingId',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            clientName,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(HugeIcons.strokeRoundedMoreVertical,
                          size: 20),
                      onSelected: (v) {
                        if (v == 'edit') _editBooking();
                        if (v == 'delete') _deleteBooking();
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              Icon(HugeIcons.strokeRoundedEdit01, size: 18),
                              SizedBox(width: 8),
                              Text('Editar'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(HugeIcons.strokeRoundedDelete01,
                                  size: 18, color: CkColors.error700),
                              const SizedBox(width: 8),
                              Text('Eliminar',
                                  style: TextStyle(color: CkColors.error700)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  children: [
                    _InfoRow(
                      icon: HugeIcons.strokeRoundedCalendar01,
                      label: 'Inicio',
                      value: _formatDateTime(b['start_time_utc']),
                    ),
                    if (b['end_time_utc'] != null)
                      _InfoRow(
                        icon: HugeIcons.strokeRoundedTime01,
                        label: 'Fin',
                        value: _formatDateTime(b['end_time_utc']),
                      ),
                    if (amountCents > 0)
                      _InfoRow(
                        icon: HugeIcons.strokeRoundedMoney01,
                        label: 'Monto',
                        value:
                            '\$${(amountCents / 100).toStringAsFixed(2)}',
                      ),
                    if (quote?['description'] != null)
                      _InfoRow(
                        icon: HugeIcons.strokeRoundedFile01,
                        label: 'Servicio',
                        value: quote!['description'].toString(),
                      ),
                    if (resource != null)
                      _InfoRow(
                        icon: HugeIcons.strokeRoundedPackage,
                        label: 'Recurso',
                        value: resource['name']?.toString() ?? '—',
                      ),
                    if (status != 'completed' && status != 'cancelled') ...[
                      const SizedBox(height: 20),
                      Text(
                        'Cambiar estado',
                        style: theme.textTheme.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      _StatusSelector(
                        current: status,
                        onSelect: (s) {
                          Navigator.of(context).pop();
                          widget.onStatusChanged(s);
                        },
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Text(
                          'Equipo asignado',
                          style: theme.textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 6),
                        if (_loadingTeam)
                          const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (!_loadingTeam && _teamAssignments.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Sin empleados asignados.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    for (final a in _teamAssignments) ...[
                      _TeamAssignmentRow(
                        assignment: a,
                        onRemove: () =>
                            _removeAssignment((a['id'] as num).toInt()),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (status != 'completed' && status != 'cancelled') ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int?>(
                              initialValue: _addingEmployeeId,
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: 'Añadir empleado…',
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 8),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('Seleccionar empleado'),
                                ),
                                ..._employees
                                    .where((e) => !_teamAssignments.any(
                                        (a) =>
                                            a['employee_id'] == e['id']))
                                    .map((e) => DropdownMenuItem<int?>(
                                          value: (e['id'] as num).toInt(),
                                          child: Text(
                                            '${e['name'] ?? 'Empleado'}'
                                            '${e['role'] != null ? ' · ${e['role']}' : ''}',
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontSize: 13),
                                          ),
                                        )),
                              ],
                              onChanged: (v) =>
                                  setState(() => _addingEmployeeId = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _addingEmployeeId != null &&
                                    !_assigning
                                ? _assignEmployee
                                : null,
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              minimumSize: Size.zero,
                              tapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: _assigning
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: CkColors.neutral0,
                                    ),
                                  )
                                : const Icon(
                                    HugeIcons.strokeRoundedUserAdd01,
                                    size: 18),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Text(
                          'Recursos utilizados',
                          style: theme.textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const Spacer(),
                        if (_totalResourceCost > 0)
                          Text(
                            '\$${(_totalResourceCost / 100).toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: CkColors.success600,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_loadingUsages)
                      const Center(
                          child: Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(),
                      ))
                    else if (_resourceUsages.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Sin recursos registrados para esta reservación.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      )
                    else
                      for (final u in _resourceUsages) ...[
                        _ResourceUsageRow(usage: u),
                        const SizedBox(height: 6),
                      ],
                    if (widget.onCreateInvoice != null &&
                        status != 'cancelled') ...[
                      const SizedBox(height: 24),
                      const Divider(height: 1),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            widget.onCreateInvoice!();
                          },
                          icon: const Icon(
                              HugeIcons.strokeRoundedReceiptDollar,
                              size: 18),
                          label: const Text(
                              'Crear factura para esta reservación'),
                          style: OutlinedButton.styleFrom(
                            padding:
                                const EdgeInsets.symmetric(vertical: 12),
                            foregroundColor: CkColors.success600,
                            side: const BorderSide(
                                color: CkColors.success600),
                          ),
                        ),
                      ),
                    ],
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

// ─────────────────────────────────────────────────────────────────────────────
// Info Row
// ─────────────────────────────────────────────────────────────────────────────
class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Text(
            '$label: ',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Status Selector (in detail sheet)
// ─────────────────────────────────────────────────────────────────────────────
class _StatusSelector extends StatelessWidget {
  final String current;
  final void Function(String) onSelect;

  const _StatusSelector({
    required this.current,
    required this.onSelect,
  });

  static const _options = [
    (key: 'pending', label: 'Pendiente', color: CkColors.warning500),
    (key: 'confirmed', label: 'Confirmar', color: CkColors.info500),
    (key: 'in_progress', label: 'Iniciar', color: CkColors.secondary500),
    (key: 'completed', label: 'Completar', color: CkColors.success500),
    (key: 'cancelled', label: 'Cancelar', color: CkColors.error500),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _options
          .where((o) => o.key != current)
          .map((o) => _ActionBtn(
                label: o.label,
                icon: _iconFor(o.key),
                color: o.color,
                onTap: () => onSelect(o.key),
              ))
          .toList(),
    );
  }

  IconData _iconFor(String key) {
    switch (key) {
      case 'confirmed':
        return HugeIcons.strokeRoundedCheckmarkCircle01;
      case 'in_progress':
        return HugeIcons.strokeRoundedPlay;
      case 'completed':
        return HugeIcons.strokeRoundedFlag01;
      case 'cancelled':
        return HugeIcons.strokeRoundedCancel01;
      default:
        return HugeIcons.strokeRoundedHourglass;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Resource Usage Row
// ─────────────────────────────────────────────────────────────────────────────
class _ResourceUsageRow extends StatelessWidget {
  final Map<String, dynamic> usage;

  const _ResourceUsageRow({required this.usage});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final resource = usage['resources'] as Map<String, dynamic>?;
    final name = resource?['name']?.toString() ?? 'Recurso';
    final unit = (resource?['unit'] ?? usage['unit'] ?? '').toString();
    final qty = (usage['quantity'] as num?)?.toDouble() ?? 1;
    final price = (usage['unit_price_cents'] as num?)?.toInt();
    final billable = usage['billable'] == true;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(HugeIcons.strokeRoundedPackage,
              size: 15, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              style: theme.textTheme.bodySmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            unit.isNotEmpty
                ? '${qty % 1 == 0 ? qty.toInt() : qty} $unit'
                : 'x${qty % 1 == 0 ? qty.toInt() : qty}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (price != null) ...[
            const SizedBox(width: 8),
            Text(
              '\$${(qty * price / 100).toStringAsFixed(2)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: billable
                    ? CkColors.success600
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Team Assignment Row (in detail sheet)
// ─────────────────────────────────────────────────────────────────────────────
class _TeamAssignmentRow extends StatelessWidget {
  final Map<String, dynamic> assignment;
  final VoidCallback onRemove;

  const _TeamAssignmentRow({
    required this.assignment,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final employee = assignment['employee'] as Map<String, dynamic>?;
    final name = employee?['name']?.toString() ?? 'Empleado';
    final role = (assignment['role'] ?? employee?['role'])?.toString();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: theme.colorScheme.primaryContainer,
            child: Text(
              name.isNotEmpty ? name[0].toUpperCase() : '?',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (role != null)
                  Text(
                    role,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: onRemove,
            icon: const Icon(HugeIcons.strokeRoundedUserRemove01, size: 16),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            color: theme.colorScheme.error,
            tooltip: 'Quitar del equipo',
          ),
        ],
      ),
    );
  }
}
