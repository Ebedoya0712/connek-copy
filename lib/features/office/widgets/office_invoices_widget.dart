import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/page_top_clearance.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/core/network/api_client.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Office Invoices Widget — facturas de reservaciones en Ops
// ─────────────────────────────────────────────────────────────────────────────
class OfficeInvoicesWidget extends ConsumerStatefulWidget {
  const OfficeInvoicesWidget({super.key});

  @override
  ConsumerState<OfficeInvoicesWidget> createState() =>
      _OfficeInvoicesWidgetState();
}

class _OfficeInvoicesWidgetState
    extends ConsumerState<OfficeInvoicesWidget> {
  String _statusFilter = 'all';
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();
  Future<List<Map<String, dynamic>>>? _invoicesFuture;
  int? _lastBusinessId;

  static const _statusTabs = [
    (key: 'all', label: 'Todas', emoji: '🧾'),
    (key: 'pending', label: 'Pendiente', emoji: '⏳'),
    (key: 'proof_submitted', label: 'Comprobante', emoji: '📎'),
    (key: 'wallet_paid', label: 'Wallet', emoji: '💳'),
    (key: 'verified', label: 'Verificado', emoji: '✅'),
    (key: 'rejected', label: 'Rechazado', emoji: '❌'),
  ];

  void _ensureLoaded(int businessId) {
    if (_lastBusinessId == businessId && _invoicesFuture != null) return;
    _lastBusinessId = businessId;
    _invoicesFuture = _fetchInvoices(businessId);
  }

  Future<List<Map<String, dynamic>>> _fetchInvoices(int businessId) async {
    final res = await Supabase.instance.client
        .from('booking_invoices')
        .select(
            '*, bookings(id, start_time_utc, status, client:client_id(first_name, last_name))')
        .eq('business_id', businessId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }

  void _refresh(int businessId) {
    setState(() {
      _invoicesFuture = _fetchInvoices(businessId);
      _lastBusinessId = businessId;
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> all) {
    var list = all;

    if (_statusFilter != 'all') {
      list = list
          .where((inv) =>
              (inv['payment_status'] ?? 'pending') == _statusFilter)
          .toList();
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((inv) {
        final name = _clientName(inv).toLowerCase();
        final id = (inv['id'] ?? '').toString();
        final booking = inv['bookings'] as Map<String, dynamic>?;
        final bookingId = (booking?['id'] ?? '').toString();
        return name.contains(q) || id.contains(q) || bookingId.contains(q);
      }).toList();
    }

    return list;
  }

  // Total revenue: sum of verified + wallet_paid invoices
  double _totalRevenue(List<Map<String, dynamic>> all) {
    return all
        .where((inv) =>
            inv['payment_status'] == 'verified' ||
            inv['payment_status'] == 'wallet_paid')
        .fold(0.0, (sum, inv) {
      return sum + ((inv['total_amount_cents'] as num?)?.toDouble() ?? 0);
    });
  }

  Future<void> _verifyInvoice(
      int invoiceId, bool approved, int businessId) async {
    String rejectionReason = '';

    if (!approved) {
      final reasonCtrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
          title: const Text('Motivo de rechazo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Indica el motivo para que el cliente pueda corregirlo:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                autofocus: true,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Ej: Comprobante ilegible, monto incorrecto…',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8)),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 8),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                  backgroundColor: CkColors.error500),
              child: const Text('Rechazar'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      rejectionReason = reasonCtrl.text.trim().isEmpty
          ? 'Rechazado desde Ops'
          : reasonCtrl.text.trim();
      reasonCtrl.dispose();
    }

    final api = ref.read(apiClientProvider);
    try {
      final body = approved
          ? {'verified': true}
          : {'verified': false, 'rejection_reason': rejectionReason};
      await api.patch(
          '/payments/booking-invoice/$invoiceId/verify', body: body);
      _refresh(businessId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text(approved ? '✅ Pago aprobado' : '❌ Pago rechazado'),
          duration: const Duration(seconds: 2),
        ));
      }
    } catch (e) {
      // fallback: direct Supabase update
      await Supabase.instance.client.from('booking_invoices').update({
        'payment_status': approved ? 'verified' : 'rejected',
        if (!approved) 'rejection_reason': rejectionReason,
        if (approved) 'paid_at': DateTime.now().toIso8601String(),
      }).eq('id', invoiceId);
      _refresh(businessId);
    }
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'pending':
        return CkColors.warning500;
      case 'proof_submitted':
        return CkColors.secondary500;
      case 'wallet_paid':
        return CkColors.info500;
      case 'verified':
        return CkColors.success500;
      case 'rejected':
        return CkColors.error500;
      default:
        return CkColors.neutral500;
    }
  }

  String _statusLabel(String s) {
    const labels = {
      'pending': 'Pendiente',
      'proof_submitted': 'Comprobante enviado',
      'wallet_paid': 'Pagado (Wallet)',
      'verified': 'Verificado',
      'rejected': 'Rechazado',
    };
    return labels[s] ?? s;
  }

  String _formatDate(dynamic dt) {
    if (dt == null) return '—';
    try {
      final d = DateTime.parse(dt.toString()).toLocal();
      final months = [
        'Ene','Feb','Mar','Abr','May','Jun',
        'Jul','Ago','Sep','Oct','Nov','Dic',
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    } catch (_) {
      return dt.toString().substring(0, 10);
    }
  }

  String _clientName(Map<String, dynamic> inv) {
    final booking = inv['bookings'] as Map<String, dynamic>?;
    final client = booking?['client'] as Map<String, dynamic>?;
    if (client == null) return 'Cliente desconocido';
    final first = (client['first_name'] ?? '').toString();
    final last = (client['last_name'] ?? '').toString();
    final full = '$first $last'.trim();
    return full.isEmpty ? 'Sin nombre' : full;
  }

  @override
  Widget build(BuildContext context) {
    final businessAsync = ref.watch(businessProvider);
    final businessId =
        businessAsync.value?.businessProfile?['id'] as int?;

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
          const SizedBox(height: 10),
          _buildSearchBar(context),
          const SizedBox(height: 8),
          _buildStatusPills(context),
          const SizedBox(height: 10),
          Expanded(child: _buildContent(context, businessId)),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, int? businessId) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Facturas 🧾',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Facturas de reservaciones y su estado de pago.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            AppButton.outline(
              text: 'Actualizar',
              icon: HugeIcons.strokeRoundedRefresh,
              onPressed:
                  businessId == null ? null : () => _refresh(businessId),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextField(
        controller: _searchCtrl,
        onChanged: (v) => setState(() => _searchQuery = v.trim()),
        decoration: InputDecoration(
          hintText: 'Buscar cliente, # factura o # reservación…',
          prefixIcon: const Icon(HugeIcons.strokeRoundedSearch01, size: 20),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(HugeIcons.strokeRoundedCancel01, size: 18),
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
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: theme.colorScheme.outline),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusPills(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (int i = 0; i < _statusTabs.length; i++) ...[
            _InvStatusPill(
              emoji: _statusTabs[i].emoji,
              label: _statusTabs[i].label,
              isSelected: _statusFilter == _statusTabs[i].key,
              color: _statusTabs[i].key == 'all'
                  ? null
                  : _statusColor(_statusTabs[i].key),
              onTap: () =>
                  setState(() => _statusFilter = _statusTabs[i].key),
            ),
            if (i < _statusTabs.length - 1) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, int? businessId) {
    if (businessId == null || businessId == 0) {
      return const Center(child: CircularProgressIndicator());
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _invoicesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _buildError(
              context, snapshot.error.toString(), businessId);
        }
        final all = snapshot.data ?? [];
        final filtered = _applyFilter(all);
        return _buildList(context, filtered, all, businessId);
      },
    );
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
                  size: 40,
                  color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text('No se pudieron cargar las facturas',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(error,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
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
    List<Map<String, dynamic>> invoices,
    List<Map<String, dynamic>> allInvoices,
    int businessId,
  ) {
    final theme = Theme.of(context);
    final revenue = _totalRevenue(allInvoices);

    return Column(
      children: [
        // Revenue summary banner
        if (revenue > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: CkColors.success500.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: CkColors.success500
                        .withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(HugeIcons.strokeRoundedChartIncrease,
                      size: 18, color: CkColors.success600),
                  const SizedBox(width: 8),
                  Text(
                    'Cobrado: \$${(revenue / 100).toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: CkColors.success600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${allInvoices.where((i) => i['payment_status'] == 'verified' || i['payment_status'] == 'wallet_paid').length} facturas',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: CkColors.success600,
                    ),
                  ),
                ],
              ),
            ),
          ),

        // List
        Expanded(
          child: invoices.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: AppCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('🧾',
                              style: TextStyle(fontSize: 40)),
                          const SizedBox(height: 12),
                          Text(
                            _statusFilter == 'all'
                                ? 'Sin facturas todavía'
                                : 'Sin facturas en este estado',
                            style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Las facturas de reservaciones aparecerán aquí.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                  itemCount: invoices.length,
                  separatorBuilder: (_, i) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final inv = invoices[index];
                    return _InvoiceCard(
                      invoice: inv,
                      statusLabel: _statusLabel(
                          (inv['payment_status'] ?? 'pending')
                              .toString()),
                      statusColor: _statusColor(
                          (inv['payment_status'] ?? 'pending')
                              .toString()),
                      clientName: _clientName(inv),
                      formattedDate: _formatDate(inv['created_at']),
                      bookingDate: _formatDate(
                          (inv['bookings']
                              as Map<String, dynamic>?)?['start_time_utc']),
                      onApprove: inv['payment_status'] == 'proof_submitted'
                          ? () => _verifyInvoice(
                              (inv['id'] as num).toInt(),
                              true,
                              businessId)
                          : null,
                      onReject: inv['payment_status'] == 'proof_submitted'
                          ? () => _verifyInvoice(
                              (inv['id'] as num).toInt(),
                              false,
                              businessId)
                          : null,
                      onViewProof: (inv['proof_url'] as String?)
                                  ?.isNotEmpty ==
                              true
                          ? () => _showProofDialog(
                              context, inv['proof_url'] as String)
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _showProofDialog(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: CkColors.neutral1000,
        child: Stack(
          children: [
            InteractiveViewer(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, _, err) => const Center(
                  child: Icon(HugeIcons.strokeRoundedImageNotFound01,
                      color: CkColors.neutral0, size: 48),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(HugeIcons.strokeRoundedCancel01, color: CkColors.neutral0),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Invoice Card
// ─────────────────────────────────────────────────────────────────────────────
class _InvoiceCard extends StatelessWidget {
  final Map<String, dynamic> invoice;
  final String statusLabel;
  final Color statusColor;
  final String clientName;
  final String formattedDate;
  final String bookingDate;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onViewProof;

  const _InvoiceCard({
    required this.invoice,
    required this.statusLabel,
    required this.statusColor,
    required this.clientName,
    required this.formattedDate,
    required this.bookingDate,
    this.onApprove,
    this.onReject,
    this.onViewProof,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final invoiceId = (invoice['id'] as num).toInt();
    final bookingId = (invoice['booking_id'] as num?)?.toInt();
    final amountCents =
        (invoice['total_amount_cents'] as num?)?.toInt() ?? 0;
    final currency =
        (invoice['currency'] ?? 'CAD').toString().toUpperCase();
    final paymentMethod =
        (invoice['payment_method_type'] as String?)?.trim();
    final rejectionReason =
        (invoice['rejection_reason'] as String?)?.trim();
    final paidAt = invoice['paid_at'];

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: ID + status
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(HugeIcons.strokeRoundedReceiptDollar,
                    size: 16, color: statusColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Factura #$invoiceId',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (bookingId != null)
                      Text(
                        'Booking #$bookingId · $bookingDate',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              // Amount
              Text(
                '\$${(amountCents / 100).toStringAsFixed(2)} $currency',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Row 2: client + date
          Row(
            children: [
              Icon(HugeIcons.strokeRoundedUser,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  clientName,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                formattedDate,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Badges row
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              // Status badge
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: statusColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
              if (paymentMethod != null && paymentMethod.isNotEmpty)
                AppBadge.secondary(
                  paymentMethod == 'wallet'
                      ? '💳 Wallet'
                      : paymentMethod == 'transfer'
                          ? '🏦 Transferencia'
                          : paymentMethod,
                ),
              if (paidAt != null)
                AppBadge.outline(
                    '📅 ${_shortDate(paidAt.toString())}'),
            ],
          ),

          // Rejection reason
          if (rejectionReason != null && rejectionReason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: CkColors.error500.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: CkColors.error500
                        .withValues(alpha: 0.2)),
              ),
              child: Text(
                'Motivo: $rejectionReason',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: CkColors.error500,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],

          // Action buttons
          if (onApprove != null ||
              onReject != null ||
              onViewProof != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (onViewProof != null)
                  _InvActionBtn(
                    label: 'Ver comprobante',
                    icon: HugeIcons.strokeRoundedImage01,
                    color: CkColors.secondary500,
                    onTap: onViewProof!,
                  ),
                if (onApprove != null)
                  _InvActionBtn(
                    label: 'Aprobar',
                    icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                    color: CkColors.success500,
                    onTap: onApprove!,
                  ),
                if (onReject != null)
                  _InvActionBtn(
                    label: 'Rechazar',
                    icon: HugeIcons.strokeRoundedCancel01,
                    color: CkColors.error500,
                    onTap: onReject!,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _shortDate(String iso) {
    try {
      final d = DateTime.parse(iso).toLocal();
      return '${d.day}/${d.month}/${d.year}';
    } catch (_) {
      return iso.substring(0, 10);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Status Pill
// ─────────────────────────────────────────────────────────────────────────────
class _InvStatusPill extends StatelessWidget {
  final String emoji;
  final String label;
  final bool isSelected;
  final Color? color;
  final VoidCallback onTap;

  const _InvStatusPill({
    required this.emoji,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final activeColor = color ?? cs.primary;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(50),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: isSelected ? CkColors.neutral0 : cs.onSurfaceVariant,
                fontWeight:
                    isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Action Button
// ─────────────────────────────────────────────────────────────────────────────
class _InvActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _InvActionBtn({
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
              style: TextStyle(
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
