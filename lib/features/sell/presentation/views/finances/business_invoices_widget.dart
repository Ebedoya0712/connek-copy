import 'dart:ui';
import 'dart:convert';

import '../../../../chat/presentation/providers/chat_provider.dart';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../../core/theme/locale_provider.dart';
import '../../../../../core/theme/app_tokens.dart';
import '../../../../../core/ui/componentes/widgets/empty_space.dart';
import '../../../../../core/ui/componentes/widgets/texts.dart';
import '../../../../../core/ui/componentes/widgets/invoice_card.dart';
import '../../../../../core/ui/componentes/organismos/ds_tab_pills.dart';
import '../../providers/business_provider.dart';
import 'business_invoice_sheet.dart';
import 'business_invoice_details_sheet.dart';
import 'material_invoice_details_sheet.dart';
import '../../../../office/widgets/material_invoice_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'invoice_creator_page.dart';
import 'invoice_settings_page.dart';
import 'invoice_templates_store_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─── Status helpers ────────────────────────────────────────────────────────────

// ignore: unused_element
bool _isPast(String rawStatus) {
  final s = rawStatus.toString().toLowerCase();
  return s == 'paid' ||
      s == 'pagada' ||
      s == 'completed' ||
      s == 'completada' ||
      s == 'overdue' ||
      s == 'vencida' ||
      s == 'retrasada';
}

_StatusStyle _resolveStatus(String mappedStatus, bool isDark) {
  switch (mappedStatus) {
    case 'Pagada':
    case 'Completada':
      return _StatusStyle(
        label: mappedStatus,
        color: CkColors.success500,
        bg: isDark
            ? CkColors.success500.withValues(alpha: 0.12)
            : CkColors.success500.withValues(alpha: 0.08),
        icon: HugeIcons.strokeRoundedCheckmarkCircle01,
      );
    case 'Por Cobrar':
    case 'Enviada':
      return _StatusStyle(
        label: mappedStatus,
        color: CkColors.info500,
        bg: isDark
            ? CkColors.info500.withValues(alpha: 0.12)
            : CkColors.info100,
        icon: HugeIcons.strokeRoundedSent,
      );
    case 'Vencida':
    case 'Retrasada':
      return _StatusStyle(
        label: mappedStatus,
        color: CkColors.error500,
        bg: isDark
            ? CkColors.error500.withValues(alpha: 0.12)
            : CkColors.error500.withValues(alpha: 0.08),
        icon: HugeIcons.strokeRoundedAlert01,
      );
    default: // Pendiente / Borrador
      return _StatusStyle(
        label: mappedStatus,
        color: CkColors.warning500,
        bg: isDark
            ? CkColors.warning500.withValues(alpha: 0.12)
            : CkColors.warning500.withValues(alpha: 0.08),
        icon: HugeIcons.strokeRoundedHourglass,
      );
  }
}

class _StatusStyle {
  final String label;
  final Color color;
  final Color bg;
  final IconData icon;
  const _StatusStyle({
    required this.label,
    required this.color,
    required this.bg,
    required this.icon,
  });
}

// ─── Main Widget ──────────────────────────────────────────────────────────────

class BusinessInvoicesWidget extends ConsumerStatefulWidget {
  const BusinessInvoicesWidget({super.key});

  @override
  ConsumerState<BusinessInvoicesWidget> createState() =>
      _BusinessInvoicesWidgetState();
}

class _BusinessInvoicesWidgetState
    extends ConsumerState<BusinessInvoicesWidget> {
  // DDC hot-reload safety: new fields must use nullable store + lazy getter
  // so they survive hot reload without becoming `undefined` on the live instance.
  String? _selectedTabStore;
  String get _selectedTab => _selectedTabStore ?? 'upcoming';
  set _selectedTab(String v) => _selectedTabStore = v;

  String? _statusFilterStore;
  String get _statusFilter => _statusFilterStore ?? 'all';
  set _statusFilter(String v) => _statusFilterStore = v;

  String? _docTypeFilterStore;
  String get _docTypeFilter => _docTypeFilterStore ?? 'all';
  set _docTypeFilter(String v) => _docTypeFilterStore = v;

  bool? _dialOpenStore;
  bool get _dialOpen => _dialOpenStore ?? false;
  set _dialOpen(bool v) => _dialOpenStore = v;

  final TextEditingController _searchController = TextEditingController();

  String? _savedStyleId;
  String? _savedTemplateName;

  @override
  void initState() {
    super.initState();
    _loadDefaultTemplate();
  }

  Future<void> _loadDefaultTemplate() async {
    final prefs = await SharedPreferences.getInstance();
    final styleId = prefs.getString('invoice_default_style_id');
    final templateId = prefs.getString('invoice_default_template_id');
    debugPrint('🧾 Default template loaded: styleId=$styleId templateId=$templateId');
    if (mounted) {
      setState(() {
        _savedStyleId = styleId;
        _savedTemplateName = templateId;
      });
    }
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
          final filtered = query.isEmpty
              ? invoices
              : invoices.where((inv) {
                  final name = (inv['client_name'] ?? '').toString().toLowerCase();
                  final title = (inv['title'] ?? '').toString().toLowerCase();
                  final id = (inv['id'] ?? '').toString().toLowerCase();
                  return name.contains(query) || title.contains(query) || id.contains(query);
                }).toList();

          return Container(
            height: MediaQuery.of(ctx).size.height * 0.75,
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
                      hintText: 'Buscar factura por cliente, título o #...',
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
                              leading: Container(
                                width: 36, height: 36,
                                decoration: BoxDecoration(color: CkColors.info500.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                                child: const Icon(HugeIcons.strokeRoundedReceiptDollar, size: 18, color: CkColors.info500),
                              ),
                              title: Text(inv['title'] ?? inv['id'] ?? '', style: TextStyle(color: isDark ? CkColors.neutral0 : CkColors.neutral1000, fontWeight: FontWeight.w600, fontSize: 13)),
                              subtitle: Text('${inv['client_name'] ?? 'Sin cliente'} · ${inv['amount'] ?? ''}', style: TextStyle(color: CkColors.neutral500, fontSize: 11)),
                              trailing: Text(inv['status'] ?? '', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: CkColors.info500)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              onTap: () {
                                Navigator.pop(ctx);
                                // Could open invoice details here
                              },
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

  /// Always opens InvoiceCreatorPage directly with saved style (or default 'connek').
  /// Template selection is only done in Settings (gear icon).
  Future<void> _createInvoice() async {
    setState(() => _dialOpen = false);
    final style = (_savedStyleId != null && _savedStyleId!.isNotEmpty) ? _savedStyleId : 'connek';
    final result = await Navigator.of(context, rootNavigator: true).push<dynamic>(
      MaterialPageRoute(builder: (_) => InvoiceCreatorPage(styleId: style)),
    );
    if (!mounted) return;
    if (result is Map && result['refreshInvoices'] == true) {
      ref.invalidate(businessProvider);
    }
  }

  void _openTemplateStore() {
    setState(() => _dialOpen = false);
    final bizId = ref.read(businessProvider).valueOrNull?.businessProfile?['id'] as int?;
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => InvoiceTemplatesStore(businessId: bizId)),
    ).then((_) {
      _loadDefaultTemplate(); // Reload default after store closes
      ref.invalidate(businessProvider);
    });
  }

  Future<void> _openInvoiceCreator({Map<String, dynamic>? existingInvoice}) async {
    setState(() => _dialOpen = false);
    final result = await Navigator.of(context, rootNavigator: true).push<dynamic>(
      MaterialPageRoute(builder: (_) => InvoiceCreatorPage(existingInvoice: existingInvoice)),
    );
    if (!mounted) return;
    if (result is Map && result['refreshInvoices'] == true) {
      ref.invalidate(businessProvider);
      setState(() {
        _selectedTab = 'upcoming';
        _searchController.clear();
      });
    }
  }

  Future<void> _showInvoiceSheet({
    Map<String, dynamic>? initialData,
    String? initialDocType,
  }) async {
    setState(() => _dialOpen = false);
    final result = await showModalBottomSheet<dynamic>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BusinessInvoiceSheet(
        initialData: initialData,
        initialDocType: initialDocType,
      ),
    );
    if (!mounted) return;
    if (result is Map && result['refreshInvoices'] == true) {
      ref.invalidate(businessProvider);
      setState(() {
        _selectedTab = 'upcoming';
        _searchController.clear();
      });
    }
  }

  Future<void> _shareInvoiceToChat(Map<String, dynamic> invoice) async {
    final rawId = invoice['raw_id'] ?? invoice['id'];
    if (rawId == null) return;
    final int invoiceId = int.tryParse(rawId.toString()) ?? 0;
    if (invoiceId == 0) return;

    final clientMap = invoice['client'] as Map?;
    final dynamic rawClientId = clientMap?['id'] ?? invoice['client_id'];
    final int? clientId = int.tryParse(rawClientId?.toString() ?? '');

    if (clientId == null || clientId == 0) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: Cliente no encontrado')));
      return;
    }

    final rawAmtStr = invoice['amount']?.toString().replaceAll(RegExp(r'[^\d.]'), '') ?? '0';
    final amount = double.tryParse(rawAmtStr) ?? 0.0;
    final description = invoice['title'] ?? invoice['serviceName'] ?? 'Service';
    final status = invoice['status']?.toString().toLowerCase() ?? 'pending';

    final businessData = await ref.read(businessProvider.future);
    final businessId = businessData.businessProfile?['id'] as int?;
    if (businessId == null) return;

    int? targetConvId;
    try {
      final convs = await ref.read(chatProvider.future);
      final match = convs.cast<ChatConversation?>().firstWhere(
            (c) => c != null && c.contactId == clientId,
            orElse: () => null,
          );
      targetConvId = match?.id;
    } catch (_) {}

    if (targetConvId == null) {
      try {
        targetConvId = await ref.read(chatProvider.notifier).createConversation(
              clientId: clientId,
              businessId: businessId,
            );
      } catch (_) {}
    }

    if (targetConvId != null) {
      final content = jsonEncode({
        'invoiceId': invoiceId,
        'amount': amount,
        'currency': 'USD',
        'description': description,
        'status': status,
        'created_at': DateTime.now().toIso8601String(),
      });
      await ref.read(chatProvider.notifier).sendMessage(
            targetConvId,
            content,
            contentType: 'invoice_request',
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Factura interactiva enviada al chat del cliente ✓'),
            backgroundColor: CkColors.success600,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } else {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: No se pudo abrir chat con el cliente')));
    }
  }

  void _openScanSupplierInvoice(int businessId) {
    setState(() => _dialOpen = false);
    final repo = ref.read(businessRepositoryProvider);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MaterialInvoiceSheet(
        businessId: businessId,
        repo: repo,
        resources: const [],
      ),
    );
  }

  Future<void> _changeInvoiceStatus(dynamic rawId, String newStatus) async {
    final id = rawId is int ? rawId : int.tryParse(rawId.toString());
    if (id == null) { debugPrint('❌ changeInvoiceStatus: invalid id=$rawId'); return; }
    try {
      await ref.read(businessRepositoryProvider).updateInvoice(id, {'status': newStatus});
      ref.invalidate(businessProvider);
    } catch (e) {
      debugPrint('❌ changeInvoiceStatus failed: $e');
    }
  }

  Future<void> _editInvoice(Map<String, dynamic> inv) async {
    setState(() => _dialOpen = false);
    final result = await Navigator.of(context, rootNavigator: true).push<dynamic>(
      MaterialPageRoute(builder: (_) => InvoiceCreatorPage(existingInvoice: inv, styleId: _savedStyleId)),
    );
    if (!mounted) return;
    if (result is Map && result['refreshInvoices'] == true) {
      ref.invalidate(businessProvider);
    }
  }

  Future<void> _deleteInvoice(dynamic rawId) async {
    final id = rawId is int ? rawId : int.tryParse(rawId.toString());
    if (id == null) { debugPrint('❌ deleteInvoice: invalid id=$rawId'); return; }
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
      await ref.read(businessRepositoryProvider).deleteInvoice(id);
      ref.invalidate(businessProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationProvider).value ?? {};
    final businessDataAsync = ref.watch(businessProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return businessDataAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (data) {
        final allInvoices = _buildInvoices(data, t);
        final invoices = _filterInvoices(allInvoices);
        final businessId = data.businessProfile?['id'] as int?;

        // Stats
        final fmt = NumberFormat.currency(symbol: '\$', decimalDigits: 2);

        // Por Cobrar: active (sent/accepted) invoices
        final totalReceivable = allInvoices.where((inv) {
          final raw = inv['raw_status'].toString().toLowerCase();
          final dt = (inv['document_type'] as String? ?? '').toLowerCase();
          return dt != 'estimacion' &&
              (raw == 'sent' || raw == 'enviada' || raw == 'accepted' || raw == 'aceptada' || raw == 'pending' || raw == 'pendiente');
        }).fold<double>(0, (sum, inv) => sum + ((inv['raw_amount_cents'] as int? ?? 0) / 100));

        // Pagadas
        final totalPaid = allInvoices.where((inv) {
          final raw = inv['raw_status'].toString().toLowerCase();
          return raw == 'paid' || raw == 'pagada' || raw == 'completed' || raw == 'completada';
        }).fold<double>(0, (sum, inv) => sum + ((inv['raw_amount_cents'] as int? ?? 0) / 100));

        // Vencidas
        final totalOverdue = allInvoices.where((inv) {
          final raw = inv['raw_status'].toString().toLowerCase();
          return raw == 'overdue' || raw == 'vencida' || raw == 'retrasada';
        }).fold<double>(0, (sum, inv) => sum + ((inv['raw_amount_cents'] as int? ?? 0) / 100));

        // Pending (draft/pending)
        final _ = allInvoices.where((inv) {
          final raw = inv['raw_status'].toString().toLowerCase();
          return raw == 'pending' || raw == 'pendiente' || raw == 'draft' || raw == 'borrador';
        }).length;

        final countEstimaciones = allInvoices.where((inv) {
          final dt = (inv['document_type'] as String? ?? '').toLowerCase();
          return dt == 'estimacion';
        }).length;

        return GestureDetector(
          onTap: () {
            if (_dialOpen) setState(() => _dialOpen = false);
          },
          behavior: HitTestBehavior.translucent,
          child: Stack(
            children: [
              CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.px20,
                        0,
                        AppSpacing.px20,
                        0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const EmptySpace(),
                          // ── Page header ──────────────────────────────────
                          _PageHeader(
                            isDark: isDark,
                            t: t,
                            onAdd: () => _createInvoice(),
                            onSearch: () => _showSearchModal(context, isDark, allInvoices),
                            onDrafts: () => setState(() {
                              _statusFilter = _statusFilter == 'draft' ? 'all' : 'draft';
                            }),
                            onRefresh: () => ref.invalidate(businessProvider),
                            onSettings: () {
                              final bizId = ref.read(businessProvider).valueOrNull?.businessProfile?['id'] as int?;
                              Navigator.of(context, rootNavigator: true).push(
                                MaterialPageRoute(builder: (_) => InvoiceSettingsPage(businessId: bizId)),
                              ).then((_) => _loadDefaultTemplate());
                            },
                          ),
                          const SizedBox(height: 10),

                          const SizedBox(height: 10),

                          // ── Stats cards ──────────────────────────────────
                          _StatsRow(
                            isDark: isDark,
                            totalReceivable: totalReceivable,
                            totalPaid: totalPaid,
                            totalOverdue: totalOverdue,
                            countEstimaciones: countEstimaciones,
                            fmt: fmt,
                            t: t,
                          ),
                          const SizedBox(height: AppSpacing.px20),

                          // ── Status filter tabs (estilo Reservas) ────────
                          DsTabPills<String>(
                            selected: _statusFilter,
                            onChanged: (v) =>
                                setState(() => _statusFilter = v),
                            options: const [
                              DsTabPillOption(value: 'all', label: 'Todos'),
                              DsTabPillOption(
                                  value: 'pending', label: 'Pendientes'),
                              DsTabPillOption(value: 'paid', label: 'Pagadas'),
                              DsTabPillOption(
                                  value: 'overdue', label: 'Vencidas'),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.px10),

                          const SizedBox(height: AppSpacing.px12),

                          // ── Search ───────────────────────────────────────
                          _SearchBar(
                            controller: _searchController,
                            isDark: isDark,
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: AppSpacing.px16),

                          // ── Count label ──────────────────────────────────
                          if (invoices.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.px8,
                              ),
                              child: Text(
                                () {
                                  final n = invoices.length;
                                  if (_docTypeFilter == 'estimacion') return '$n cotización${n == 1 ? '' : 'es'}';
                                  if (_docTypeFilter == 'factura') return '$n factura${n == 1 ? '' : 's'}';
                                  return '$n documento${n == 1 ? '' : 's'}';
                                }(),
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: AppTypography.textXs,
                                  fontWeight: AppTypography.medium,
                                  color: AppColors.muted(context),
                                  letterSpacing: AppTypography.trackingWide,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // ── Invoice list ──────────────────────────────────────────
                  SliverToBoxAdapter(child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Text('${invoices.length} facturas', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? CkColors.white54 : CkColors.neutral600)),
                  )),
                  if (invoices.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(40),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(HugeIcons.strokeRoundedReceiptDollar, size: 48, color: isDark ? CkColors.white24 : CkColors.neutral300),
                          const SizedBox(height: 12),
                          Text('Sin facturas', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w600, color: isDark ? CkColors.white38 : CkColors.neutral400)),
                          const SizedBox(height: 4),
                          Text('Crea tu primera factura con el botón +', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: isDark ? CkColors.white24 : CkColors.neutral400)),
                        ]),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.px20,
                        0,
                        AppSpacing.px20,
                        100,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (ctx, i) {
                            final inv = invoices[i];
                            final rawStatus =
                                inv['raw_status'].toString().toLowerCase();
                            final badge = switch (rawStatus) {
                              'paid' || 'pagada' ||
                              'completed' || 'completada' =>
                                InvoiceStatusBadge.paid,
                              'overdue' || 'vencida' =>
                                InvoiceStatusBadge.overdue,
                              'sent' || 'enviada' ||
                              'accepted' || 'aceptada' =>
                                InvoiceStatusBadge.sent,
                              'draft' || 'borrador' =>
                                InvoiceStatusBadge.draft,
                              _ => InvoiceStatusBadge.pending,
                            };
                            return Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.px10,
                            ),
                            child: InvoiceCard(
                              invoiceId: inv['id']?.toString() ?? '',
                              displayName: inv['client_name']?.toString() ?? 'Cliente',
                              dateLabel: inv['dateLabel']?.toString() ?? '',
                              amountLabel: inv['amount']?.toString() ?? '\$0.00',
                              statusBadge: badge,
                              onTap: () => showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                useRootNavigator: true,
                                useSafeArea: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) => FractionallySizedBox(
                                  heightFactor: 0.95,
                                  child: inv['is_material'] == true
                                      ? MaterialInvoiceDetailsSheet(invoice: inv['original_data'] ?? inv)
                                      : BusinessInvoiceDetailsSheet(invoice: inv),
                                ),
                              ),
                            ),
                          );
                          },
                          childCount: invoices.length,
                        ),
                      ),
                    ),
                ],
              ),

              // ── Speed dial FAB ────────────────────────────────────────────
              Positioned(
                right: AppSpacing.px20,
                bottom: AppSpacing.px20,
                child: _SpeedDial(
                  isOpen: _dialOpen,
                  isDark: isDark,
                  onToggle: () => setState(() => _dialOpen = !_dialOpen),
                  onNewInvoice: () => _createInvoice(),
                  onNewQuote: () => _showInvoiceSheet(initialDocType: 'estimacion'),
                  onScanInvoice: businessId != null
                      ? () => _openScanSupplierInvoice(businessId)
                      : null,
                ),
              ),
              // ── Always-visible "Crear Factura" button ──────────────────────
              Positioned(
                left: AppSpacing.px20,
                right: 90,
                bottom: 70,
                child: GestureDetector(
                  onTap: _createInvoice,
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [CkColors.info500, CkColors.secondary600],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: CkColors.info500.withValues(alpha: 0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(HugeIcons.strokeRoundedReceiptDollar, color: CkColors.neutral0, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          'Crear Factura',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: CkColors.neutral0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Data helpers ────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> _buildInvoices(
    dynamic data,
    Map<String, dynamic> t,
  ) {
    final invoicesOnly = data.invoices as List<Map<String, dynamic>>? ?? [];
    final rawInvoices = [...invoicesOnly];
    debugPrint('═══════════════════════════════════════════════════');
    debugPrint('📋 INVOICES DEBUG: ${rawInvoices.length} raw from DB');
    debugPrint('📋 statusFilter: $_statusFilter | docTypeFilter: $_docTypeFilter | search: "${_searchController.text}"');
    for (int idx = 0; idx < rawInvoices.length; idx++) {
      final inv = rawInvoices[idx];
      debugPrint('📋 [$idx] id=${inv['id']} status="${inv['status']}" type="${inv['document_type']}" amount=${inv['amount_cents']} desc="${inv['description']}" created=${inv['created_at']}');
    }
    if (rawInvoices.isEmpty) {
      debugPrint('⚠️ NO INVOICES! Check: 1) table "invoices" exists 2) RLS allows SELECT 3) business_id matches');
    }
    debugPrint('═══════════════════════════════════════════════════');
    final mappedInvoices = rawInvoices
        .where((inv) {
          final status = inv['status']?.toString().toLowerCase() ?? 'pending';
          return status != 'rejected' && status != 'rechazada' && status != 'cancelled';
        })
        .map<Map<String, dynamic>>((inv) {
          final statusRaw = inv['status'] ?? 'pending';
          final mappedStatus = _mapStatus(statusRaw, t);

          // Client comes joined from Supabase: client:client_id(...)
          final rawClient = inv['client'];
          final client = rawClient is Map ? Map<String, dynamic>.from(rawClient) : null;

          final clientName = client != null
              ? '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'.trim()
              : 'Cliente';
          debugPrint('📋 Invoice ${inv['id']}: rawClient type=${rawClient.runtimeType} clientName="$clientName"');

          var clientImage = client != null
              ? (client['photo_id'] ??
                    client['profile_url'] ??
                    client['profile_image'])
              : null;

          if (clientImage != null &&
              clientImage is String &&
              clientImage.isNotEmpty &&
              !clientImage.startsWith('http') &&
              client?['id'] != null) {
            if (!clientImage.contains('/')) {
              clientImage = '${client!['id']}/$clientImage';
            }
            clientImage = Supabase.instance.client.storage
                .from('client')
                .getPublicUrl(clientImage);
          } else if (clientImage is! String || (!clientImage.startsWith('http'))) {
            clientImage = null;
          }

          final amountCents = (inv['amount_cents'] as num?)?.toInt() ?? 0;
          final dateStr = inv['created_at'] as String?;
          final date = dateStr != null ? DateTime.tryParse(dateStr) : null;

          // Normalise line_items — may be JSONB list or JSON string from Supabase
          dynamic rawLineItems = inv['line_items'];
          if (rawLineItems is String && rawLineItems.isNotEmpty) {
            try { rawLineItems = jsonDecode(rawLineItems); } catch (_) { rawLineItems = null; }
          }

          return {
            'id': inv['invoice_number'] ?? '#INV-${(inv['id'] ?? 0).toString().padLeft(6, '0')}',
            'raw_id': inv['id'],
            'business_id': inv['business_id'],
            'lead_id': inv['lead_id'],
            'raw_status': statusRaw,
            'raw_amount_cents': amountCents,
            'taxAmountCents': (inv['tax_amount_cents'] as num?)?.toInt() ?? 0,
            'isTaxApplied': inv['is_tax_applied'] ?? false,
            'document_type': inv['document_type'] ?? 'factura',
            'status': mappedStatus,
            'paid': statusRaw.toString().toLowerCase() == 'paid' ||
                statusRaw.toString().toLowerCase() == 'pagada',
            'client_name': clientName.isEmpty ? 'Cliente' : clientName,
            'client_image': clientImage is String ? clientImage : null,
            'client': client,
            'client_id': inv['client_id'],
            'title': _decodeDescription(inv['description']?.toString() ?? ''),
            'line_items': rawLineItems is List ? rawLineItems : null,
            'date': date,
            'dateLabel': date != null
                ? DateFormat('dd MMM yyyy').format(date)
                : '—',
            'rawDate': dateStr,
            'amount': NumberFormat.currency(
              symbol: '\$',
              decimalDigits: 2,
            ).format(amountCents / 100),
          };
        })
        .toList();

    return mappedInvoices;
  }

  List<Map<String, dynamic>> _filterInvoices(
    List<Map<String, dynamic>> all,
  ) {
    final result = all.where((inv) {
      final rawStatus = inv['raw_status'].toString().toLowerCase();

      // Status filter (the scrollable chips)
      if (_statusFilter != 'all') {
        switch (_statusFilter) {
          case 'paid':
            if (rawStatus != 'paid' && rawStatus != 'pagada' &&
                rawStatus != 'completed' && rawStatus != 'completada') return false;
            break;
          case 'draft':
            if (rawStatus != 'draft' && rawStatus != 'borrador') return false;
            break;
          case 'pending':
            if (rawStatus != 'pending' && rawStatus != 'pendiente') return false;
            break;
          case 'sent':
            if (rawStatus != 'sent' && rawStatus != 'enviada' &&
                rawStatus != 'accepted' && rawStatus != 'aceptada' &&
                rawStatus != 'pending' && rawStatus != 'pendiente') return false;
            break;
          case 'overdue':
            if (rawStatus != 'overdue' && rawStatus != 'vencida' &&
                rawStatus != 'retrasada') return false;
            break;
        }
      }

      if (_docTypeFilter != 'all') {
        final dt = (inv['document_type'] as String? ?? 'factura').toLowerCase();
        if (dt != _docTypeFilter) return false;
      }

      final query = _searchController.text.trim().toLowerCase();
      if (query.isEmpty) return true;
      return inv['title'].toString().toLowerCase().contains(query) ||
          inv['client_name'].toString().toLowerCase().contains(query) ||
          inv['id'].toString().toLowerCase().contains(query);
    }).toList();
    debugPrint('📋 _filterInvoices: ${all.length} in → ${result.length} out (filter=$_statusFilter)');
    if (result.length < all.length) {
      for (final inv in all) {
        final rs = inv['raw_status'].toString().toLowerCase();
        final inResult = result.any((r) => r['id'] == inv['id']);
        if (!inResult) debugPrint('   ❌ FILTERED OUT: id=${inv['id']} raw_status="$rs" docType="${inv['document_type']}"');
      }
    }
    return result;
  }

  /// Decode description that may be JSON-encoded as {"_i":[...],"_t":"text"}.
  String _decodeDescription(String raw) {
    final s = raw.trim();
    if (s.contains('"_i"')) {
      try {
        final obj = jsonDecode(s) as Map<String, dynamic>;
        final text = (obj['_t'] as String?)?.trim() ?? '';
        if (text.isNotEmpty) return text;
        final items = obj['_i'];
        if (items is List && items.isNotEmpty) {
          final names = items
              .whereType<Map>()
              .map((e) => ((e['title'] ?? e['name'] ?? '') as Object).toString().trim())
              .where((n) => n.isNotEmpty)
              .join(', ');
          if (names.isNotEmpty) return names;
        }
      } catch (_) {}
    }
    return s.isEmpty ? 'Factura de Servicio' : s;
  }

  String _mapStatus(String rawStatus, Map<String, dynamic> t) {
    switch (rawStatus.toString().toLowerCase()) {
      case 'paid':
      case 'pagada':
        return t['business_status_paid'] ?? 'Pagada';
      case 'completed':
      case 'completada':
        return t['business_status_completed'] ?? 'Completada';
      case 'accepted':
      case 'aceptada':
        return t['business_status_receivable'] ?? 'Por Cobrar';
      case 'sent':
      case 'enviada':
        return t['business_status_sent'] ?? 'Enviada';
      case 'draft':
      case 'borrador':
        return t['business_status_draft'] ?? 'Borrador';
      case 'overdue':
      case 'vencida':
      case 'retrasada':
        return t['business_status_overdue'] ?? 'Vencida';
      default:
        final s = rawStatus.toString();
        return s.isNotEmpty ? s[0].toUpperCase() + s.substring(1) : s;
    }
  }

  bool _canMarkPaid(Map<String, dynamic> inv) {
    final raw = inv['raw_status'].toString().toLowerCase();
    return inv['raw_id'] != null && raw != 'paid' && raw != 'pagada';
  }

  bool _canMarkSent(Map<String, dynamic> inv) {
    final raw = inv['raw_status'].toString().toLowerCase();
    return inv['raw_id'] != null &&
        raw != 'sent' &&
        raw != 'enviada' &&
        raw != 'paid' &&
        raw != 'pagada';
  }
}

// ─── Page Header ──────────────────────────────────────────────────────────────

class _PageHeader extends StatelessWidget {
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback? onAdd;
  final VoidCallback? onSearch;
  final VoidCallback? onDrafts;
  final VoidCallback? onRefresh;
  final VoidCallback? onSettings;

  const _PageHeader({required this.isDark, required this.t, this.onAdd, this.onSearch, this.onDrafts, this.onRefresh, this.onSettings});

  @override
  Widget build(BuildContext context) {
    final iconClr = isDark ? CkColors.neutral500! : CkColors.neutral600!;
    return Row(
      children: [
        Expanded(
          child: HeaderText(t['business_invoices_title'] ?? 'Invoices'),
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
                gradient: const LinearGradient(colors: [CkColors.info500, CkColors.secondary600]),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(HugeIcons.strokeRoundedAdd01, color: CkColors.neutral0, size: 18),
            ),
          ),
      ],
    );
  }
}

class _InvoiceActionBar extends StatelessWidget {
  final bool isDark;
  final VoidCallback onSearch;
  final VoidCallback onDrafts;
  final VoidCallback onRefresh;

  const _InvoiceActionBar({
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
          _ActionIcon(icon: HugeIcons.strokeRoundedSearch01, label: 'Buscar', color: iconClr, onTap: onSearch),
          _ActionIcon(icon: HugeIcons.strokeRoundedArchive01, label: 'Borradores', color: iconClr, onTap: onDrafts),
          _ActionIcon(icon: HugeIcons.strokeRoundedRefresh, label: 'Recargar', color: iconClr, onTap: onRefresh),
        ],
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionIcon({required this.icon, required this.label, required this.color, required this.onTap});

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

// ─── Stats Row ────────────────────────────────────────────────────────────────

class _StatsRow extends StatelessWidget {
  final bool isDark;
  final double totalReceivable;
  final double totalPaid;
  final double totalOverdue;
  final int countEstimaciones;
  final NumberFormat fmt;
  final Map<String, dynamic> t;

  const _StatsRow({
    required this.isDark,
    required this.totalReceivable,
    required this.totalPaid,
    required this.totalOverdue,
    required this.countEstimaciones,
    required this.fmt,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: t['invoices_stat_sent'] ?? 'Sent',
                value: fmt.format(totalReceivable),
                color: CkColors.info500,
                icon: HugeIcons.strokeRoundedChartIncrease,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: AppSpacing.px10),
            Expanded(
              child: _StatCard(
                label: t['invoices_stat_billed'] ?? 'Billed',
                value: fmt.format(totalPaid),
                color: CkColors.success500,
                icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                isDark: isDark,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.px10),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                label: 'Vencidas',
                value: totalOverdue > 0 ? fmt.format(totalOverdue) : '—',
                color: CkColors.error500,
                icon: HugeIcons.strokeRoundedAlert01,
                isDark: isDark,
              ),
            ),
            const SizedBox(width: AppSpacing.px10),
            Expanded(
              child: _StatCard(
                label: 'Estimaciones',
                value: '$countEstimaciones cot.',
                color: CkColors.secondary600,
                icon: HugeIcons.strokeRoundedCalculator,
                isDark: isDark,
              ),
            ),
          ],
        ),
      ],
    );
  }
}


class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final bool isDark;

  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.px16),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1
            : CkColors.neutral0,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const Spacer(),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.px10),
          Text(
            value,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textXl,
              fontWeight: AppTypography.bold,
              color: AppColors.primary(context),
              height: AppTypography.leadingTight,
            ),
          ),
          const SizedBox(height: AppSpacing.px2),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textXs,
              fontWeight: AppTypography.medium,
              color: AppColors.muted(context),
            ),
          ),
        ],
      ),
    );
  }
}


// ignore: unused_element
// ─── Tab Toggle (retained) ────────────────────────────────────────────────────
// ignore: unused_element
class _TabToggle extends StatelessWidget {

  final String selected;
  final bool isDark;
  final ValueChanged<String> onChanged;

  const _TabToggle({
    required this.selected,
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.px4),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.05)
            : CkColors.neutral1000.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        children: [
          _Tab(
            label: 'Sent',
            icon: HugeIcons.strokeRoundedSent,
            isActive: selected == 'upcoming',
            isDark: isDark,
            onTap: () => onChanged('upcoming'),
          ),
          _Tab(
            label: 'Billed',
            icon: HugeIcons.strokeRoundedCheckmarkCircle01,
            isActive: selected == 'past',
            isDark: isDark,
            onTap: () => onChanged('past'),
          ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final bool isDark;
  final VoidCallback onTap;

  const _Tab({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDurations.normal,
          curve: AppCurves.standard,
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.px10,
            horizontal: AppSpacing.px12,
          ),
          decoration: BoxDecoration(
            color: isActive
                ? (isDark ? CkColors.neutral700 : CkColors.neutral0)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            boxShadow: isActive ? AppShadows.sm(
              CkColors.neutral1000.withValues(alpha: isDark ? 0.25 : 0.07),
            ) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: isActive
                    ? (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                    : CkColors.neutral500,
              ),
              const SizedBox(width: AppSpacing.px6),
              Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textSm,
                  fontWeight: isActive
                      ? AppTypography.semibold
                      : AppTypography.medium,
                  color: isActive
                      ? (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                      : CkColors.neutral500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Doc Type Filter ──────────────────────────────────────────────────────────

class _DocTypeFilter extends StatelessWidget {
  final String selected; // 'all' | 'factura' | 'estimacion'
  final bool isDark;
  final ValueChanged<String> onChanged;

  const _DocTypeFilter({
    required this.selected,
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final entry in [
          ('all', 'Todos', HugeIcons.strokeRoundedTask01),
          ('factura', 'Facturas', HugeIcons.strokeRoundedReceiptDollar),
          ('estimacion', 'Cotizaciones', HugeIcons.strokeRoundedCalculator),
        ]) ...[
          _FilterChip(
            label: entry.$2,
            icon: entry.$3,
            isSelected: selected == entry.$1,
            isDark: isDark,
            color: entry.$1 == 'estimacion' ? CkColors.info500 : CkColors.secondary600,
            onTap: () => onChanged(entry.$1),
          ),
          if (entry.$1 != 'estimacion') const SizedBox(width: AppSpacing.px6),
        ],
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final bool isDark;
  final Color color;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.isDark,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = isSelected ? color : CkColors.neutral400;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: isDark ? 0.18 : 0.1)
              : (isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral1000.withValues(alpha: 0.03)),
          borderRadius: BorderRadius.circular(AppRadius.full),
          border: Border.all(
            color: isSelected ? color.withValues(alpha: 0.4) : (isDark ? CkColors.neutral0.withValues(alpha: 0.07) : CkColors.neutral1000.withValues(alpha: 0.07)),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: activeColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: AppTypography.textXs,
                fontWeight: isSelected ? AppTypography.semibold : AppTypography.medium,
                color: activeColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Search Bar ───────────────────────────────────────────────────────────────

class _SearchBar extends StatelessWidget {
  final TextEditingController controller;
  final bool isDark;
  final ValueChanged<String> onChanged;

  const _SearchBar({
    required this.controller,
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.07)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
        boxShadow: AppShadows.sm(
          CkColors.neutral1000.withValues(alpha: isDark ? 0.2 : 0.04),
        ),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: AppTypography.textMd,
          color: AppColors.primary(context),
        ),
        decoration: InputDecoration(
          hintText: 'Buscar facturas...',
          hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: AppTypography.textMd,
            color: CkColors.neutral400,
          ),
          prefixIcon: Icon(
            HugeIcons.strokeRoundedSearch01,
            size: 18,
            color: CkColors.neutral400,
          ),
          suffixIcon: controller.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(
                    HugeIcons.strokeRoundedCancel01,
                    size: 16,
                    color: CkColors.neutral400,
                  ),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            vertical: AppSpacing.px12,
          ),
        ),
      ),
    );
  }
}

String _invoiceDisplayTitle(Map<String, dynamic> inv) {
  // 1. Show line items if available
  if (_hasLineItems(inv)) return _lineItemsSummary(inv);
  // 2. Show title/description if it's not just the invoice number
  final title = inv['title']?.toString() ?? '';
  if (title.isNotEmpty && !title.startsWith('INV-') && !title.startsWith('#INV-')) return title;
  // 3. Fallback
  final clientName = inv['client_name']?.toString() ?? '';
  if (clientName.isNotEmpty && clientName != 'Cliente') return 'Factura — $clientName';
  return 'Factura';
}

bool _hasLineItems(Map<String, dynamic> inv) {
  final items = inv['line_items'];
  return items is List && items.isNotEmpty;
}

String _lineItemsSummary(Map<String, dynamic> inv) {
  final items = inv['line_items'] as List?;
  if (items == null || items.isEmpty) return '';
  final names = items
      .map((i) => i['description']?.toString() ?? i['title']?.toString() ?? i['name']?.toString() ?? '')
      .where((n) => n.isNotEmpty)
      .toList();
  if (names.isEmpty) return '${items.length} item${items.length > 1 ? 's' : ''}';
  return names.join(', ');
}



// ─── Speed Dial FAB ───────────────────────────────────────────────────────────

class _SpeedDial extends StatelessWidget {
  final bool isOpen;
  final bool isDark;
  final VoidCallback onToggle;
  final VoidCallback onNewInvoice;
  final VoidCallback onNewQuote;
  final VoidCallback? onScanInvoice;

  const _SpeedDial({
    required this.isOpen,
    required this.isDark,
    required this.onToggle,
    required this.onNewInvoice,
    required this.onNewQuote,
    this.onScanInvoice,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Options
        AnimatedOpacity(
          opacity: isOpen ? 1.0 : 0.0,
          duration: AppDurations.normal,
          child: AnimatedSlide(
            offset: isOpen ? Offset.zero : const Offset(0, 0.2),
            duration: AppDurations.normal,
            curve: AppCurves.entrance,
            child: IgnorePointer(
              ignoring: !isOpen,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _DialOption(
                    label: 'Leer factura de proveedor',
                    icon: HugeIcons.strokeRoundedTask01,
                    color: CkColors.warning500,
                    isDark: isDark,
                    enabled: onScanInvoice != null,
                    onTap: onScanInvoice ?? () {},
                  ),
                  const SizedBox(height: AppSpacing.px8),
                  _DialOption(
                    label: 'Nueva cotización',
                    icon: HugeIcons.strokeRoundedCalculator,
                    color: CkColors.info500,
                    isDark: isDark,
                    enabled: true,
                    onTap: onNewQuote,
                  ),
                  const SizedBox(height: AppSpacing.px8),
                  _DialOption(
                    label: 'Nueva factura',
                    icon: HugeIcons.strokeRoundedReceiptDollar,
                    color: CkColors.secondary600,
                    isDark: isDark,
                    enabled: true,
                    onTap: onNewInvoice,
                  ),
                  const SizedBox(height: AppSpacing.px12),
                ],
              ),
            ),
          ),
        ),

        // Main FAB
        GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            onToggle();
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.full),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: AnimatedContainer(
                duration: AppDurations.normal,
                curve: AppCurves.standard,
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isOpen
                        ? [CkColors.secondary800, CkColors.secondary900]
                        : [CkColors.secondary600, CkColors.secondary900],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                  border: Border.all(
                    color: CkColors.neutral0.withValues(alpha: 0.18),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: CkColors.secondary600.withValues(alpha: 0.45),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: AnimatedRotation(
                  turns: isOpen ? 0.125 : 0,
                  duration: AppDurations.normal,
                  child: const Icon(
                    HugeIcons.strokeRoundedAdd01,
                    color: CkColors.neutral0,
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DialOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool isDark;
  final bool enabled;
  final VoidCallback onTap;

  const _DialOption({
    required this.label,
    required this.icon,
    required this.color,
    required this.isDark,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Label chip
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.full),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.px14,
                  vertical: AppSpacing.px8,
                ),
                decoration: BoxDecoration(
                  color: isDark ? CkBnk.bnk1.withValues(alpha: 0.92)
                      : CkColors.neutral0.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                  border: Border.all(
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.08)
                        : CkColors.neutral1000.withValues(alpha: 0.06),
                  ),
                  boxShadow: AppShadows.sm(
                    CkColors.black12,
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textSm,
                    fontWeight: AppTypography.semibold,
                    color: enabled
                        ? (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                        : CkColors.neutral400,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.px10),

          // Icon button
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.full),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: enabled
                      ? color.withValues(alpha: 0.90)
                      : CkColors.neutral500.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                  border: Border.all(
                    color: CkColors.neutral0.withValues(alpha: 0.2),
                  ),
                  boxShadow: enabled
                      ? [
                          BoxShadow(
                            color: color.withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Icon(icon, color: CkColors.neutral0, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
