import 'package:connek_frontend/core/ui/componentes/widgets/empty_space.dart';
import 'package:connek_frontend/core/ui/componentes/organismos/ds_tab_pills.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/invoice_card.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../../core/theme/locale_provider.dart';
import '../../providers/business_provider.dart';
import '../finances/business_invoice_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../finances/invoice_creator_page.dart';
import '../finances/invoice_settings_page.dart';
import '../finances/business_invoice_details_sheet.dart';
import 'business_proposal_details_sheet.dart';
import '../../sheets/business_proposal_sheet.dart';
import 'sales_shared_widgets.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Combined Sales page: Invoices (top) + Proposals/Quotes (bottom)
// ─────────────────────────────────────────────────────────────────────────────

const _kInvoiceStart = CkColors.info600;
const _kInvoiceEnd = CkColors.info500;
const _kProposalStart = CkColors.primary500;
const _kProposalEnd = CkColors.secondary500;

class BusinessSalesWidget extends ConsumerStatefulWidget {
  const BusinessSalesWidget({super.key});

  @override
  ConsumerState<BusinessSalesWidget> createState() =>
      _BusinessSalesWidgetState();
}

class _BusinessSalesWidgetState extends ConsumerState<BusinessSalesWidget> {
  // Per-section tab state
  String _invoiceTab = 'upcoming'; // 'upcoming' (Sent+Pending) | 'past' (Paid+Overdue)
  String _proposalTab = 'upcoming'; // 'upcoming' | 'past'

  // ── Invoice status helpers ──────────────────────────────────────────────────

  bool _isInvoicePast(String rawStatus) {
    final s = rawStatus.toLowerCase();
    return s == 'paid' ||
        s == 'pagada' ||
        s == 'overdue' ||
        s == 'vencida' ||
        s == 'retrasada';
  }

  Color _invoiceStatusColor(String mappedStatus) {
    switch (mappedStatus) {
      case 'Pagada':
        return CkColors.success600;
      case 'Por Cobrar':
      case 'Enviada':
        return CkColors.info600;
      case 'Pendiente':
        return CkColors.warning500;
      case 'Borrador':
        return CkColors.neutral400;
      case 'Vencida':
      case 'Retrasada':
        return CkColors.error500;
      default:
        return CkColors.neutral500;
    }
  }

  Color _invoiceStatusBg(String mappedStatus) {
    switch (mappedStatus) {
      case 'Pagada':
        return CkColors.success100;
      case 'Por Cobrar':
      case 'Enviada':
        return CkColors.primary50;
      case 'Pendiente':
        return CkColors.warning50;
      case 'Borrador':
        return CkColors.neutral100;
      case 'Vencida':
      case 'Retrasada':
        return CkColors.error50;
      default:
        return CkColors.neutral200;
    }
  }

  // ── Proposal status helpers ─────────────────────────────────────────────────

  bool _isProposalUpcoming(String status) {
    final s = status.toLowerCase();
    return s == 'pending' || s == 'sent';
  }

  _StatusStyle _proposalStatusStyle(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
      case 'sent':
        return _StatusStyle(
          color: CkColors.warning500,
          bg: CkColors.warning50,
          label: 'Enviada',
        );
      case 'accepted':
        return _StatusStyle(
          color: CkColors.info500,
          bg: CkColors.primary50,
          label: 'Aceptada',
        );
      case 'declined':
      case 'rejected':
        return _StatusStyle(
          color: CkColors.error500,
          bg: CkColors.error50,
          label: 'Rechazada',
        );
      default:
        return _StatusStyle(
          color: CkColors.neutral500,
          bg: CkColors.neutral200,
          label: status.isEmpty
              ? 'Pendiente'
              : status[0].toUpperCase() + status.substring(1),
        );
    }
  }

  // ── Invoice actions ─────────────────────────────────────────────────────────

  Future<void> _markInvoicePaid(dynamic rawId) async {
    if (rawId == null) return;
    await ref.read(businessRepositoryProvider).updateQuote(
      int.parse(rawId.toString()),
      {'status': 'paid'},
    );
    ref.invalidate(businessProvider);
  }

  Future<void> _markInvoiceSent(dynamic rawId) async {
    if (rawId == null) return;
    await ref.read(businessRepositoryProvider).updateQuote(
      int.parse(rawId.toString()),
      {'status': 'sent'},
    );
    ref.invalidate(businessProvider);
  }

  void _showInvoiceSheet({Map<String, dynamic>? initialData}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BusinessInvoiceSheet(initialData: initialData),
    );
  }

  void _showSearchModal(BuildContext context, bool isDark, List<Map<String, dynamic>> invoices) {
    final searchCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final query = searchCtrl.text.trim().toLowerCase();
          final filtered = query.isEmpty ? invoices : invoices.where((inv) {
            final name = (inv['client_name'] ?? '').toString().toLowerCase();
            final title = (inv['title'] ?? '').toString().toLowerCase();
            final id = (inv['id'] ?? '').toString().toLowerCase();
            return name.contains(query) || title.contains(query) || id.contains(query);
          }).toList();

          return Container(
            height: MediaQuery.of(ctx).size.height * 0.7,
            decoration: BoxDecoration(
              color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(width: 40, height: 4, decoration: BoxDecoration(color: CkColors.neutral500.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(2))),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: TextField(
                    controller: searchCtrl,
                    autofocus: true,
                    style: TextStyle(color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Buscar factura...',
                      hintStyle: TextStyle(color: CkColors.neutral500),
                      filled: true,
                      fillColor: isDark ? CkBnk.bnk1 : CkColors.neutral100,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      prefixIcon: Icon(HugeIcons.strokeRoundedSearch01, color: CkColors.neutral500, size: 20),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(child: Text(query.isEmpty ? 'Escribe para buscar' : 'Sin resultados', style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500)))
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final inv = filtered[i];
                            return ListTile(
                              title: Text(inv['title'] ?? inv['id'] ?? '', style: TextStyle(color: isDark ? CkColors.neutral0 : CkColors.neutral1000, fontWeight: FontWeight.w600, fontSize: 13)),
                              subtitle: Text('${inv['client_name'] ?? ''} · ${inv['amount'] ?? ''}', style: TextStyle(color: CkColors.neutral500, fontSize: 11)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              onTap: () => Navigator.pop(ctx),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _deleteInvoice(int id) async {
    final t = ref.read(translationProvider).value ?? {};
    final confirm = await showShadDialog<bool>(
      context: context,
      builder: (ctx) => ShadDialog.alert(
        title: Text(t['business_invoices_delete_title'] ?? 'Eliminar Factura'),
        description: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            t['business_invoices_delete_content'] ??
                '¿Estás seguro de eliminar esta factura?',
          ),
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t['business_invoices_cancel'] ?? 'Cancelar'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t['business_invoices_delete'] ?? 'Eliminar'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await ref.read(businessRepositoryProvider).deleteQuote(id);
      ref.invalidate(businessProvider);
    }
  }

  // ── Proposal actions ────────────────────────────────────────────────────────

  void _showCreateProposalSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const BusinessProposalSheet(),
    );
  }

  void _showEditProposalSheet(Map<String, dynamic> quote) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BusinessProposalSheet(quoteToEdit: quote),
    );
  }

  void _showProposalDetailsSheet(Map<String, dynamic> quote) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BusinessProposalDetailsSheet(quote: quote),
    );
  }

  Future<void> _deleteProposal(dynamic id) async {
    final confirm = await showShadDialog<bool>(
      context: context,
      builder: (ctx) => ShadDialog.alert(
        title: const Text('Eliminar Cotización'),
        description: const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('¿Estás seguro de eliminar esta cotización?'),
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      final success = await ref.read(businessProvider.notifier).deleteQuote(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success ? 'Cotización eliminada' : 'Error al eliminar cotización',
          ),
        ),
      );
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationProvider).value ?? {};
    final businessDataAsync = ref.watch(businessProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return businessDataAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (data) => _buildContent(context, t, data, isDark),
    );
  }

  Widget _buildContent(
    BuildContext context,
    Map<String, dynamic> t,
    dynamic data,
    bool isDark,
  ) {
    // ── Build invoice list from INVOICES table ────────────────────────────
    final allRawInvoices = (data.invoices as List?)?.cast<Map<String, dynamic>>() ?? <Map<String, dynamic>>[];
    // Also include quotes as legacy invoices
    final allRawQuotes = (data.quotes as List).cast<Map<String, dynamic>>();
    final allRaw = [...allRawInvoices, ...allRawQuotes];

    // All invoices (non-rejected), sorted for the current tab
    final invoices = allRaw
        .where((q) {
          final s = (q['status'] ?? '').toString().toLowerCase();
          return s != 'rejected' && s != 'rechazada';
        })
        .map((quote) {
          final statusRaw = quote['status'] ?? 'pending';
          String mappedStatus;
          switch (statusRaw.toString().toLowerCase()) {
            case 'paid':
            case 'pagada':
              mappedStatus = t['business_status_paid'] ?? 'Pagada';
              break;
            case 'accepted':
            case 'aceptada':
              mappedStatus = t['business_status_receivable'] ?? 'Por Cobrar';
              break;
            case 'sent':
            case 'enviada':
              mappedStatus = t['business_status_sent'] ?? 'Enviada';
              break;
            case 'draft':
            case 'borrador':
              mappedStatus = t['business_status_draft'] ?? 'Borrador';
              break;
            case 'overdue':
            case 'vencida':
            case 'retrasada':
              mappedStatus = t['business_status_overdue'] ?? 'Vencida';
              break;
            default:
              final s = statusRaw.toString();
              mappedStatus = s.isNotEmpty
                  ? s[0].toUpperCase() + s.substring(1).toLowerCase()
                  : s;
          }

          // Try to get client: from join (invoices), leads→requests→client (quotes), or fallback
          final directClient = quote['client']; // from join in invoices table
          final leads = quote['leads'];
          final request = leads != null ? leads['requests'] : null;
          final client = directClient is Map
              ? directClient
              : (request != null ? request['client'] : (leads != null ? leads['client'] : null));

          final clientName = client is Map
              ? '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'.trim()
              : (quote['client_name'] ?? 'Cliente');

          var clientImage = client != null
              ? (client['photo_id'] ??
                    client['profile_url'] ??
                    client['profile_image'])
              : null;

          if (clientImage != null &&
              clientImage is String &&
              clientImage.isNotEmpty &&
              !clientImage.startsWith('http') &&
              client is Map && client['id'] != null) {
            if (!clientImage.contains('/')) {
              clientImage = '${client['id']}/$clientImage';
            }
            clientImage = Supabase.instance.client.storage
                .from('client')
                .getPublicUrl(clientImage);
          } else if (clientImage is! String || (!clientImage.startsWith('http'))) {
            clientImage = null;
          }

          final amountCents =
              quote['amountCents'] ?? quote['amount_cents'] ?? 0;
          final amount = NumberFormat.currency(
            symbol: '\$',
            decimalDigits: 2,
          ).format(amountCents / 100);

          final dateStr = quote['created_at'];
          final date = dateStr != null
              ? DateTime.tryParse(dateStr)
              : DateTime.now();
          final dateLabel = date != null
              ? DateFormat('dd MMM yyyy').format(date)
              : '—';

          // Build title: prefer invoice_number, then description, then fallback
          final title = (quote['invoice_number'] as String?)?.isNotEmpty == true
              ? quote['invoice_number']
              : (quote['description'] as String?)?.isNotEmpty == true
                  ? quote['description']
                  : 'Factura #${quote['id']}';

          return {
            'id': quote['invoice_number'] ?? '#INV-${(quote['id'] ?? 0).toString().padLeft(6, '0')}',
            'raw_id': quote['id'],
            'business_id': quote['business_id'],
            'raw_status': statusRaw,
            'status': mappedStatus,
            'document_type': (quote['document_type'] ?? 'factura').toString(),
            'client': {
              'name': clientName.isEmpty ? 'Cliente' : clientName,
              'image': (clientImage is String ? clientImage : null) ??
                  'https://ui-avatars.com/api/?name=${Uri.encodeComponent(clientName.isEmpty ? 'C' : clientName)}&background=random',
            },
            'client_name': clientName.isEmpty ? 'Cliente' : clientName,
            'title': title,
            'dateLabel': dateLabel,
            'rawDate': dateStr,
            'amount': amount,
            'amount_cents': amountCents,
            'line_items': quote['line_items'],
            'is_tax_applied': quote['is_tax_applied'],
            'tax_amount_cents': quote['tax_amount_cents'],
            'currency': quote['currency'] ?? 'CAD',
            'due_date': quote['due_date'],
          };
        })
        .toList();

    final visibleInvoices = invoices.where((inv) {
      final rawStatus = (inv['raw_status'] ?? '').toString();
      switch (_invoiceTab) {
        case 'all':
          return true;
        case 'past':
          return _isInvoicePast(rawStatus);
        case 'upcoming':
        default:
          return !_isInvoicePast(rawStatus);
      }
    }).toList();

    // ── Build proposal list ──────────────────────────────────────────────────
    final allProposals = allRawQuotes;

    final visibleProposals = allProposals.where((q) {
      final status = (q['status'] ?? 'pending') as String;
      return _proposalTab == 'upcoming'
          ? _isProposalUpcoming(status)
          : !_isProposalUpcoming(status);
    }).toList();

    final totalUpcomingInvoices = invoices
        .where((inv) => !_isInvoicePast((inv['raw_status'] ?? '').toString()))
        .length;
    final totalUpcomingProposals = allProposals
        .where((q) => _isProposalUpcoming((q['status'] ?? 'pending') as String))
        .length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 40, 20, 180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EmptySpace(),
                  // ── Page Header ────────────────────────────────────────────
                  _PageHeader(
                    invoiceCount: invoices.length,
                    proposalCount: allProposals.length,
                    isDark: isDark,
                    t: t,
                    onAdd: () async {
                      final prefs = await SharedPreferences.getInstance();
                      final savedStyleId = prefs.getString('invoice_default_style_id');
                      if (!context.mounted) return;
                      final style = (savedStyleId != null && savedStyleId.isNotEmpty) ? savedStyleId : 'connek';
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(builder: (_) => InvoiceCreatorPage(styleId: style)),
                      );
                    },
                    onSearch: () => _showSearchModal(context, isDark, invoices),
                    onDrafts: () => setState(() => _invoiceTab = _invoiceTab == 'drafts' ? 'upcoming' : 'drafts'),
                    onRefresh: () => ref.invalidate(businessProvider),
                    onSettings: () {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute(builder: (_) => InvoiceSettingsPage(businessId: data.businessProfile?['id'] as int?)),
                      );
                    },
                  ),
                  const SizedBox(height: 14),

                  // ══════════════════════════════════════════════════════════
                  // SECTION 1 — FACTURAS — estilo Reservas (DsTabPills)
                  // ══════════════════════════════════════════════════════════
                  // 3 tabs igual al lado cliente — Todas / Pendientes / Pagadas
                  DsTabPills<String>(
                    selected: _invoiceTab,
                    onChanged: (v) => setState(() => _invoiceTab = v),
                    options: [
                      DsTabPillOption(
                          value: 'all', label: t['filter_all'] ?? 'Todas'),
                      DsTabPillOption(
                          value: 'upcoming',
                          label:
                              t['invoices_tab_pending'] ?? 'Pendientes'),
                      DsTabPillOption(
                          value: 'past',
                          label: t['invoices_tab_paid'] ?? 'Pagadas'),
                    ],
                  ),
                  const SizedBox(height: 14),

                  if (visibleInvoices.isEmpty)
                    _EmptySection(
                      icon: HugeIcons.strokeRoundedReceiptDollar,
                      title: switch (_invoiceTab) {
                        'past' => 'Sin facturas cobradas',
                        'upcoming' => 'Sin facturas pendientes',
                        _ => 'Aún no tienes facturas',
                      },
                      subtitle: switch (_invoiceTab) {
                        'past' => 'Las facturas cobradas aparecerán aquí',
                        'upcoming' =>
                          'Crea tu primera factura con el botón +',
                        _ => 'Aquí aparecerán todas tus facturas',
                      },
                      accentColors: const [_kInvoiceStart, _kInvoiceEnd],
                      isDark: isDark,
                    )
                  else
                    ...visibleInvoices.map((inv) => _buildInvoiceCard(inv, t)),

                  const SizedBox(height: 80),
                ],
              ),
            ),

            // FAB local eliminado para usar el QuickActionsFAB global
          ],
        ),
      ),
    );
  }

  // ── Invoice card builder ──────────────────────────────────────────
  // Usa el DS `InvoiceCard` (mismo lenguaje visual que `AppointmentCard`
  // de bookings): avatar + título bold + status chip + footer azul.
  Widget _buildInvoiceCard(Map<String, dynamic> inv, Map<String, dynamic> t) {
    final rawStatus = (inv['raw_status'] ?? '').toString().toLowerCase();
    final badge = switch (rawStatus) {
      'paid' || 'pagada' || 'completed' || 'completada' =>
        InvoiceStatusBadge.paid,
      'overdue' || 'vencida' => InvoiceStatusBadge.overdue,
      'sent' || 'enviada' || 'accepted' || 'aceptada' =>
        InvoiceStatusBadge.sent,
      'draft' || 'borrador' => InvoiceStatusBadge.draft,
      _ => InvoiceStatusBadge.pending,
    };
    final client = inv['client'] as Map;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InvoiceCard(
        invoiceId: inv['id'] as String,
        displayName: client['name'] as String,
        imageUrl: client['image'] as String?,
        dateLabel: inv['dateLabel'] as String,
        amountLabel: inv['amount'] as String,
        statusBadge: badge,
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useRootNavigator: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (_) => FractionallySizedBox(
            heightFactor: 0.95,
            child: BusinessInvoiceDetailsSheet(invoice: inv),
          ),
        ),
      ),
    );
  }

  // ── Proposal card builder ───────────────────────────────────────────────────

  Widget _buildProposalCard(Map<String, dynamic> q, Map<String, dynamic> t) {
    final status = (q['status'] ?? 'pending') as String;
    final style = _proposalStatusStyle(status);

    final amountCents = q['amountCents'] ?? q['amount_cents'] ?? 0;
    final amount = NumberFormat.currency(
      symbol: '\$',
      decimalDigits: 2,
    ).format(amountCents / 100);

    final dateStr = q['created_at'] as String?;
    final date = dateStr != null ? DateTime.tryParse(dateStr) : null;
    final dateLabel = date != null
        ? DateFormat('dd MMM yyyy').format(date)
        : '—';

    final id = 'PRO-${(q['id'] ?? 0).toString().padLeft(4, '0')}';
    final title = (q['description'] ?? 'Cotización de Servicio') as String;

    final leads = q['leads'];
    final requests = leads is Map ? leads['requests'] : null;
    final client = requests is Map
        ? requests['client']
        : (leads is Map ? leads['client'] : null);
    final clientName = client != null
        ? '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'.trim()
        : 'Cliente Desconocido';
    final clientImage =
        (client?['photo_id'] ??
                client?['profile_url'] ??
                client?['profile_image'])
            as String?;

    return SalesItemCard(
      id: id,
      title: title,
      status: style.label,
      statusColor: style.color,
      statusBgColor: style.bg,
      clientName: clientName.isEmpty ? 'Cliente' : clientName,
      clientImageUrl: clientImage,
      amount: amount,
      dateLabel: dateLabel,
      isInvoice: false,
      onTap: () => _showProposalDetailsSheet(q),
      onEdit: () => _showEditProposalSheet(q),
      onDelete: () => _deleteProposal(q['id']),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Page Header: title + subtitle + stats chips
// ─────────────────────────────────────────────────────────────────────────────

class _PageHeader extends StatelessWidget {
  final int invoiceCount;
  final int proposalCount;
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback? onAdd;
  final VoidCallback? onSearch;
  final VoidCallback? onDrafts;
  final VoidCallback? onRefresh;
  final VoidCallback? onSettings;

  const _PageHeader({
    required this.invoiceCount,
    required this.proposalCount,
    required this.isDark,
    required this.t,
    this.onAdd,
    this.onSearch,
    this.onDrafts,
    this.onRefresh,
    this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final iconClr = isDark ? CkColors.neutral500! : CkColors.neutral600!;
    return Row(
      children: [
        Expanded(
          child: Text(
            t['business_invoices_title'] ?? 'Invoices',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
        ),
        if (onSearch != null)
          IconButton(icon: Icon(HugeIcons.strokeRoundedSearch01, size: 20, color: iconClr), onPressed: onSearch, constraints: const BoxConstraints(minWidth: 36, minHeight: 36), padding: EdgeInsets.zero),
        if (onDrafts != null)
          IconButton(icon: Icon(HugeIcons.strokeRoundedArchive01, size: 20, color: iconClr), onPressed: onDrafts, constraints: const BoxConstraints(minWidth: 36, minHeight: 36), padding: EdgeInsets.zero),
        if (onRefresh != null)
          IconButton(icon: Icon(HugeIcons.strokeRoundedRefresh, size: 20, color: iconClr), onPressed: onRefresh, constraints: const BoxConstraints(minWidth: 36, minHeight: 36), padding: EdgeInsets.zero),
        if (onSettings != null)
          IconButton(icon: Icon(HugeIcons.strokeRoundedSettings01, size: 20, color: iconClr), onPressed: onSettings, constraints: const BoxConstraints(minWidth: 36, minHeight: 36), padding: EdgeInsets.zero),
        if (onAdd != null)
          GestureDetector(
            onTap: onAdd,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                // CTA blanco prominente — sin gradient, icono oscuro adentro.
                color: CkColors.neutral0,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.18),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.add_rounded,
                color: CkBnk.bnk1,
                size: 20,
              ),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Stat chip: colored dot + label pill
// ─────────────────────────────────────────────────────────────────────────────

class _StatChip extends StatelessWidget {
  final String label;
  final Color color;

  const _StatChip({required this.label, required this.color});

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

// ─────────────────────────────────────────────────────────────────────────────
// Section header: gradient bar + title + gradient count badge + Add button
// ─────────────────────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final int count;
  final IconData icon;
  final List<Color> accentColors;
  final VoidCallback onAdd;
  final bool isDark;

  const _SectionHeader({
    required this.title,
    required this.count,
    required this.icon,
    required this.accentColors,
    required this.onAdd,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Gradient accent bar
        Container(
          width: 3,
          height: 20,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: accentColors,
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        // Title
        Text(
          title,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.neutral800,
          ),
        ),
        const SizedBox(width: 8),
        // Gradient count badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: accentColors),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '$count',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: CkColors.neutral0,
            ),
          ),
        ),
        const Spacer(),
        // Gradient Add button
        GestureDetector(
          onTap: onAdd,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: accentColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: accentColors.first.withValues(alpha: 0.30),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  HugeIcons.strokeRoundedAdd01,
                  color: CkColors.neutral0,
                  size: 14,
                ),
                const SizedBox(width: 4),
                Text(
                  'Agregar',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: CkColors.neutral0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty section — gradient icon container + title + subtitle
// ─────────────────────────────────────────────────────────────────────────────

class _EmptySection extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> accentColors;
  final bool isDark;

  const _EmptySection({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accentColors,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: accentColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: accentColors.first.withValues(alpha: 0.25),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(icon, color: CkColors.neutral0, size: 32),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.white70 : CkColors.neutral600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: isDark ? CkColors.white38 : CkColors.black38,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Status style helper
// ─────────────────────────────────────────────────────────────────────────────

class _StatusStyle {
  final Color color;
  final Color bg;
  final String label;
  const _StatusStyle({
    required this.color,
    required this.bg,
    required this.label,
  });
}

// ── Sales Action Bar ─────────────────────────────────────────────────────────

class _SalesActionBar extends StatelessWidget {
  final bool isDark;
  final VoidCallback onSearch;
  final VoidCallback onDrafts;
  final VoidCallback onRefresh;

  const _SalesActionBar({
    required this.isDark,
    required this.onSearch,
    required this.onDrafts,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final iconClr = isDark ? CkColors.neutral500! : CkColors.neutral600!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _SalesActionIcon(icon: HugeIcons.strokeRoundedSearch01, label: 'Buscar', color: iconClr, onTap: onSearch),
          _SalesActionIcon(icon: HugeIcons.strokeRoundedArchive01, label: 'Borradores', color: iconClr, onTap: onDrafts),
          _SalesActionIcon(icon: HugeIcons.strokeRoundedRefresh, label: 'Recargar', color: iconClr, onTap: onRefresh),
        ],
      ),
    );
  }
}

class _SalesActionIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _SalesActionIcon({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22, color: color),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}
