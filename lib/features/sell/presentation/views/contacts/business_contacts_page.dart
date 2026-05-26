import 'package:cached_network_image/cached_network_image.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/features/sell/presentation/pages/lead_details_page.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/sell/presentation/views/clients/client_detail_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/clients/create_client_wizard.dart';
import 'package:connek_frontend/features/chat/presentation/providers/chat_provider.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessContactsWidget extends ConsumerStatefulWidget {
  const BusinessContactsWidget({super.key});

  @override
  ConsumerState<BusinessContactsWidget> createState() =>
      _BusinessContactsWidgetState();
}

class _BusinessContactsWidgetState
    extends ConsumerState<BusinessContactsWidget> {
  String _query = '';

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

  ({List<Lead> urgent, List<Lead> followUp, List<Lead> stale}) _groupLeads(
      List<Lead> leads) {
    final now = DateTime.now();
    final urgent = <Lead>[];
    final followUp = <Lead>[];
    final stale = <Lead>[];
    for (final l in leads) {
      if (_canonicalStatus(l.status) == 'rejected') continue;
      final days = now.difference(l.createdAt).inDays;
      if (days < 1) {
        urgent.add(l);
      } else if (days <= 3) {
        followUp.add(l);
      } else {
        stale.add(l);
      }
    }
    urgent.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    followUp.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    stale.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return (urgent: urgent, followUp: followUp, stale: stale);
  }

  Future<void> _discardLead(Lead lead) async {
    final t = ref.read(translationProvider).value ?? {};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t['discard_lead_title'] ?? 'Descartar lead'),
        content: Text(
          t['discard_lead_msg'] ??
              '¿Seguro que quieres descartar este lead? No podrás recuperarlo desde aquí.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t['cancel'] ?? 'Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: CkColors.error500),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t['discard'] ?? 'Descartar'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final success = await ref
        .read(businessProvider.notifier)
        .updateLeadStatus(lead.id, 'cancelled');

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? (t['lead_discarded'] ?? 'Lead descartado')
              : (t['error_generic'] ?? 'Error'),
        ),
        backgroundColor: success ? CkColors.success500 : CkColors.error500,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _sendLeadMessage(Lead lead, String kind) async {
    final t = ref.read(translationProvider).value ?? {};
    final businessData = ref.read(businessProvider).value;
    final businessId = businessData?.businessProfile?['id'] as int?;
    if (businessId == null) return;

    final accounts = ref.read(accountsProvider).valueOrNull;
    final myClientId = accounts?.clientId;
    if (myClientId == null) return;

    final template = kind == 'counter'
        ? (t['counter_template'] ??
            'Hola ${lead.clientFirstName}, gracias por tu interés. Me gustaría proponerte una alternativa: ')
        : (t['discount_template'] ??
            'Hola ${lead.clientFirstName}, tengo una promoción especial para ti: ');

    final result = await showAppBottomSheet<String>(
      context: context,
      child: _MessageComposerSheet(
        title: kind == 'counter'
            ? (t['send_counter_offer'] ?? 'Enviar contraoferta')
            : (t['send_discount'] ?? 'Enviar descuento'),
        initialText: template,
      ),
    );

    if (result == null || result.trim().isEmpty) return;

    final convId =
        await ref.read(chatProvider.notifier).getOrCreateConversation(
              client1: myClientId,
              client2: lead.clientId,
              business1: businessId,
              business2: null,
            );

    if (convId == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t['error_generic'] ?? 'Error'),
          backgroundColor: CkColors.error500,
        ),
      );
      return;
    }

    await ref.read(chatProvider.notifier).sendMessage(convId, result.trim());

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t['message_sent'] ?? 'Mensaje enviado'),
        backgroundColor: CkColors.success500,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _saveLeadAsClient(Lead lead) async {
    final t = ref.read(translationProvider).value ?? {};
    final businessId =
        ref.read(businessProvider).value?.businessProfile?['id'];
    if (businessId == null) return;

    final result =
        await ref.read(businessRepositoryProvider).createBusinessClient({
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
            '${lead.clientFirstName} ${t['saved_as_client'] ?? 'guardado como contacto'}',
          ),
          backgroundColor: CkColors.success500,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showCreateLeadDialog() async {
    final t = ref.read(translationProvider).value ?? {};
    final firstNameCtrl = TextEditingController();
    final lastNameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final descCtrl = TextEditingController();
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
                borderRadius: BorderRadius.circular(16)),
            title: Text(
              t['new_lead'] ?? 'Nuevo Lead',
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
                      decoration: InputDecoration(
                          labelText: '${t['first_name'] ?? 'Nombre'} *'),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? (t['required'] ?? 'Requerido')
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: lastNameCtrl,
                      decoration: InputDecoration(
                          labelText: t['last_name'] ?? 'Apellido'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: emailCtrl,
                      decoration: InputDecoration(
                          labelText: t['email'] ?? 'Email'),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: phoneCtrl,
                      decoration: InputDecoration(
                          labelText: t['phone'] ?? 'Teléfono'),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: descCtrl,
                      decoration: InputDecoration(
                        labelText: t['description'] ?? 'Qué busca (opcional)',
                      ),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: Text(t['cancel'] ?? 'Cancelar'),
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
                          'description': descCtrl.text.trim(),
                          'business_id': businessId,
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!mounted) return;
                        if (result != null) {
                          ref.invalidate(businessProvider);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                  t['lead_created'] ?? 'Lead creado'),
                              backgroundColor: CkColors.success500,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                  t['error_saving_lead'] ?? 'Error creando lead'),
                              backgroundColor: CkColors.error500,
                            ),
                          );
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(t['save'] ?? 'Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }

  bool _isAlreadyClient(int clientId, List<Map<String, dynamic>> clients) {
    for (final c in clients) {
      final id = c['client_id'] ?? c['id'] ?? c['client']?['id'];
      if (id != null && id.toString() == clientId.toString()) return true;
    }
    return false;
  }

  List<Map<String, dynamic>> _filterClients(
      List<Map<String, dynamic>> clients) {
    if (_query.trim().isEmpty) return clients;
    final q = _query.trim().toLowerCase();
    return clients.where((c) {
      final name =
          '${c['first_name'] ?? ''} ${c['last_name'] ?? ''} ${c['email'] ?? ''} ${c['phone'] ?? ''}'
              .toLowerCase();
      return name.contains(q);
    }).toList();
  }

  List<Lead> _filterLeads(List<Lead> leads) {
    if (_query.trim().isEmpty) return leads;
    final q = _query.trim().toLowerCase();
    return leads.where((l) {
      return '${l.clientFirstName} ${l.clientLastName} ${l.requestDescription}'
          .toLowerCase()
          .contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final businessAsync = ref.watch(businessProvider);
    final t = ref.watch(translationProvider).value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: businessAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (data) {
          final allClients = data.clients.cast<Map<String, dynamic>>();
          final grouped = _groupLeads(data.recentLeads);
          final urgent = _filterLeads(grouped.urgent);
          final followUp = _filterLeads(grouped.followUp);
          final stale = _filterLeads(grouped.stale);
          final clients = _filterClients(allClients);
          final totalLeads = urgent.length + followUp.length + stale.length;

          // Chats huerfanos: conversaciones 1:1 (no grupos) cuyo
          // contact_id NO matchea ningun lead ni cliente conocido.
          // Aparecen en la lista con badge CHAT como entrada
          // independiente para que el usuario pueda guardarlos como
          // lead o cliente.
          final chats = ref.watch(chatProvider).valueOrNull ?? [];
          final knownIds = <int>{
            for (final l in data.recentLeads) l.clientId,
            for (final c in allClients)
              if (c['user_id'] != null)
                int.tryParse(c['user_id'].toString()) ?? -1,
            for (final c in allClients)
              if (c['id'] != null)
                int.tryParse(c['id'].toString()) ?? -1,
          }..remove(-1);
          final orphanChats = chats
              .where((c) => !c.isGroup && !knownIds.contains(c.contactId))
              .where((c) {
                if (_query.trim().isEmpty) return true;
                return c.displayName
                    .toLowerCase()
                    .contains(_query.toLowerCase());
              })
              .toList();

          return ListView(
            padding: EdgeInsets.zero,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            children: [
              const EmptySpace(),
              _PageHeader(
                isDark: isDark,
                t: t,
                onAddLead: _showCreateLeadDialog,
                onAddClient: () =>
                    Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(
                    builder: (_) => const CreateClientWizard(),
                    fullscreenDialog: true,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: _SearchBar(
                  isDark: isDark,
                  hint: t['search_contacts'] ?? 'Buscar...',
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),

              // ── Lista UNIFICADA — leads + clients + chats huerfanos
              //    en un solo feed. Cada card lleva un badge `LEAD` /
              //    `CLIENT` / `CHAT` (+ badges complementarios: NEW,
              //    REGISTRADO, URGENTE/SEGUIMIENTO/ANTIGUO, PROPUESTA).
              //    Sin section headers que partan el flow. ───────────
              if (totalLeads == 0 &&
                  clients.isEmpty &&
                  orphanChats.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                  child: _InlineEmpty(
                    icon: HugeIcons.strokeRoundedUserGroup,
                    message: _query.isNotEmpty
                        ? (t['no_results'] ?? 'Sin resultados')
                        : (t['no_contacts_yet'] ??
                            'Todavía no tienes leads ni contactos. '
                                'Aparecerán aquí cuando alguien te contacte '
                                'o cuando agregues un cliente.'),
                    isDark: isDark,
                  ),
                )
              else ...[
                // Leads primero (mas accionables — urgent, followUp,
                // stale ya vienen ordenados desde _groupLeads).
                ...urgent.map((l) =>
                    _expandableLead(l, _LeadTier.urgent, allClients, t)),
                ...followUp.map((l) =>
                    _expandableLead(l, _LeadTier.followUp, allClients, t)),
                ...stale.map(
                    (l) => _expandableLead(l, _LeadTier.stale, allClients, t)),
                // Clients confirmados despues.
                ...clients.map((c) => _expandableContact(c, t)),
                // Chats huerfanos al final (sin lead/cliente vinculado).
                ...orphanChats.map((c) => _expandableChatContact(c, t)),
              ],

              const SizedBox(height: 100),
            ],
          );
        },
      ),
    );
  }

  /// Card de lead con badges (tier + new + registered) + dropdown
  /// con acciones contextuales (ver detalles, mensaje, descuento,
  /// guardar como cliente, descartar).
  Widget _expandableLead(
    Lead lead,
    _LeadTier tier,
    List<Map<String, dynamic>> clients,
    Map<String, dynamic> t,
  ) {
    final services = ref.read(businessProvider).value?.services ?? [];
    final service = services
        .cast<Map<String, dynamic>>()
        .where((s) => s['id'] == lead.serviceId)
        .firstOrNull;
    final isClient = _isAlreadyClient(lead.clientId, clients);

    final tierBadge = switch (tier) {
      _LeadTier.urgent => const ContactBadge(
          label: 'URGENTE',
          color: CkColors.error500,
        ),
      _LeadTier.followUp => const ContactBadge(
          label: 'SEGUIMIENTO',
          color: CkColors.warning500,
        ),
      _LeadTier.stale => const ContactBadge(
          label: 'ANTIGUO',
          color: CkColors.neutral500,
        ),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: ExpandableContactCard(
        name: '${lead.clientFirstName} ${lead.clientLastName}'.trim(),
        role: lead.requestDescription.isEmpty
            ? null
            : lead.requestDescription,
        avatarUrl: lead.clientImageUrl,
        badges: [
          ContactBadge.lead(label: t['badge_lead'] ?? 'LEAD'),
          if (!lead.seen) ContactBadge.newLead(label: t['badge_new'] ?? 'NEW'),
          tierBadge,
          if (isClient) ContactBadge.registered(),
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
          ExpandableContactAction(
            icon: HugeIcons.strokeRoundedMessage01,
            label: t['counter_offer'] ?? 'Mensaje contraoferta',
            onTap: () => _sendLeadMessage(lead, 'counter'),
          ),
          ExpandableContactAction(
            icon: HugeIcons.strokeRoundedTag01,
            label: t['discount'] ?? 'Enviar descuento',
            onTap: () => _sendLeadMessage(lead, 'discount'),
          ),
          if (!isClient)
            ExpandableContactAction(
              icon: HugeIcons.strokeRoundedUserAdd01,
              label: t['save_as_client'] ?? 'Guardar como cliente',
              onTap: () => _saveLeadAsClient(lead),
            ),
          ExpandableContactAction(
            icon: HugeIcons.strokeRoundedDelete01,
            label: t['discard'] ?? 'Descartar',
            destructive: true,
            onTap: () => _discardLead(lead),
          ),
        ],
      ),
    );
  }

  /// Card de chat huerfano — alguien con quien el negocio conversa
  /// pero que aun NO es lead ni cliente. Badge "CHAT" + acciones:
  /// abrir chat, guardar como lead, guardar como cliente.
  Widget _expandableChatContact(
    ChatConversation chat,
    Map<String, dynamic> t,
  ) {
    final unread = chat.unreadCount > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: ExpandableContactCard(
        name: chat.displayName,
        role: chat.lastMessage?['text']?.toString() ??
            chat.lastMessage?['body']?.toString(),
        avatarUrl: chat.displayImage,
        badges: [
          const ContactBadge(label: 'CHAT', color: CkColors.info500),
          if (unread) ContactBadge.newLead(label: '${chat.unreadCount} NUEVO'),
        ],
        actions: [
          ExpandableContactAction(
            icon: HugeIcons.strokeRoundedMessage01,
            label: t['open_chat'] ?? 'Abrir chat',
            primary: true,
            onTap: () => context.push('/chats/${chat.id}'),
          ),
          ExpandableContactAction(
            icon: HugeIcons.strokeRoundedUserAdd01,
            label: t['save_as_lead'] ?? 'Guardar como lead',
            onTap: () => _saveChatAsLead(chat),
          ),
          ExpandableContactAction(
            icon: HugeIcons.strokeRoundedUserCheck01,
            label: t['save_as_client'] ?? 'Guardar como cliente',
            onTap: () => _saveChatAsClient(chat),
          ),
        ],
      ),
    );
  }

  /// Pre-fill del wizard de lead con el nombre del contacto del chat.
  void _saveChatAsLead(ChatConversation chat) {
    _showCreateLeadDialog();
  }

  /// Pre-fill del wizard de cliente con el nombre y avatar.
  void _saveChatAsClient(ChatConversation chat) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => const CreateClientWizard(),
        fullscreenDialog: true,
      ),
    );
  }

  /// Card de cliente (contacto) — REGISTERED badge cuando está
  /// linkeado a user_id, dropdown con phone/email/ver detalles.
  Widget _expandableContact(
    Map<String, dynamic> c,
    Map<String, dynamic> t,
  ) {
    final firstName = (c['first_name'] ?? '').toString();
    final lastName = (c['last_name'] ?? '').toString();
    final fullName = '$firstName $lastName'.trim();
    final displayName = fullName.isNotEmpty
        ? fullName
        : (c['name']?.toString() ?? c['full_name']?.toString() ?? 'Contact')
            .trim();
    final role = (c['company'] ?? c['organization'] ?? '').toString();
    final avatarUrl = (c['profile_url'] ??
            c['avatar_url'] ??
            c['image_url'] ??
            c['photo_url'] ??
            c['avatar'] ??
            c['image'])
        ?.toString();
    final isRegistered = (c['user_id']?.toString() ?? '').isNotEmpty;
    final phone = (c['phone']?.toString() ?? '').trim();
    final email = (c['email']?.toString() ?? '').trim();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: ExpandableContactCard(
        name: displayName,
        role: role.isEmpty ? null : role,
        avatarUrl: avatarUrl,
        badges: [
          ContactBadge.client(label: t['badge_client'] ?? 'CLIENT'),
          if (isRegistered) ContactBadge.registered(),
        ],
        actions: [
          ExpandableContactAction(
            icon: HugeIcons.strokeRoundedFile01,
            label: t['view_details'] ?? 'Ver detalles',
            primary: true,
            onTap: () => Navigator.of(context, rootNavigator: true).push(
              MaterialPageRoute(
                builder: (_) => ClientDetailPage(client: c),
              ),
            ),
          ),
          if (phone.isNotEmpty)
            ExpandableContactAction(
              icon: HugeIcons.strokeRoundedCall,
              label: phone,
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
  }
}

enum _LeadTier { urgent, followUp, stale }

// ─── PAGE HEADER ─────────────────────────────────────────────────────────────

class _PageHeader extends StatelessWidget {
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback onAddLead;
  final VoidCallback onAddClient;

  const _PageHeader({
    required this.isDark,
    required this.t,
    required this.onAddLead,
    required this.onAddClient,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HeaderText(t['clients_title'] ?? 'Clients'),
                const SizedBox(height: 3),
                Text(
                  t['clients_subtitle'] ??
                      'Leads y clientes en un solo lugar.',
                  style:
                      TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // ActionButton del DS — theme-aware (light: bg negro;
          // dark: bg blanco). Mantiene el look pulido cross-feature.
          ActionButton(
            icon: HugeIcons.strokeRoundedAdd01,
            label: t['add'] ?? 'Agregar',
            onTap: () =>
                _showAddMenu(context, isDark, t, onAddLead, onAddClient),
          ),
        ],
      ),
    );
  }
}

void _showAddMenu(
  BuildContext context,
  bool isDark,
  Map<String, dynamic> t,
  VoidCallback onAddLead,
  VoidCallback onAddClient,
) {
  showModalBottomSheet(
    context: context,
    backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: CkColors.neutral500.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            _AddOption(
              icon: HugeIcons.strokeRoundedUserSearch01,
              color: CkColors.secondary500,
              title: t['new_lead'] ?? 'Nuevo Lead',
              subtitle: t['new_lead_sub'] ??
                  'Registra un cliente potencial manualmente',
              onTap: () {
                Navigator.pop(ctx);
                onAddLead();
              },
            ),
            const SizedBox(height: 8),
            _AddOption(
              icon: HugeIcons.strokeRoundedUserGroup,
              color: CkColors.primary500,
              title: t['new_client'] ?? 'Nuevo Contacto',
              subtitle: t['new_client_sub'] ??
                  'Agrega un cliente activo con todos sus datos',
              onTap: () {
                Navigator.pop(ctx);
                onAddClient();
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _AddOption extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _AddOption({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: CkColors.neutral500,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(HugeIcons.strokeRoundedArrowRight01,
                size: 16, color: CkColors.primary500),
          ],
        ),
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
            hintStyle:
                TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500),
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

// ─── TIER HEADER ─────────────────────────────────────────────────────────────

class _TierHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final int count;
  final bool isDark;

  const _TierHeader({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.count,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.neutral0 : CkColors.neutral800,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '· $subtitle',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral500),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── SECTION HEADER ──────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final Color color;
  final bool isDark;

  const _SectionHeader({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.neutral0 : CkColors.neutral800,
            ),
          ),
          const SizedBox(width: 8),
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─── LEAD CARD ───────────────────────────────────────────────────────────────

class _LeadCard extends StatelessWidget {
  final Lead lead;
  final _LeadTier tier;
  final bool isDark;
  final Map<String, dynamic> t;
  final VoidCallback onTap;
  final VoidCallback? onSaveAsClient;
  final VoidCallback onDiscard;
  final VoidCallback onCounterOffer;
  final VoidCallback onDiscount;

  const _LeadCard({
    required this.lead,
    required this.tier,
    required this.isDark,
    required this.t,
    required this.onTap,
    required this.onSaveAsClient,
    required this.onDiscard,
    required this.onCounterOffer,
    required this.onDiscount,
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

  Color get _accent {
    switch (tier) {
      case _LeadTier.urgent:
        return CkColors.error500;
      case _LeadTier.followUp:
        return CkColors.warning500;
      case _LeadTier.stale:
        return CkColors.neutral500;
    }
  }

  @override
  Widget build(BuildContext context) {
    final budget = (lead.requestBudgetMax ?? 0) / 100.0;
    final hasBudget = budget > 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: tier == _LeadTier.urgent
                ? _accent.withValues(alpha: 0.35)
                : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.07)
                    : CkColors.neutral1000.withValues(alpha: 0.06)),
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
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _LeadAvatar(
                    imageUrl: lead.clientImageUrl,
                    initials: _initials,
                    isDark: isDark,
                    entityId: lead.clientId,
                    isBusiness: lead.isOboBusiness,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _name.isEmpty ? (t['client'] ?? 'Cliente') : _name,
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
                      decoration: const BoxDecoration(
                        color: CkColors.primary500,
                        shape: BoxShape.circle,
                      ),
                    ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _timeAgo,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          color: _accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (hasBudget) ...[
                        const SizedBox(height: 3),
                        Text(
                          '\$${budget.toStringAsFixed(0)}',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: CkColors.primary500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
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

              // Normal save-as-client divider
              if (tier != _LeadTier.stale) ...[
                const SizedBox(height: 10),
                Divider(
                  height: 1,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
                const SizedBox(height: 8),
                if (onSaveAsClient != null)
                  GestureDetector(
                    onTap: onSaveAsClient,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(HugeIcons.strokeRoundedUserAdd01,
                            size: 14, color: CkColors.primary500),
                        const SizedBox(width: 6),
                        Text(
                          t['save_as_client'] ?? 'Guardar como contacto',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CkColors.primary500,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(HugeIcons.strokeRoundedCheckmarkCircle01,
                          size: 14, color: CkColors.success500),
                      const SizedBox(width: 6),
                      Text(
                        t['already_client'] ?? 'Ya es un contacto',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: CkColors.success500,
                        ),
                      ),
                    ],
                  ),
              ],

              // Stale actions
              if (tier == _LeadTier.stale) ...[
                const SizedBox(height: 10),
                Divider(
                  height: 1,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _StaleActionBtn(
                        icon: HugeIcons.strokeRoundedDelete02,
                        label: t['discard'] ?? 'Descartar',
                        color: CkColors.error500,
                        onTap: onDiscard,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _StaleActionBtn(
                        icon: HugeIcons.strokeRoundedRefresh,
                        label: t['counter_offer'] ?? 'Contraoferta',
                        color: CkColors.primary500,
                        onTap: onCounterOffer,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _StaleActionBtn(
                        icon: HugeIcons.strokeRoundedDiscount,
                        label: t['discount'] ?? 'Descuento',
                        color: CkColors.success500,
                        onTap: onDiscount,
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StaleActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isDark;

  const _StaleActionBtn({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.14 : 0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 10.5,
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

// ─── LEAD AVATAR ─────────────────────────────────────────────────────────────

class _LeadAvatar extends StatelessWidget {
  final String? imageUrl;
  final String initials;
  final bool isDark;
  final int? entityId;
  final bool isBusiness;

  const _LeadAvatar({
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

// ─── CLIENT CARD (same layout as clients widget) ─────────────────────────────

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
    final first = client['first_name']?.toString() ?? '';
    final last = client['last_name']?.toString() ?? '';
    final full = '$first $last'.trim();
    if (full.isNotEmpty) return full;
    return (client['name']?.toString() ??
            client['full_name']?.toString() ??
            '')
        .trim();
  }

  String get _initials {
    final first = (client['first_name'] ?? '').toString();
    final last = (client['last_name'] ?? '').toString();
    final f = first.isNotEmpty ? first[0].toUpperCase() : '';
    final l = last.isNotEmpty ? last[0].toUpperCase() : '';
    return '$f$l';
  }

  String? get _imageUrl {
    for (final key in [
      'profile_url',
      'avatar_url',
      'image_url',
      'photo_url',
      'avatar',
      'image'
    ]) {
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

  @override
  Widget build(BuildContext context) {
    final isUser = _isRegisteredUser;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isUser
                ? CkColors.primary500
                    .withValues(alpha: isDark ? 0.25 : 0.18)
                : (isDark
                    ? CkColors.neutral0.withValues(alpha: 0.07)
                    : CkColors.neutral1000.withValues(alpha: 0.06)),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ClientAvatar(
                    imageUrl: _imageUrl, initials: _initials, isDark: isDark),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _name.isEmpty
                                  ? (t['no_name'] ?? 'Sin nombre')
                                  : _name,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? CkColors.neutral0
                                    : CkColors.neutral800,
                              ),
                            ),
                          ),
                          if (isUser) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: CkColors.primary500
                                    .withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                t['user'] ?? 'User',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: CkColors.primary500,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Builder(builder: (_) {
                        final e = client['email']?.toString() ?? '';
                        final p = client['phone']?.toString() ?? '';
                        final info = e.isNotEmpty ? e : p;
                        if (info.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            info,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: CkColors.neutral500,
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: CkColors.primary500.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(HugeIcons.strokeRoundedArrowRight01,
                      size: 12, color: CkColors.primary500),
                ),
              ],
            ),
            if (_hasActions) ...[
              const SizedBox(height: 10),
              Container(
                height: 1,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.06)
                    : CkColors.neutral1000.withValues(alpha: 0.05),
              ),
              const SizedBox(height: 10),
              _ClientQuickActions(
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
}

class _ClientAvatar extends StatelessWidget {
  final String? imageUrl;
  final String initials;
  final bool isDark;

  const _ClientAvatar({
    required this.imageUrl,
    required this.initials,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final hasImg = imageUrl != null && imageUrl!.isNotEmpty;
    return Container(
      width: 46,
      height: 46,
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
              child: Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Center(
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

class _ClientQuickActions extends StatelessWidget {
  final String? userId;
  final String? phone;
  final String? email;
  final bool isRegistered;
  final bool isDark;

  const _ClientQuickActions({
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
          if (isRegistered && userId != null)
            _ClientActionBtn(
              icon: HugeIcons.strokeRoundedMessage01,
              label: 'Connek',
              color: CkColors.primary500,
              isDark: isDark,
              onTap: () => context.push('/chats/$userId'),
            ),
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

// ─── INLINE EMPTY ────────────────────────────────────────────────────────────

class _InlineEmpty extends StatelessWidget {
  final IconData icon;
  final String message;
  final bool isDark;

  const _InlineEmpty({
    required this.icon,
    required this.message,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.03)
            : CkColors.neutral1000.withValues(alpha: 0.025),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: CkColors.neutral500),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12.5,
                color: CkColors.neutral500,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── MESSAGE COMPOSER SHEET ──────────────────────────────────────────────────

class _MessageComposerSheet extends StatefulWidget {
  final String title;
  final String initialText;

  const _MessageComposerSheet({
    required this.title,
    required this.initialText,
  });

  @override
  State<_MessageComposerSheet> createState() => _MessageComposerSheetState();
}

class _MessageComposerSheetState extends State<_MessageComposerSheet> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _ctrl,
            maxLines: 6,
            minLines: 4,
            autofocus: true,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Escribe tu mensaje...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => Navigator.pop(context, _ctrl.text),
              icon: const Icon(HugeIcons.strokeRoundedSent, size: 16),
              label: const Text('Enviar'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                backgroundColor: CkColors.primary500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
