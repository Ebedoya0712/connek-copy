import 'package:connek_frontend/core/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../../providers/business_provider.dart';
import '../../../../../core/theme/locale_provider.dart';
import '../../../../leads/models/lead_model.dart';
import 'client_detail_page.dart';
import 'create_client_wizard.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessClientsWidget extends ConsumerStatefulWidget {
  const BusinessClientsWidget({super.key});

  // Business header: status-bar-safe-area is added at runtime.
  // 180 total header height − avg status bar ≈ 134 of visible chrome.
  // 96 = floating-header-content(120) + breathing(16) - layout-contentTopInset(40)
  static const double _headerContentHeight = 96.0;

  @override
  ConsumerState<BusinessClientsWidget> createState() =>
      _BusinessClientsWidgetState();
}

class _BusinessClientsWidgetState
    extends ConsumerState<BusinessClientsWidget> {
  String _query = '';
  int _page = 0;
  static const int _pageSize = 8;
  final Set<int> _addingLeadIds = {};
  // Track leads already added this session so they disappear immediately
  final Set<int> _addedLeadClientIds = {};

  bool _matchesQuery(Map<String, dynamic> c, String q) {
    if (q.isEmpty) return true;
    // Search across: name, email, phone, company, city, country, tags
    final haystack = [
      c['first_name'], c['last_name'],
      c['name'], c['full_name'],
      c['email'], c['phone'],
      c['company'], c['organization'],
      c['city'], c['country'],
      c['tags'], c['notes'], c['greg_summary'],
    ]
        .where((e) => e != null && e.toString().trim().isNotEmpty)
        .map((e) => e.toString().toLowerCase())
        .join(' ');
    return haystack.contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final businessData = ref.watch(businessProvider).value;
    final t = ref.watch(translationProvider).value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (businessData == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final allClients = businessData.clients;
    final normQuery = _query.trim().toLowerCase();
    final clients = normQuery.isEmpty
        ? allClients
        : allClients.where((c) => _matchesQuery(c, normQuery)).toList();

    // ── Paginación ────────────────────────────────────────
    final totalPages = (clients.length / _pageSize).ceil().clamp(1, 999);
    final currentPage = _page.clamp(0, (totalPages - 1).clamp(0, 998));
    final start = currentPage * _pageSize;
    final end = (start + _pageSize).clamp(0, clients.length);
    final pageClients = clients.sublist(start, end);

    // Leads whose clientId is NOT already a client
    final clientIds = allClients.map((c) => c['id'] as int? ?? c['client_id'] as int? ?? -1).toSet();
    final suggestedLeads = businessData.recentLeads
        .where((l) => l.clientId > 0
            && !clientIds.contains(l.clientId)
            && !_addedLeadClientIds.contains(l.clientId))
        .toList();

    return Column(
      children: [
        EmptySpace(),
        // ── Header ────────────────────────────────────────────────
        _Header(
          count: allClients.length,
          isDark: isDark,
          t: t,
          onAdd: () => Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute(
              builder: (_) => const CreateClientWizard(),
              fullscreenDialog: true,
            ),
          ),
          onShare: () => _shareRegistrationLink(businessData),
        ),

        // ── Search bar ────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: _SearchBar(
            isDark: isDark,
            hint: t['search_clients'] ?? 'Buscar por nombre, email, teléfono, empresa…',
            onChanged: (v) => setState(() {
              _query = v;
              _page = 0; // reset to first page on new search
            }),
          ),
        ),

        // ── List ──────────────────────────────────────────────────
        Expanded(
          child: allClients.isEmpty && suggestedLeads.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: DsEmptyState.withIcon(
                      icon: HugeIcons.strokeRoundedUserGroup,
                      text: t['no_active_clients'] ?? 'Aún no tienes clientes',
                      hint: t['clients_empty_hint'] ??
                          t['clients_will_appear'] ??
                          'Clients will appear here when they make contact.',
                    ),
                  ),
                )
              : clients.isEmpty && suggestedLeads.isEmpty
                  ? Center(
                      child: Text(
                        t['no_results'] ?? 'Sin resultados',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: CkColors.neutral500,
                          fontSize: 14,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      children: [
                        // ── Suggested leads section ────────────────
                        if (suggestedLeads.isNotEmpty && _query.trim().isEmpty) ...[
                          _SectionHeader(
                            icon: HugeIcons.strokeRoundedUserAdd01,
                            label: t['suggested_from_leads'] ?? 'Suggested from Leads',
                            color: CkColors.secondary500,
                            isDark: isDark,
                          ),
                          const SizedBox(height: 10),
                          ...suggestedLeads.map((lead) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _SuggestedLeadCard(
                              lead: lead,
                              isDark: isDark,
                              isAdding: _addingLeadIds.contains(lead.clientId),
                              onAdd: () => _addLeadAsClient(lead, businessData),
                              t: t,
                            ),
                          )),
                          const SizedBox(height: 16),
                          if (allClients.isNotEmpty)
                            _SectionHeader(
                              icon: HugeIcons.strokeRoundedUserGroup,
                              label: t['clients'] ?? 'Clients',
                              color: CkColors.primary500,
                              isDark: isDark,
                            ),
                          const SizedBox(height: 10),
                        ],

                        // ── Clients list (paginada) — ExpandableContactCard
                        //   con badges (REGISTERED / VIP) + dropdown
                        //   de acciones contextuales en tap. ───────
                        ...pageClients.map((c) {
                          final firstName =
                              (c['first_name'] ?? '').toString();
                          final lastName =
                              (c['last_name'] ?? '').toString();
                          final fullName = '$firstName $lastName'.trim();
                          final displayName = fullName.isNotEmpty
                              ? fullName
                              : (c['name']?.toString() ??
                                      c['full_name']?.toString() ??
                                      'Client')
                                  .trim();
                          final role = (c['company'] ??
                                  c['organization'] ??
                                  c['email'] ??
                                  c['phone'] ??
                                  '')
                              .toString();
                          final avatarUrl = (c['profile_url'] ??
                                  c['avatar_url'] ??
                                  c['image_url'] ??
                                  c['photo_url'] ??
                                  c['avatar'] ??
                                  c['image'])
                              ?.toString();
                          final isRegistered =
                              (c['user_id']?.toString() ?? '').isNotEmpty;
                          final phone =
                              (c['phone']?.toString() ?? '').trim();
                          final email =
                              (c['email']?.toString() ?? '').trim();
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ExpandableContactCard(
                              name: displayName,
                              role: role.isEmpty ? null : role,
                              avatarUrl: avatarUrl,
                              badges: [
                                ContactBadge.client(),
                                if (isRegistered) ContactBadge.registered(),
                              ],
                              actions: [
                                ExpandableContactAction(
                                  icon: HugeIcons.strokeRoundedFile01,
                                  label: t['view_details'] ??
                                      'Ver detalles',
                                  primary: true,
                                  onTap: () => Navigator.of(context,
                                          rootNavigator: true)
                                      .push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ClientDetailPage(client: c),
                                    ),
                                  ),
                                ),
                                if (phone.isNotEmpty)
                                  ExpandableContactAction(
                                    icon: HugeIcons.strokeRoundedCall,
                                    label: '$phone',
                                    onTap: () {},
                                  ),
                                if (email.isNotEmpty)
                                  ExpandableContactAction(
                                    icon: HugeIcons.strokeRoundedMail01,
                                    label: email,
                                    onTap: () {},
                                  ),
                              ],
                            ),
                          );
                        }),

                        // ── Paginador (solo si >1 página) ──────────
                        if (totalPages > 1) ...[
                          const SizedBox(height: 6),
                          _Pager(
                            currentPage: currentPage,
                            totalPages: totalPages,
                            isDark: isDark,
                            onChange: (p) => setState(() => _page = p),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
        ),
      ],
    );
  }

  Future<void> _shareRegistrationLink(BusinessDashboardData businessData) async {
    final rawId = businessData.businessProfile?['id'];
    final businessId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
    if (businessId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se encontró el negocio', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13)),
          backgroundColor: CkColors.error500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }

    final repo = ref.read(businessRepositoryProvider);
    final url = await repo.generateClientShareLink(businessId);

    if (!mounted) return;
    if (url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error generando el link', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13)),
          backgroundColor: CkColors.error500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }

    final bizName = businessData.businessProfile?['name']?.toString() ?? 'Connek';
    await SharePlus.instance.share(
      ShareParams(
        text: 'Regístrate como contacto de $bizName:\n$url',
        subject: 'Únete a $bizName en Connek',
      ),
    );
  }

  Future<void> _addLeadAsClient(Lead lead, BusinessDashboardData businessData) async {
    final t = ref.read(translationProvider).value ?? {};
    final businessId = businessData.businessProfile?['id'] as int?;
    if (businessId == null) return;
    if (_addingLeadIds.contains(lead.clientId)) return;

    setState(() => _addingLeadIds.add(lead.clientId));

    try {
      final repo = ref.read(businessRepositoryProvider);
      final result = await repo.createBusinessClient({
        'business_id': businessId,
        'client_id': lead.clientId,
        'first_name': lead.clientFirstName,
        'last_name': lead.clientLastName,
        'phone': lead.clientPhone ?? '',
        'source': 'lead',
      });

      if (!mounted) return;

      // Mark as added immediately (before provider refresh) so the card disappears
      setState(() => _addedLeadClientIds.add(lead.clientId));

      // Refresh clients list
      ref.invalidate(businessProvider);

      // Build a client map from lead data + result
      final clientMap = <String, dynamic>{
        'id': result?['id'] ?? lead.clientId,
        'first_name': lead.clientFirstName,
        'last_name': lead.clientLastName,
        'phone': lead.clientPhone ?? '',
        'profile_url': lead.clientImageUrl,
      };

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${lead.clientFirstName} ${lead.clientLastName} agregado como cliente',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13),
            ),
            backgroundColor: CkColors.primary500,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );

        // Navigate to full client profile
        Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(
            builder: (_) => ClientDetailPage(client: clientMap),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${t['error_adding_client'] ?? 'Error adding client'}: $e', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13)),
            backgroundColor: CkColors.error500,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _addingLeadIds.remove(lead.clientId));
    }
  }
}

// ─── SECTION HEADER ──────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool isDark;

  const _SectionHeader({
    required this.icon,
    required this.label,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.white70 : CkColors.neutral700,
          ),
        ),
      ],
    );
  }
}

// ─── SUGGESTED LEAD CARD ─────────────────────────────────────────────────────

class _SuggestedLeadCard extends StatelessWidget {
  final Lead lead;
  final bool isDark;
  final bool isAdding;
  final VoidCallback onAdd;
  final Map<String, dynamic> t;

  const _SuggestedLeadCard({
    required this.lead,
    required this.isDark,
    required this.isAdding,
    required this.onAdd,
    required this.t,
  });

  String get _name => '${lead.clientFirstName} ${lead.clientLastName}'.trim();

  String get _initials {
    final f = lead.clientFirstName.isNotEmpty ? lead.clientFirstName[0].toUpperCase() : '';
    final l = lead.clientLastName.isNotEmpty ? lead.clientLastName[0].toUpperCase() : '';
    return '$f$l';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: CkColors.secondary500.withValues(alpha: isDark ? 0.25 : 0.18),
        ),
        boxShadow: isDark
            ? []
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Avatar
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: lead.clientImageUrl == null
                  ? const LinearGradient(
                      colors: [CkColors.secondary500, CkColors.secondary400],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: lead.clientImageUrl != null
                  ? (isDark ? CkBnk.bnk1 : CkColors.neutral100)
                  : null,
            ),
            child: lead.clientImageUrl != null
                ? ClipOval(
                    child: Image.network(
                      lead.clientImageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Center(
                        child: Text(
                          _initials,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: CkColors.neutral0,
                          ),
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      _initials,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: CkColors.neutral0,
                      ),
                    ),
                  ),
          ),

          const SizedBox(width: 12),

          // Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _name.isEmpty ? (t['no_name'] ?? 'No name') : _name,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                        ),
                      ),
                    ),
                    // Lead badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: CkColors.secondary500.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        t['lead'] ?? 'Lead',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: CkColors.secondary500,
                        ),
                      ),
                    ),
                  ],
                ),
                if (lead.clientPhone != null && lead.clientPhone!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    lead.clientPhone!,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral500),
                  ),
                ],
                if (lead.requestDescription.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    lead.requestDescription,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: isDark ? CkColors.white54 : CkColors.neutral600,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                // Add button
                SizedBox(
                  width: double.infinity,
                  child: GestureDetector(
                    onTap: isAdding ? null : onAdd,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        gradient: isAdding
                            ? null
                            : const LinearGradient(
                                colors: [CkColors.primary500, CkColors.primary700],
                              ),
                        color: isAdding
                            ? (isDark ? CkColors.white12 : CkColors.black12)
                            : null,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (isAdding)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: CkColors.secondary500,
                              ),
                            )
                          else
                            const Icon(
                              HugeIcons.strokeRoundedUserAdd01,
                              size: 14,
                              color: CkColors.neutral0,
                            ),
                          const SizedBox(width: 6),
                          Text(
                            isAdding ? (t['adding'] ?? 'Adding...') : (t['add_as_client'] ?? 'Add as client'),
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isAdding
                                  ? (isDark ? CkColors.white54 : CkColors.black38)
                                  : CkColors.neutral0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── HEADER ──────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  final int count;
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback onAdd;
  final VoidCallback onShare;

  const _Header({
    required this.count,
    required this.isDark,
    required this.t,
    required this.onAdd,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                HeaderText(t['clients_title'] ?? 'Clients'),
                const SizedBox(width: 10),
                if (count > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: CkColors.primary500.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: CkColors.primary500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Share link button
          GestureDetector(
            onTap: onShare,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.07)
                    : CkColors.neutral1000.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? CkColors.white10
                      : CkColors.neutral1000.withValues(alpha: 0.08),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    HugeIcons.strokeRoundedShare01,
                    color: isDark ? CkColors.white70 : CkColors.neutral700,
                    size: 16,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    t['share_link'] ?? 'Compartir',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.white70 : CkColors.neutral700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Add button
          GestureDetector(
            onTap: onAdd,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700],
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: CkColors.primary500.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(HugeIcons.strokeRoundedAdd01, color: CkColors.neutral0, size: 16),
                  const SizedBox(width: 5),
                  Text(
                    t['add_client'] ?? 'Agregar',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: CkColors.neutral0,
                    ),
                  ),
                ],
              ),
            ),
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
      height: 44,
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.06)
            : CkColors.neutral1000.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.07),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
        onChanged: onChanged,
        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 14,
            color: CkColors.neutral500,
          ),
          prefixIcon: Icon(
            HugeIcons.strokeRoundedSearch01,
            size: 18,
            color: CkColors.neutral500,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
        ),
      ),
      ),
    );
  }
}

// ─── CLIENT CARD ─────────────────────────────────────────────────────────────

class _ClientCard extends StatelessWidget {
  final Map<String, dynamic> client;
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback onTap;

  const _ClientCard({
    required this.client,
    required this.isDark,
    required this.t,
    required this.onTap,
  });

  String get _name {
    // Try first_name/last_name (DB columns)
    final first = client['first_name']?.toString() ?? '';
    final last = client['last_name']?.toString() ?? '';
    final fullName = '$first $last'.trim();
    if (fullName.isNotEmpty) return fullName;
    // Fallback: API might return 'name' or 'full_name'
    final name = client['name']?.toString() ?? client['full_name']?.toString() ?? '';
    return name.trim();
  }

  String get _initials {
    final first = (client['first_name'] ?? '').toString();
    final last = (client['last_name'] ?? '').toString();
    final f = first.isNotEmpty ? first[0].toUpperCase() : '';
    final l = last.isNotEmpty ? last[0].toUpperCase() : '';
    return '$f$l';
  }

  String? get _imageUrl {
    for (final key in ['profile_url', 'avatar_url', 'image_url', 'photo_url', 'avatar', 'image']) {
      final v = client[key];
      if (v is String && v.trim().isNotEmpty) return v;
    }
    return null;
  }

  bool get _isRegisteredUser {
    final uid = client['user_id'];
    return uid != null && uid.toString().isNotEmpty;
  }

  String? get _userId {
    final uid = client['user_id']?.toString() ?? '';
    return uid.isNotEmpty ? uid : null;
  }

  String? get _phone {
    final p = client['phone']?.toString() ?? '';
    return p.isNotEmpty ? p : null;
  }

  String? get _email {
    final e = client['email']?.toString() ?? '';
    return e.isNotEmpty ? e : null;
  }

  bool get _hasActions =>
      _isRegisteredUser || _phone != null || _email != null;

  String? get _aiSummary {
    for (final key in ['greg_summary', 'ai_notes', 'ai_summary', 'notes', 'summary']) {
      final v = client[key];
      if (v is String && v.trim().isNotEmpty) return v;
    }
    return null;
  }

  String? get _location {
    final city = client['city']?.toString().trim();
    final country = client['country']?.toString().trim();
    final parts = [
      if (city != null && city.isNotEmpty) city,
      if (country != null && country.isNotEmpty) country,
    ];
    return parts.isEmpty ? null : parts.join(', ');
  }

  String? get _company {
    for (final k in ['company', 'organization']) {
      final v = client[k]?.toString().trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  String? get _source {
    final s = client['source']?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  List<String> get _tags {
    final raw = client['tags'];
    if (raw == null) return const [];
    if (raw is List) {
      return raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    }
    if (raw is String) {
      return raw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    }
    return const [];
  }

  String? get _memberSince {
    final raw = client['created_at']?.toString();
    if (raw == null || raw.isEmpty) return null;
    try {
      final dt = DateTime.parse(raw).toLocal();
      final diff = DateTime.now().difference(dt);
      if (diff.inDays < 1) return 'Hoy';
      if (diff.inDays < 7) return 'Hace ${diff.inDays}d';
      if (diff.inDays < 30) return 'Hace ${(diff.inDays / 7).floor()}sem';
      if (diff.inDays < 365) {
        const months = [
          'ene', 'feb', 'mar', 'abr', 'may', 'jun',
          'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
        ];
        return 'Desde ${months[dt.month - 1]} ${dt.year}';
      }
      return 'Desde ${dt.year}';
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _aiSummary;
    final location = _location;
    final imageUrl = _imageUrl;
    final isUser = _isRegisteredUser;
    final company = _company;
    final source = _source;
    final tags = _tags;
    final memberSince = _memberSince;

    final bodyColor = isDark ? CkColors.neutral400 : CkColors.neutral600;
    final mutedColor = isDark ? CkColors.neutral500 : CkColors.neutral500;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
        decoration: BoxDecoration(
          gradient: isUser
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? [
                          CkColors.primary500.withValues(alpha: 0.07),
                          CkColors.neutral800,
                        ]
                      : [
                          CkColors.primary500.withValues(alpha: 0.04),
                          CkColors.neutral0,
                        ],
                )
              : null,
          color: isUser
              ? null
              : (isDark ? CkBnk.bnk1 : CkColors.neutral0),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isUser
                ? CkColors.primary500.withValues(alpha: isDark ? 0.28 : 0.22)
                : (isDark
                      ? CkColors.neutral0.withValues(alpha: 0.07)
                      : CkColors.neutral1000.withValues(alpha: 0.06)),
          ),
          boxShadow: isDark
              ? []
              : [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.045),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Top row: avatar + name block + arrow ──────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Avatar with registered badge overlay
                Stack(
                  children: [
                    _Avatar(imageUrl: imageUrl, initials: _initials, isDark: isDark),
                    if (isUser)
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: CkColors.primary500,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                              width: 2,
                            ),
                          ),
                          child: const Icon(
                            HugeIcons.strokeRoundedCheckmarkBadge01,
                            size: 10,
                            color: CkColors.neutral0,
                          ),
                        ),
                      ),
                  ],
                ),

                const SizedBox(width: 12),

                // Name + company + location
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Name
                      Text(
                        _name.isEmpty ? (t['no_name'] ?? 'Sin nombre') : _name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral900,
                        ),
                      ),

                      // Company (if present) — subtle, below name
                      if (company != null) ...[
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              HugeIcons.strokeRoundedBuilding03,
                              size: 11,
                              color: bodyColor,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                company,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: bodyColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],

                      // Location + member since (inline, single row)
                      if (location != null || memberSince != null) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (location != null) ...[
                              Icon(
                                HugeIcons.strokeRoundedLocation01,
                                size: 11,
                                color: mutedColor,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  location,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 11,
                                    color: mutedColor,
                                  ),
                                ),
                              ),
                            ],
                            if (location != null && memberSince != null) ...[
                              const SizedBox(width: 6),
                              Container(
                                width: 3,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: mutedColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (memberSince != null)
                              Text(
                                memberSince,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 11,
                                  color: mutedColor,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                // Arrow
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: CkColors.primary500.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedArrowRight01,
                    size: 14,
                    color: CkColors.primary500,
                  ),
                ),
              ],
            ),

            // ── Chips row: User / Source / Tags ─────────────────────────────
            if (isUser || source != null || tags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  if (isUser)
                    _MiniChip(
                      icon: HugeIcons.strokeRoundedUser,
                      label: t['user'] ?? 'Cliente activo',
                      color: CkColors.primary500,
                      isDark: isDark,
                    ),
                  if (source != null)
                    _MiniChip(
                      icon: _sourceIcon(source),
                      label: _sourceLabel(source),
                      color: CkColors.success500,
                      isDark: isDark,
                    ),
                  ...tags.take(3).map((tag) => _MiniChip(
                        icon: HugeIcons.strokeRoundedTag01,
                        label: tag,
                        color: CkColors.warning500,
                        isDark: isDark,
                      )),
                  if (tags.length > 3)
                    _MiniChip(
                      icon: null,
                      label: '+${tags.length - 3}',
                      color: CkColors.neutral500,
                      isDark: isDark,
                    ),
                ],
              ),
            ],

            // ── AI summary ──────────────────────────────────────────────────
            if (summary != null) ...[
              const SizedBox(height: 10),
              _AiSummaryRow(summary: summary, isDark: isDark, t: t),
            ],

            // ── Quick Actions ───────────────────────────────────────────────
            if (_hasActions) ...[
              const SizedBox(height: 12),
              Container(
                height: 1,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.06)
                    : CkColors.neutral1000.withValues(alpha: 0.05),
              ),
              const SizedBox(height: 10),
              _QuickActions(
                userId: _userId,
                phone: _phone,
                email: _email,
                isRegistered: _isRegisteredUser,
                isDark: isDark,
              ),
            ],
          ],
        ),
      ),
    );
  }

  IconData _sourceIcon(String source) {
    switch (source.toLowerCase()) {
      case 'lead':
        return HugeIcons.strokeRoundedUserAdd01;
      case 'referral':
      case 'referido':
        return HugeIcons.strokeRoundedUserGroup;
      case 'google':
        return HugeIcons.strokeRoundedGlobe;
      case 'instagram':
      case 'facebook':
      case 'social':
        return HugeIcons.strokeRoundedShare01;
      case 'direct':
      case 'directo':
        return HugeIcons.strokeRoundedTouch01;
      default:
        return HugeIcons.strokeRoundedSourceCode;
    }
  }

  String _sourceLabel(String source) {
    switch (source.toLowerCase()) {
      case 'lead':
        return 'Lead';
      case 'referral':
      case 'referido':
        return 'Referido';
      case 'google':
        return 'Google';
      case 'instagram':
        return 'Instagram';
      case 'facebook':
        return 'Facebook';
      case 'social':
        return 'Social';
      case 'direct':
      case 'directo':
        return 'Directo';
      default:
        return source[0].toUpperCase() + source.substring(1);
    }
  }
}

// ─── MINI CHIP ───────────────────────────────────────────────────────────────

class _MiniChip extends StatelessWidget {
  final IconData? icon;
  final String label;
  final Color color;
  final bool isDark;

  const _MiniChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: icon == null ? 8 : 7,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.15 : 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.22 : 0.18),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── QUICK ACTIONS ───────────────────────────────────────────────────────────

class _QuickActions extends StatelessWidget {
  final String? userId;
  final String? phone;
  final String? email;
  final bool isRegistered;
  final bool isDark;

  const _QuickActions({
    required this.userId,
    required this.phone,
    required this.email,
    required this.isRegistered,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          // Connek message (registered Connek users only)
          if (isRegistered && userId != null)
            _ClientActionBtn(
              icon: HugeIcons.strokeRoundedMessage01,
              label: 'Connek',
              color: CkColors.primary500,
              isDark: isDark,
              onTap: () => context.push('/chats/$userId'),
            ),

          // External phone call
          if (phone != null)
            _ClientActionBtn(
              icon: HugeIcons.strokeRoundedCall,
              label: 'Llamar',
              color: CkColors.success500,
              isDark: isDark,
              onTap: () async {
                final uri = Uri.parse('tel:$phone');
                if (await canLaunchUrl(uri)) await launchUrl(uri);
              },
            ),

          // WhatsApp
          if (phone != null)
            _ClientActionBtn(
              faIcon: HugeIcons.strokeRoundedWhatsapp,
              label: 'WhatsApp',
              color: CkColors.success500,
              isDark: isDark,
              onTap: () async {
                final clean = phone!.replaceAll(RegExp(r'[^\d+]'), '');
                final uri = Uri.parse('https://wa.me/$clean');
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
            ),

          // SMS (for non-registered clients with phone)
          if (phone != null && !isRegistered)
            _ClientActionBtn(
              icon: HugeIcons.strokeRoundedMessage01,
              label: 'SMS',
              color: CkColors.info500,
              isDark: isDark,
              onTap: () async {
                final uri = Uri.parse('sms:$phone');
                if (await canLaunchUrl(uri)) await launchUrl(uri);
              },
            ),

          // Email
          if (email != null)
            _ClientActionBtn(
              icon: HugeIcons.strokeRoundedMail01,
              label: 'Email',
              color: CkColors.warning500,
              isDark: isDark,
              onTap: () async {
                final uri = Uri.parse('mailto:$email');
                if (await canLaunchUrl(uri)) await launchUrl(uri);
              },
            ),
        ],
      ),
    );
  }
}

class _ClientActionBtn extends StatelessWidget {
  final IconData? icon;
  final IconData? faIcon;
  final String label;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;

  const _ClientActionBtn({
    this.icon,
    this.faIcon,
    required this.label,
    required this.color,
    required this.isDark,
    required this.onTap,
  }) : assert(icon != null || faIcon != null);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: isDark ? 0.15 : 0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: color.withValues(alpha: isDark ? 0.28 : 0.20),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (faIcon != null)
                FaIcon(faIcon!, size: 12, color: color)
              else
                Icon(icon!, size: 14, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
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

  const _Avatar({
    required this.imageUrl,
    required this.initials,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: imageUrl == null
            ? const LinearGradient(
                colors: [CkColors.primary500, CkColors.primary700],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: imageUrl != null
            ? (isDark ? CkBnk.bnk1 : CkColors.neutral100)
            : null,
      ),
      child: imageUrl != null
          ? ClipOval(
              child: Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _,  _) => Center(
                  child: Text(
                    initials,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 16,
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
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: CkColors.neutral0,
                ),
              ),
            ),
    );
  }
}

// ─── AI SUMMARY ROW ──────────────────────────────────────────────────────────

class _AiSummaryRow extends StatelessWidget {
  final String? summary;
  final bool isDark;
  final Map<String, dynamic> t;

  const _AiSummaryRow({required this.summary, required this.isDark, required this.t});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Spark badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: CkColors.primary500.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text(
            '✦ AI',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: CkColors.primary500,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            summary ?? (t['no_summary_yet'] ?? 'No summary yet'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              color: summary != null
                  ? (isDark ? CkColors.white70 : CkColors.neutral700)
                  : CkColors.neutral400,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

// ─── PAGER ──────────────────────────────────────────────────────────────────

class _Pager extends StatelessWidget {
  final int currentPage;
  final int totalPages;
  final bool isDark;
  final ValueChanged<int> onChange;

  const _Pager({
    required this.currentPage,
    required this.totalPages,
    required this.isDark,
    required this.onChange,
  });

  @override
  Widget build(BuildContext context) {
    // Compact pager with ‹ Prev | 1 2 3 … | Next › and current pill.
    final pages = _visiblePages(currentPage, totalPages);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _navBtn(
          icon: HugeIcons.strokeRoundedArrowLeft01,
          enabled: currentPage > 0,
          onTap: () => onChange(currentPage - 1),
        ),
        const SizedBox(width: 4),
        for (final p in pages) ...[
          if (p == -1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '…',
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500, fontSize: 13),
              ),
            )
          else
            _numBtn(
              page: p,
              active: p == currentPage,
              onTap: () => onChange(p),
            ),
          const SizedBox(width: 4),
        ],
        const SizedBox(width: 4),
        _navBtn(
          icon: HugeIcons.strokeRoundedArrowRight01,
          enabled: currentPage < totalPages - 1,
          onTap: () => onChange(currentPage + 1),
        ),
      ],
    );
  }

  /// Returns page numbers with -1 as ellipsis. Shows max ~5 numbers.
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
          width: 34,
          height: 34,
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
          child: Icon(
            icon,
            size: 14,
            color: isDark ? CkColors.white70 : CkColors.black87,
          ),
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
        child: Text(
          '${page + 1}',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active
                ? CkColors.neutral0
                : (isDark ? CkColors.white70 : CkColors.black87),
          ),
        ),
      ),
    );
  }
}
