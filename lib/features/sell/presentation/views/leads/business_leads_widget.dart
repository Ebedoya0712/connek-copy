import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import '../sales/business_proposal_details_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/pages/lead_details_page.dart';
import 'create_lead_wizard.dart';
import 'widgets/lead_pipeline_timeline.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessLeadsWidget extends ConsumerStatefulWidget {
  const BusinessLeadsWidget({super.key});

  @override
  ConsumerState<BusinessLeadsWidget> createState() =>
      _BusinessLeadsWidgetState();
}

class _BusinessLeadsWidgetState extends ConsumerState<BusinessLeadsWidget> {
  String _selectedFilter = 'all'; // all | rejected
  String _sortOrder = 'newest'; // newest | oldest | budget
  String _query = '';
  int _page = 0;
  static const int _pageSize = 8;

  // ── Status helpers ────────────────────────────────────────────────────────

  String _canonicalStatus(String s) {
    switch (s.toLowerCase()) {
      case 'pending':
        return 'pending';
      case 'completed':
      case 'converted':
        return 'converted';
      case 'cancelled':
      case 'declined':
        return 'rejected';
      case 'waitlist':
        return 'waitlist';
      default:
        return 'pending';
    }
  }

  List<Lead> _applyFilters(List<Lead> leads) {
    var list = _selectedFilter == 'rejected'
        ? leads.where((l) => _canonicalStatus(l.status) == 'rejected').toList()
        : leads.where((l) => _canonicalStatus(l.status) != 'rejected').toList();

    if (_query.trim().isNotEmpty) {
      final q = _query.trim().toLowerCase();
      list = list.where((l) {
        // Searchable fields: name, description, phone, status
        final parts = [
          l.clientFirstName,
          l.clientLastName,
          l.requestDescription,
          l.clientPhone ?? '',
          l.status,
        ].where((s) => s.isNotEmpty).join(' ').toLowerCase();
        return parts.contains(q);
      }).toList();
    }

    switch (_sortOrder) {
      case 'oldest':
        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        break;
      case 'budget':
        list.sort(
          (a, b) =>
              (b.requestBudgetMax ?? 0).compareTo(a.requestBudgetMax ?? 0),
        );
        break;
      default:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return list;
  }

  // ── Save lead as client ──────────────────────────────────────────────────

  bool _isAlreadyClient(int clientId, List<Map<String, dynamic>> clients) {
    for (final c in clients) {
      // Client may be a flat map (client_id at top level) or nested
      final id = c['client_id'] ?? c['id'] ?? c['client']?['id'];
      if (id != null && id.toString() == clientId.toString()) return true;
    }
    return false;
  }

  Future<void> _saveLeadAsClient(Lead lead) async {
    final t = ref.read(translationProvider).value ?? {};
    final businessData = ref.read(businessProvider).value;
    final businessId = businessData?.businessProfile?['id'];
    if (businessId == null) return;

    final result = await ref.read(businessRepositoryProvider).createBusinessClient({
      'business_id': businessId,
      'client_id': lead.clientId,
      'first_name': lead.clientFirstName,
      'last_name': lead.clientLastName,
      'phone': lead.clientPhone ?? '',
      'source': 'lead',
    });

    if (!mounted) return;
    if (result != null) {
      ref.invalidate(businessProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${lead.clientFirstName} ${t['add_as_client'] ?? 'saved as client'}',
          ),
          backgroundColor: CkColors.success500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t['error_saving_client'] ?? 'Error saving client')),
      );
    }
  }

  // ── Create lead ───────────────────────────────────────────────────────────

  /// New wizard (3 steps). Replaces the old AlertDialog form.
  Future<void> _openCreateWizard() async {
    final result = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => const CreateLeadWizard(),
        fullscreenDialog: true,
      ),
    );
    if (result != null && mounted) {
      ref.invalidate(businessProvider);
    }
  }

  Future<void> _showCreateLeadDialog() async {
    final t = ref.read(translationProvider).value ?? {};
    final firstNameCtrl = TextEditingController();
    final lastNameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              t['new_lead'] ?? 'New Lead',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold),
            ),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: firstNameCtrl,
                      decoration: InputDecoration(labelText: '${t['first_name'] ?? 'First Name'} *'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? (t['required'] ?? 'Required') : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: lastNameCtrl,
                      decoration: InputDecoration(labelText: t['last_name'] ?? 'Last Name'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: emailCtrl,
                      decoration: InputDecoration(labelText: t['email'] ?? 'Email'),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: phoneCtrl,
                      decoration: InputDecoration(labelText: t['phone'] ?? 'Phone'),
                      keyboardType: TextInputType.phone,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: Text(t['cancel'] ?? 'Cancel'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setDialogState(() => saving = true);
                        final businessId = ref
                            .read(businessProvider)
                            .value
                            ?.businessProfile?['id'];
                        if (businessId == null) {
                          setDialogState(() => saving = false);
                          return;
                        }
                        final result = await ref
                            .read(businessProvider.notifier)
                            .createLead({
                              'first_name': firstNameCtrl.text.trim(),
                              'last_name': lastNameCtrl.text.trim(),
                              'email': emailCtrl.text.trim(),
                              'phone': phoneCtrl.text.trim(),
                              'business_id': businessId,
                            });
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          if (result != null) {
                            ref.invalidate(businessProvider);
                            if (mounted) {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(content: Text(t['lead_created'] ?? 'Lead created.')),
                              );
                            }
                          } else {
                            if (mounted) {
                              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                                SnackBar(
                                  content: Text(t['error_saving_lead'] ?? 'Error saving lead'),
                                ),
                              );
                            }
                          }
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(t['save'] ?? 'Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, bool isDark) {
    final isSelected = _selectedFilter == value;
    return GestureDetector(
      onTap: () => setState(() {
        _selectedFilter = value;
        _page = 0;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: isSelected
              ? const LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700],
                )
              : null,
          color: isSelected
              ? null
              : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.07)
                    : CkColors.neutral1000.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? Colors.transparent
                : (isDark
                      ? CkColors.neutral0.withValues(alpha: 0.1)
                      : CkColors.neutral1000.withValues(alpha: 0.08)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: isSelected
                ? CkColors.neutral0
                : (isDark ? CkColors.white70 : CkColors.black87),
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final businessDataAsync = ref.watch(businessProvider);
    final t = ref.watch(translationProvider).value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: businessDataAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (data) {
          final allLeads = data.recentLeads;
          final filtered = _applyFilters(allLeads);
          final businessClients = data.clients.cast<Map<String, dynamic>>();

          // ── Build quote lookup by lead_id ────────────────────────────────
          final allQuotes = data.quotes.cast<Map<String, dynamic>>();
          final quotesByLeadId = <int, List<Map<String, dynamic>>>{};
          for (final q in allQuotes) {
            final leadId = q['lead_id'] as int?;
            if (leadId != null) {
              quotesByLeadId.putIfAbsent(leadId, () => []).add(q);
            }
          }
          // Leads that have at least one non-rejected quote
          final activeQuoteByLeadId = <int, Map<String, dynamic>>{};
          for (final entry in quotesByLeadId.entries) {
            final active = entry.value.where((q) {
              final s = (q['status'] ?? 'pending').toString().toLowerCase();
              return s != 'declined' && s != 'rejected';
            });
            if (active.isNotEmpty) activeQuoteByLeadId[entry.key] = active.first;
          }

          // Unified pagination — sin separar "con proposal" de "sin
          // proposal" en secciones. Cada card usa badge `PROPOSAL`
          // para diferenciarse visualmente.
          final totalPages =
              (filtered.length / _pageSize).ceil().clamp(1, 999);
          final currentPage =
              _page.clamp(0, (totalPages - 1).clamp(0, 998));
          final start = currentPage * _pageSize;
          final end = (start + _pageSize).clamp(0, filtered.length);
          final pagedLeads = filtered.sublist(start, end);

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  children: [
                    EmptySpace(),
                    // ── Page header ──────────────────────────────────────────
                    _PageHeader(
                      isDark: isDark,
                      t: t,
                      onAdd: _openCreateWizard,
                    ),

                    // ── Filter chips ──────────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          _buildFilterChip(t['filter_all'] ?? 'All', 'all', isDark),
                          const SizedBox(width: 8),
                          _buildFilterChip(t['filter_rejected'] ?? 'Rejected', 'rejected', isDark),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ── Search + sort ────────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          Expanded(
                            child: _SearchBar(
                              isDark: isDark,
                              hint: t['search_leads'] ?? 'Buscar por nombre, descripción, teléfono…',
                              onChanged: (v) => setState(() {
                                _query = v;
                                _page = 0;
                              }),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _SortButton(
                            sortOrder: _sortOrder,
                            isDark: isDark,
                            onChanged: (s) => setState(() => _sortOrder = s),
                            t: t,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ── Result count ─────────────────────────────────────────
                    if (_query.isNotEmpty || _selectedFilter != 'all')
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                        child: Text(
                          '${filtered.length} resultado${filtered.length == 1 ? '' : 's'}',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            color: CkColors.neutral500,
                          ),
                        ),
                      ),

                    // ── Leads list (unificada — badges diferencian
                    //   new/registered/proposal en vez de secciones) ─
                    if (filtered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                        child: DsEmptyState.withIcon(
                          icon: HugeIcons.strokeRoundedUserSearch01,
                          text: (_selectedFilter != 'all' || _query.isNotEmpty)
                              ? (t['no_results'] ?? 'No results')
                              : (t['no_leads_yet'] ?? 'No leads yet'),
                          hint: (_selectedFilter != 'all' || _query.isNotEmpty)
                              ? (t['try_another_filter'] ??
                                  'Try another filter or search.')
                              : (t['leads_will_appear_here'] ??
                                  'Leads from potential clients will appear here.'),
                        ),
                      )
                    else
                      ...pagedLeads.map((lead) {
                        final service = data.services
                            .cast<Map<String, dynamic>>()
                            .where((s) => s['id'] == lead.serviceId)
                            .firstOrNull;
                        final activeQuote = activeQuoteByLeadId[lead.id];
                        final isClient = _isAlreadyClient(
                            lead.clientId, businessClients);
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                          child: ExpandableContactCard(
                            name: '${lead.clientFirstName} ${lead.clientLastName}'
                                .trim(),
                            role: lead.requestDescription.isEmpty
                                ? null
                                : lead.requestDescription,
                            avatarUrl: lead.clientImageUrl,
                            badges: [
                              ContactBadge.lead(),
                              if (!lead.seen) ContactBadge.newLead(),
                              if (isClient) ContactBadge.registered(),
                              if (activeQuote != null)
                                ContactBadge.proposalSent(),
                            ],
                            actions: [
                              ExpandableContactAction(
                                icon: HugeIcons.strokeRoundedFile01,
                                label: t['view_details'] ?? 'Ver detalles',
                                primary: true,
                                onTap: () => showAppBottomSheet(
                                  context: context,
                                  child: LeadDetailsPage(
                                    lead: lead,
                                    service: service,
                                    inSheet: true,
                                  ),
                                ),
                              ),
                              if (activeQuote != null)
                                ExpandableContactAction(
                                  icon: HugeIcons.strokeRoundedInvoice01,
                                  label: t['view_proposal'] ??
                                      'Ver propuesta',
                                  onTap: () => showAppBottomSheet(
                                    context: context,
                                    child: BusinessProposalDetailsSheet(
                                      quote: activeQuote,
                                    ),
                                  ),
                                ),
                              if (!isClient)
                                ExpandableContactAction(
                                  icon: HugeIcons.strokeRoundedUserAdd01,
                                  label: t['save_as_client'] ??
                                      'Guardar como cliente',
                                  onTap: () => _saveLeadAsClient(lead),
                                ),
                            ],
                          ),
                        );
                      }),

                    // ── Paginador ──────────────────────────────────────
                    if (totalPages > 1) ...[
                      const SizedBox(height: 6),
                      _LeadPager(
                        currentPage: currentPage,
                        totalPages: totalPages,
                        isDark: isDark,
                        onChange: (p) => setState(() => _page = p),
                      ),
                      const SizedBox(height: 10),
                    ],

                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─── PAGE HEADER ─────────────────────────────────────────────────────────────

class _PageHeader extends StatelessWidget {
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback onAdd;

  const _PageHeader({
    required this.isDark,
    required this.t,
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
                HeaderText(t['leads_title'] ?? 'Leads'),
                const SizedBox(height: 3),
                Text(
                  t['leads_subtitle'] ??
                      'Gestiona tus solicitudes de clientes.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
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
            label: t['add_lead'] ?? 'Agregar',
            onTap: onAdd,
          ),
        ],
      ),
    );
  }
}


// ─── SEARCH BAR ──────────────────────────────────────────────────────────────

class _SearchBar extends StatelessWidget {
  final bool isDark;
  final String hint;
  final ValueChanged<String> onChanged;

  const _SearchBar({
    required this.isDark,
    required this.hint,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.06)
            : CkColors.neutral1000.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.07),
        ),
      ),
      child: TextField(
        onChanged: onChanged,
        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.neutral500),
          prefixIcon: Icon(
            HugeIcons.strokeRoundedSearch01,
            size: 18,
            color: CkColors.neutral500,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
        ),
      ),
    );
  }
}

// ─── SORT BUTTON ─────────────────────────────────────────────────────────────

class _SortButton extends StatelessWidget {
  final String sortOrder;
  final bool isDark;
  final ValueChanged<String> onChanged;
  final Map<String, dynamic> t;

  const _SortButton({
    required this.sortOrder,
    required this.isDark,
    required this.onChanged,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    final orders = [
      ('newest', HugeIcons.strokeRoundedArrowDown01, t['recent'] ?? 'Recent'),
      ('oldest', HugeIcons.strokeRoundedArrowUp01, t['oldest'] ?? 'Oldest'),
      ('budget', HugeIcons.strokeRoundedMoney01, t['budget'] ?? 'Budget'),
    ];

    void cycle() {
      final idx = orders.indexWhere((o) => o.$1 == sortOrder);
      final next = orders[(idx + 1) % orders.length];
      onChanged(next.$1);
    }

    final current = orders.firstWhere(
      (o) => o.$1 == sortOrder,
      orElse: () => orders.first,
    );

    return GestureDetector(
      onTap: cycle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.07)
              : CkColors.neutral1000.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.09)
                : CkColors.neutral1000.withValues(alpha: 0.07),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(current.$2, size: 14, color: CkColors.primary500),
            const SizedBox(width: 5),
            Text(
              current.$3,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.white70 : CkColors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── LEAD CARD ───────────────────────────────────────────────────────────────

class _LeadCard extends StatelessWidget {
  final Lead lead;
  final bool isDark;
  final String canonicalStatus;
  final VoidCallback onTap;
  final VoidCallback? onSaveAsClient;
  final Map<String, dynamic> t;

  const _LeadCard({
    required this.lead,
    required this.isDark,
    required this.canonicalStatus,
    required this.onTap,
    required this.t,
    this.onSaveAsClient,
  });

  String get _timeAgo {
    final diff = DateTime.now().difference(lead.createdAt);
    if (diff.inDays > 0) return '${diff.inDays}d';
    if (diff.inHours > 0) return '${diff.inHours}h';
    return '${diff.inMinutes}m';
  }

  String get _name => '${lead.clientFirstName} ${lead.clientLastName}'.trim();

  String get _initials {
    final f = lead.clientFirstName.isNotEmpty ? lead.clientFirstName[0] : '';
    final l = lead.clientLastName.isNotEmpty ? lead.clientLastName[0] : '';
    return '$f$l'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final budget = (lead.requestBudgetMax ?? 0) / 100.0;
    final hasBudget = budget > 0;

    return GestureDetector(
      onTap: onTap,
      // Nested-card look del Figma: outer neutral-50 con 2px padding +
      // inner white card. Da una sensacion mas pulida y matchea el
      // mockup de la page Leads.
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.04)
              : CkColors.neutral50,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.07)
                  : CkColors.neutral1000.withValues(alpha: 0.04),
            ),
          ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Top row: avatar + name + time ──────────────────────
              Row(
                children: [
                  _Avatar(
                    imageUrl: lead.clientImageUrl,
                    initials: _initials,
                    isDark: isDark,
                    entityId: lead.clientId,
                    isBusiness: lead.isOboBusiness,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _name.isEmpty ? (t['client'] ?? 'Client') : _name,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? CkColors.neutral0
                            : CkColors.neutral800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!lead.seen)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: CkColors.primary500,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: CkColors.primary500.withValues(alpha: 0.5),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _timeAgo,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          color: CkColors.neutral500,
                        ),
                      ),
                      if (hasBudget) ...[
                        const SizedBox(height: 3),
                        ShaderMask(
                          shaderCallback: (bounds) =>
                              const LinearGradient(
                                colors: [CkColors.primary500, CkColors.primary700],
                              ).createShader(bounds),
                          child: Text(
                            '\$${budget.toStringAsFixed(0)}',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: CkColors.neutral0,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),

              // ── Description ─────────────────────────────────────────
              if (lead.requestDescription.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  lead.requestDescription,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: isDark ? CkColors.white60 : CkColors.black54,
                    height: 1.4,
                  ),
                ),
              ],

              // ── Pipeline timeline (compact) ─────────────────────────
              const SizedBox(height: 10),
              LeadPipelineTimeline(lead: lead, compact: true),

              // ── Save as client button ───────────────────────────────
              if (onSaveAsClient != null) ...[
                const SizedBox(height: 10),
                Divider(
                  height: 1,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: onSaveAsClient,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedUserAdd01,
                        size: 14,
                        color: CkColors.primary500,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        t['save_as_client'] ?? 'Save as Client',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: CkColors.primary500,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                const SizedBox(height: 10),
                Divider(
                  height: 1,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedCheckmarkCircle01,
                      size: 14,
                      color: CkColors.success500,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      t['already_client'] ?? 'Already a Client',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: CkColors.success500,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        ),
      ),
    );
  }
}

// ─── AVATAR ──────────────────────────────────────────────────────────────────

class _Avatar extends StatelessWidget {
  final String? imageUrl;
  final String initials;
  final bool isDark;
  final int? entityId;
  final bool isBusiness;

  const _Avatar({
    required this.imageUrl,
    required this.initials,
    required this.isDark,
    this.entityId,
    this.isBusiness = false,
  });

  String _resolveUrl(String raw) {
    if (raw.startsWith('http')) return raw;
    final bucket = isBusiness ? 'business' : 'client';
    final idSegment = entityId != null ? '$entityId/' : '';
    return 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/$bucket/$idSegment$raw';
  }

  @override
  Widget build(BuildContext context) {
    final hasImg = imageUrl != null && imageUrl!.isNotEmpty;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: !hasImg
            ? const LinearGradient(
                colors: [CkColors.primary500, CkColors.primary700],
              )
            : null,
        color: hasImg
            ? (isDark ? CkBnk.bnk1 : CkColors.neutral100)
            : null,
      ),
      child: hasImg
          ? ClipOval(
              child: CachedNetworkImage(
                imageUrl: _resolveUrl(imageUrl!),
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => Center(
                  child: Text(
                    initials,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: CkColors.neutral0,
                    ),
                  ),
                ),
              ),
            )
          : Center(
              child: Text(
                initials,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: CkColors.neutral0,
                ),
              ),
            ),
    );
  }
}


// ─── PROPOSAL BAR (shown below lead card) ────────────────────────────────────

class _ProposalBar extends StatelessWidget {
  final Map<String, dynamic> quote;
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback onTap;

  const _ProposalBar({
    required this.quote,
    required this.isDark,
    required this.t,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final amountCents = quote['amountCents'] ?? quote['amount_cents'] ?? 0;
    final amount = '\$${(amountCents / 100).toStringAsFixed(2)}';
    final status = (quote['status'] ?? 'pending').toString().toLowerCase();
    final description =
        (quote['description'] ?? t['proposal_no_desc'] ?? 'Service Proposal')
            as String;

    final isAccepted = status == 'accepted' || status == 'paid';
    final isRejected = status == 'declined' || status == 'rejected';

    // Hide rejected proposals entirely
    if (isRejected) return const SizedBox.shrink();

    final statusColor = isAccepted
        ? CkColors.success600
        : CkColors.neutral500;
    final statusLabel = isAccepted
        ? (t['proposal_status_accepted'] ?? 'Accepted')
        : (t['proposal_status_sent'] ?? 'Sent');

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.primary500.withValues(alpha: 0.08)
              : CkColors.primary500.withValues(alpha: 0.04),
          borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          ),
          border: Border.all(
            color: CkColors.primary500.withValues(alpha: isDark ? 0.2 : 0.12),
          ),
        ),
        child: Row(
          children: [
            // Offer icon
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: CkColors.primary500.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                HugeIcons.strokeRoundedTag01,
                size: 14,
                color: CkColors.primary500,
              ),
            ),
            const SizedBox(width: 10),

            // Description (truncated)
            Expanded(
              child: Text(
                description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: isDark ? CkColors.white70 : CkColors.black87,
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Status pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Amount
            Text(
              amount,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: CkColors.primary500,
              ),
            ),
            const SizedBox(width: 4),

            // Chevron
            Icon(
              HugeIcons.strokeRoundedArrowRight01,
              size: 16,
              color: CkColors.neutral400,
            ),
          ],
        ),
      ),
    );
  }
}


// ─── PAGER ──────────────────────────────────────────────────────────────────

class _LeadPager extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final bool isDark;
  final ValueChanged<int> onChange;

  const _LeadPager({
    required this.currentPage,
    required this.totalPages,
    required this.isDark,
    required this.onChange,
  });

  @override
  Widget build(BuildContext context) {
    final pages = _visiblePages(currentPage, totalPages);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _navBtn(icon: HugeIcons.strokeRoundedArrowLeft01,
            enabled: currentPage > 0,
            onTap: () => onChange(currentPage - 1)),
        const SizedBox(width: 4),
        for (final p in pages) ...[
          if (p == -1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text("…",
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral500, fontSize: 13)),
            )
          else
            _numBtn(page: p, active: p == currentPage, onTap: () => onChange(p)),
          const SizedBox(width: 4),
        ],
        const SizedBox(width: 4),
        _navBtn(icon: HugeIcons.strokeRoundedArrowRight01,
            enabled: currentPage < totalPages - 1,
            onTap: () => onChange(currentPage + 1)),
      ],
    );
  }

  List<int> _visiblePages(int current, int total) {
    if (total <= 5) return List.generate(total, (i) => i);
    final pages = <int>{0, total - 1, current};
    if (current - 1 >= 0) pages.add(current - 1);
    if (current + 1 < total) pages.add(current + 1);
    final sorted = pages.toList()..sort();
    final withGaps = <int>[];
    for (int i = 0; i < sorted.length; i++) {
      withGaps.add(sorted[i]);
      if (i < sorted.length - 1 && sorted[i + 1] - sorted[i] > 1) {
        withGaps.add(-1);
      }
    }
    return withGaps;
  }

  Widget _navBtn({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Opacity(
      opacity: enabled ? 1 : 0.35,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 34, height: 34,
          decoration: BoxDecoration(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.05)
                : CkColors.neutral1000.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.08)
                  : CkColors.neutral1000.withValues(alpha: 0.05),
            ),
          ),
          child: Icon(icon, size: 14,
              color: isDark ? CkColors.white70 : CkColors.black87),
        ),
      ),
    );
  }

  Widget _numBtn({
    required int page,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 34),
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: active
              ? CkColors.primary500
              : (isDark
                  ? CkColors.neutral0.withValues(alpha: 0.05)
                  : CkColors.neutral1000.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? CkColors.primary500
                : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.08)
                    : CkColors.neutral1000.withValues(alpha: 0.05)),
          ),
        ),
        alignment: Alignment.center,
        child: Text("${page + 1}",
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 12, fontWeight: FontWeight.w700,
            color: active ? CkColors.neutral0 : (isDark ? CkColors.white70 : CkColors.black87),
          ),
        ),
      ),
    );
  }
}
