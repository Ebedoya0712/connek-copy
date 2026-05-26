import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';

import 'package:intl/intl.dart';
import '../providers/chat_provider.dart';
import '../providers/presence_provider.dart';
import '../../data/cleared_chats.dart';
import '../sheets/schedule_reminder_sheet.dart';
import '../sheets/create_group_sheet.dart';
import 'chat_page.dart'; // Import ChatPage for Split View
import 'new_chat_page.dart';
import '../../../../features/auth/providers/user_mode_provider.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../../core/ui/componentes/widgets/layout.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui' as ui;
import '../../../call/presentation/pages/call_history_page.dart'
    show callHistoryProvider;
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Renders the last message preview shown in the chats list / search
/// overlay. Special-cases content types whose `content` field is a JSON blob
/// (invoice requests, payment proofs, etc.) so we never leak raw JSON into
/// the UI like `{"quotedId":288,"amount":...}`.
String _formatLastMessageContent(Map<String, dynamic>? msg) {
  if (msg == null) return 'No messages';
  final type = msg['content_type'] as String? ?? 'text';
  switch (type) {
    case 'invoice_request':
      return '📄 Solicitud de pago';
    case 'payment_proof':
      return '🧾 Comprobante de pago';
    case 'payment_confirmed':
      return '✅ Pago confirmado';
    case 'business_card':
      return '🏢 Tarjeta de negocio';
    case 'service_card':
      return '🛠 Tarjeta de servicio';
    case 'event_card':
      return '📅 Evento';
    case 'poll':
      return '📊 Encuesta';
    case 'image':
      return '📷 Imagen';
    case 'video':
      return '🎥 Video';
    case 'audio':
      return '🎵 Audio';
    case 'document':
      return '📎 Documento';
    case 'booking':
      return '📆 Reserva';
    case 'call_log':
      try {
        final data = jsonDecode(msg['content'] as String? ?? '{}')
            as Map<String, dynamic>;
        final missed = data['missed'] == true;
        final video = data['is_video'] == true;
        if (missed) {
          return video ? '📹 Videollamada perdida' : '📞 Llamada perdida';
        }
        return video ? '📹 Videollamada' : '📞 Llamada';
      } catch (_) {
        return '📞 Llamada';
      }
    case 'call_invite':
      return '📞 Invitación a llamada';
    case 'chat_action':
      return '💬 Abrir para ver el mensaje';
    default:
      final content = msg['content'] as String? ?? '';
      // Fallback safety: if a `text` row somehow contains a JSON blob
      // (legacy data, malformed sender), don't show the raw braces.
      final trimmed = content.trim();
      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        return '📎 Adjunto';
      }
      return content;
  }
}

class ChatChats extends ConsumerStatefulWidget {
  final bool isEmbedded;
  const ChatChats({super.key, this.isEmbedded = false});

  @override
  ConsumerState<ChatChats> createState() => _ChatChatsState();
}

enum _ChatFilter { all, unread, favorites, groups }

class _ChatChatsState extends ConsumerState<ChatChats> {
  int? _selectedConversationId;
  String _searchText = '';
  _ChatFilter _filter = _ChatFilter.all;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatLastMessage(Map<String, dynamic>? msg) =>
      _formatLastMessageContent(msg);

  @override
  Widget build(BuildContext context) {
    // Live provider now includes archived chats; filtering is done per-tab.
    final chatsAsync = ref.watch(chatProvider);
    final isBusinessMode = ref.watch(userModeProvider);
    final myClientId = ref.watch(clientIdProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // WhatsApp dark uses #0B141A. Light keeps white. The whole chats screen
    // gets the single solid background; no glass header here.
    final bgColor = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final inShell = context.findAncestorWidgetOfExactType<AppLayout>() != null;

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        // No extra top padding here — the global glass header is hidden on
        // this screen via HeaderConfig, so "Chats" + icons must sit at the
        // very top of the SafeArea like in WhatsApp.
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth > 900;
              // Si la page esta embebida (ChatAndCallsPage ya pinta el
              // titulo "Chats / Llamadas" + back + segment + bell) o esta
              // dentro del shell, el titulo "Chats" duplicado se oculta.
              final compactHeader =
                  (inShell || widget.isEmbedded) && !isDesktop;

              if (isDesktop) {
                return Row(
                  children: [
                    // Left Panel: Chat List
                    Expanded(
                      flex: 4,
                      child: Column(
                        children: [
                          _buildHeader(
                            context,
                            isDark,
                            showRefresh: true,
                            isBusinessMode: isBusinessMode,
                            compact: false,
                          ),
                          Expanded(
                            child: _buildChatList(
                              chatsAsync,
                              isDark,
                              isDesktop: true,
                              isBusinessMode: isBusinessMode,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Divider
                    Container(
                      width: 1,
                      color: isDark ? CkColors.white10 : CkColors.neutral200,
                    ),
                    // Right Panel: Chat Page
                    Expanded(
                      flex: 8,
                      child: _selectedConversationId != null
                          ? ChatPage(
                              key: ValueKey(
                                _selectedConversationId,
                              ), // Rebuild on ID change
                              chatId: _selectedConversationId.toString(),
                              isEmbedded: true,
                            )
                          : Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    HugeIcons.strokeRoundedMessage01,
                                    size: 64,
                                    color: isDark
                                        ? CkColors.white24
                                        : CkColors.neutral300,
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    'Select a conversation',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      color: isDark
                                          ? CkColors.white54
                                          : CkColors.neutral500,
                                      fontSize: 16,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ],
                );
              } else {
                // Mobile Layout
                return _buildChatList(
                  chatsAsync,
                  isDark,
                  isDesktop: false,
                  isBusinessMode: isBusinessMode,
                  headerBuilder: () => _buildHeader(
                    context,
                    isDark,
                    showRefresh: true,
                    isBusinessMode: isBusinessMode,
                    compact: compactHeader,
                  ),
                );
              }
            },
          ),
        ),
      ),
      // WhatsApp-style: no FAB, the "+" lives in the header instead.
    );
  }

  Widget _buildHeader(
    BuildContext context,
    bool isDark, {
    bool showRefresh = false,
    bool isBusinessMode = false,
    bool compact = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Small breathing room below the parent's SafeArea-protected header
        // (back + title + segment). Don't add a notch reserve here — the
        // parent already handles it.
        const SizedBox(height: 8),
        if (!compact) ...[
          // ── Title row: "Chats" + … / camera / + buttons (WhatsApp style)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
            child: Row(
              children: [
                Text(
                  'Chats',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    letterSpacing: -0.5,
                  ),
                ),
                const Spacer(),
                _waHeaderIcon(
                  icon: HugeIcons.strokeRoundedMoreHorizontal,
                  isDark: isDark,
                  onTap: () => _showOverflowMenu(context),
                ),
                const SizedBox(width: 6),
                _waHeaderIcon(
                  icon: HugeIcons.strokeRoundedCamera01,
                  isDark: isDark,
                  onTap: () {},
                ),
              ],
            ),
          ),
          // 14 (base) + 40 + 30 extra requested = 84
          const SizedBox(height: 84),
        ],
        // ── Live search + "+" CTA to start a new chat ───────────────────
        // The "+" lives next to the search bar (not in the title row) so the
        // primary call-to-action is reachable with the thumb.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                // Pseudo-input: tapping it opens a full-screen blurred
                // search overlay where the actual searching happens. Keeps
                // the chat list itself untouched while the user types.
                child: GestureDetector(
                  onTap: () => _openSearchOverlay(context),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: isDark ? CkBnk.bnk1
                          : CkColors.neutral100,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          HugeIcons.strokeRoundedSearch01,
                          size: 18,
                          color: isDark ? CkColors.white54 : CkColors.neutral500,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _searchText.isEmpty ? 'Buscar' : _searchText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              color: _searchText.isEmpty
                                  ? (isDark
                                      ? CkColors.white54
                                      : CkColors.neutral500)
                                  : (isDark ? CkColors.neutral0 : CkColors.neutral1000),
                            ),
                          ),
                        ),
                        if (_searchText.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              _searchCtrl.clear();
                              setState(() => _searchText = '');
                            },
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: isDark
                                  ? CkColors.white54
                                  : CkColors.neutral500,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => _showNewChatSheet(context),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      // Brand blue → indigo, matching the rest of the app's
                      // primary CTAs.
                      colors: [CkColors.info500, CkColors.info600],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: CkColors.info500
                            .withValues(alpha: 0.45),
                        blurRadius: 14,
                        spreadRadius: 1,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    color: CkColors.neutral0,
                    size: 22,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // ── Filter chips (scrollable, WhatsApp style) ──────────────────
        SizedBox(
          height: 32,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _buildFilterChip(
                label: 'Todos',
                selected: _filter == _ChatFilter.all,
                isDark: isDark,
                onTap: () => setState(() => _filter = _ChatFilter.all),
              ),
              const SizedBox(width: 8),
              _buildFilterChip(
                label: 'No leídos',
                selected: _filter == _ChatFilter.unread,
                isDark: isDark,
                onTap: () => setState(() => _filter = _ChatFilter.unread),
              ),
              const SizedBox(width: 8),
              _buildFilterChip(
                label: 'Favoritos',
                selected: _filter == _ChatFilter.favorites,
                isDark: isDark,
                onTap: () =>
                    setState(() => _filter = _ChatFilter.favorites),
              ),
              const SizedBox(width: 8),
              _buildFilterChip(
                label: 'Grupos',
                selected: _filter == _ChatFilter.groups,
                isDark: isDark,
                onTap: () => setState(() => _filter = _ChatFilter.groups),
              ),
              const SizedBox(width: 8),
              // Brand-tinted chip — Connek's own filter, mirrors the
              // "WhatsApp Plus / Channels" tint that lives at the end
              // of WhatsApp's chip strip.
              _buildBrandChip(
                label: 'Connek+',
                isDark: isDark,
                onTap: () {},
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// Round icon button for the WhatsApp-style header. `filled=true` paints
  /// a slightly darker pill so the primary action ("+") stands out.
  Widget _waHeaderIcon({
    required IconData icon,
    required bool isDark,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    final bg = filled
        ? (isDark ? CkBnk.bnk1
            : CkColors.neutral200)
        : Colors.transparent;
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, color: fg, size: 22),
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    // Connek blue tint replaces WhatsApp's green for the active chip so
    // it matches the primary CTA + brand colour throughout the app.
    final selectedBg = isDark
        ? CkColors.primary800 // deep navy
        : CkColors.info100; // light blue
    final selectedFg = isDark
        ? CkColors.info300 // light blue text on dark
        : CkColors.info700; // strong blue text on light
    final inactiveBg = isDark ? CkBnk.bnk1
        : CkColors.neutral100;
    final inactiveFg = isDark ? CkColors.white70 : CkColors.black87;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? selectedBg : inactiveBg,
          borderRadius: BorderRadius.circular(18),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? selectedFg : inactiveFg,
          ),
        ),
      ),
    );
  }

  Widget _buildBrandChip({
    required String label,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [CkColors.primary500, Color(0xFFD946EF)],
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: CkColors.neutral0,
          ),
        ),
      ),
    );
  }

  /// Overflow menu (the "..." button on the WhatsApp header). Keeps a
  /// few utility actions like business mode toggle for parity.
  void _showOverflowMenu(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: isDark ? CkColors.white24 : CkColors.black26,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedNotification01),
              title: const Text('Notificaciones'),
              onTap: () => Navigator.of(context).pop(),
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedCall),
              title: const Text('Llamadas'),
              onTap: () {
                Navigator.of(context).pop();
                context.push('/call-history');
              },
            ),
            ListTile(
              leading: const Icon(HugeIcons.strokeRoundedSettings01),
              title: const Text('Configuración'),
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  /// Pushes a full-screen blurred search overlay over the chat list. Keeps
  /// the underlying screen visible behind the blur (visually "splits" the
  /// current view), centres the search field, and shows results grouped
  /// into three card sections: Contactos / Mensajes / Llamadas.
  void _openSearchOverlay(BuildContext context) async {
    final initial = _searchText;
    final result = await Navigator.of(context, rootNavigator: true).push<String>(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.transparent,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, __, ___) =>
            _ChatSearchOverlay(initialQuery: initial),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
    if (!mounted) return;
    // Persist whatever the user typed inside the overlay so the inline
    // input shows it after closing.
    if (result != null) {
      _searchCtrl.text = result;
      setState(() => _searchText = result);
    }
  }

  /// WhatsApp-style "Nuevo chat" sheet — opened from the "+" header button.
  void _showNewChatSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: CkColors.neutral1000.withValues(alpha: isDark ? 0.55 : 0.35),
      builder: (_) => _NewChatSheet(
        onNewGroup: () {
          Navigator.of(context).pop();
          _openCreateGroupSheet(context);
        },
        onNewContact: () {
          Navigator.of(context).pop();
          _openNewContactSheet(context);
        },
      ),
    );
  }

  void _openScheduleReminderSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: CkColors.neutral1000.withValues(alpha: isDark ? 0.55 : 0.35),
      builder: (_) => const ScheduleReminderSheet(),
    );
  }

  /// Lets the business pick an existing client (from bookings/leads/team)
  /// that doesn't yet have a chat thread and start a conversation with them.
  void _openNewContactSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: CkColors.neutral1000.withValues(alpha: isDark ? 0.55 : 0.35),
      builder: (_) => const _NewContactSheet(),
    );
  }

  /// Opens the WhatsApp-style "create group" flow — name + multi-select
  /// contacts + share invite link.
  void _openCreateGroupSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: CkColors.neutral1000.withValues(alpha: isDark ? 0.55 : 0.35),
      builder: (_) => const CreateGroupSheet(),
    );
  }

  void _showFabMenu(BuildContext context, {bool inShell = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isBusinessMode = ref.read(userModeProvider);
    final items = <(String, IconData, VoidCallback)>[
      ('Llamada', HugeIcons.strokeRoundedCall, () => context.push('/call-history')),
      ('Agendar', HugeIcons.strokeRoundedCalendar03, () => context.push('/call-history')),
      ('Recordatorio', HugeIcons.strokeRoundedNotification01, () => _openScheduleReminderSheet(context)),
      ('Tarea', HugeIcons.strokeRoundedTask01, () {}),
      ('Chat', HugeIcons.strokeRoundedMessage01, () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const NewChatPage()),
      )),
      ('Grupo', HugeIcons.strokeRoundedUserGroup, () => _openCreateGroupSheet(context)),
      // Business-only: crea un nuevo cliente en la lista de clientes del negocio.
      if (isBusinessMode)
        ('Nuevo contacto', HugeIcons.strokeRoundedUserAdd01, () => _openNewContactSheet(context)),
    ];
    // Position the popup just above the FAB (bottom-right).
    const fabInset = 16.0;
    const fabSize = 56.0;
    // When in shell, FAB is raised 80px to clear the bottom nav.
    final fabRaise = inShell ? 80.0 : 0.0;
    final bottomPad = MediaQuery.of(context).padding.bottom +
        fabInset +
        fabSize +
        fabRaise +
        12;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (ctx, a, b) => const SizedBox.shrink(),
      transitionBuilder: (ctx, anim, _, child) {
        return Stack(
          children: [
            // Tap outside to dismiss
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.pop(ctx),
              ),
            ),
            Positioned(
              right: fabInset,
              bottom: bottomPad,
              child: ScaleTransition(
                scale: CurvedAnimation(
                  parent: anim,
                  curve: Curves.easeOutCubic,
                ),
                alignment: Alignment.bottomRight,
                child: FadeTransition(
                  opacity: anim,
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      width: 210,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? CkBnk.bnk1
                            : CkColors.neutral0,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: CkColors.neutral1000.withValues(alpha: 0.18),
                            blurRadius: 20,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (label, icon, action) in items)
                            InkWell(
                              onTap: () {
                                Navigator.pop(ctx);
                                action();
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      icon,
                                      size: 20,
                                      color: isDark
                                          ? CkColors.white70
                                          : CkColors.black87,
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      label,
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 15,
                                        fontWeight: FontWeight.w500,
                                        color: isDark
                                            ? CkColors.neutral0
                                            : CkColors.neutral1000,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _initiateCallFromChat(
    ChatConversation chat, {
    bool isVideo = false,
  }) async {
    final receiverId = (chat.contact['id'] as num?)?.toInt() ?? 0;
    if (receiverId == 0) return;
    final callId = DateTime.now().millisecondsSinceEpoch.toString();
    if (!mounted) return;
    context.push(
      '/call/$callId?isCaller=true&isVideo=$isVideo&receiverId=$receiverId',
      extra: {
        'name': chat.displayName,
        'image': chat.displayImage,
        'conversationId': chat.id,
      },
    );
  }

  Future<void> _confirmDeleteChat(ChatConversation chat) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        title: Text('Eliminar chat', style: TextStyle(fontFamily: 'GoogleSansFlex', )),
        content: Text(
          '¿Eliminar la conversación con ${chat.displayName}? Esta acción no se puede deshacer.',
          style: TextStyle(fontFamily: 'GoogleSansFlex', ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Eliminar',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await Supabase.instance.client
          .from('conversations')
          .delete()
          .eq('id', chat.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Chat eliminado')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al eliminar: $e')),
        );
      }
    }
  }

  void _showChatActionsMenu(BuildContext context, ChatConversation chat) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final items = <(String, IconData, VoidCallback, {bool danger})>[
      (
        'Llamar',
        HugeIcons.strokeRoundedCall,
        () => _initiateCallFromChat(chat, isVideo: false),
        danger: false,
      ),
      (
        'Enviar mensaje',
        HugeIcons.strokeRoundedMessage01,
        () => context.push('/chats/${chat.id}', extra: chat.displayName),
        danger: false,
      ),
      (
        'Eliminar chat',
        HugeIcons.strokeRoundedDelete03,
        () => _confirmDeleteChat(chat),
        danger: true,
      ),
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              for (final item in items)
                InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    item.$3();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          item.$2,
                          size: 22,
                          color: item.danger
                              ? CkColors.error500
                              : (isDark ? CkColors.white70 : CkColors.black87),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          item.$1,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: item.danger
                                ? CkColors.error500
                                : (isDark ? CkColors.neutral0 : CkColors.neutral1000),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Colored mini-badge that tells the user, at a glance, which kind of
  /// conversation each row is. Replaces the previous flat grey label that
  /// made every chat look identical.
  Widget _buildTypeBadge({
    required ChatConversation chat,
    required bool hasMessages,
    required bool isDark,
  }) {
    late final String label;
    late final Color accent;
    late final IconData icon;

    if (chat.isBusiness) {
      label = 'Business';
      accent = CkColors.info500; // brand blue
      icon = HugeIcons.strokeRoundedBuilding01;
    } else if (chat.isGroup) {
      label = 'Equipo interno';
      accent = CkColors.primary400; // violet
      icon = HugeIcons.strokeRoundedUserGroup;
    } else if (!hasMessages) {
      label = 'Lead nuevo';
      accent = CkColors.warning500; // amber — needs attention
      icon = HugeIcons.strokeRoundedFlash;
    } else {
      label = 'Cliente';
      accent = CkColors.success600; // green — established
      icon = HugeIcons.strokeRoundedUser;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.45 : 0.30),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: accent),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: accent,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarWithPresence({
    required ChatConversation chat,
    required String? displayImage,
    required String displayName,
    required bool isDark,
  }) {
    final onlineIds = ref.watch(onlineClientIdsProvider);
    final contactClientId =
        (chat.contact['client_id'] as num?)?.toInt() ??
            (chat.contact['id'] as num?)?.toInt();
    final isOnline =
        contactClientId != null && onlineIds.contains(contactClientId);

    return Stack(
      children: [
        ClipOval(
          child: Container(
            width: 46,
            height: 46,
            color: isDark ? CkBnk.bnk1 : CkColors.neutral200,
            child: displayImage != null
                ? CachedNetworkImage(
                    imageUrl: displayImage,
                    fit: BoxFit.cover,
                    placeholder: (ctx, url) => Container(
                      color: isDark ? CkBnk.bnk1 : CkColors.neutral200,
                    ),
                    errorWidget: (ctx, url, e) => Center(
                      child: Text(
                        displayName.isNotEmpty
                            ? displayName[0].toUpperCase()
                            : 'U',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: isDark ? CkColors.white70 : CkColors.black54,
                          fontWeight: FontWeight.w600,
                          fontSize: 17,
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      displayName.isNotEmpty
                          ? displayName[0].toUpperCase()
                          : 'U',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: isDark ? CkColors.white70 : CkColors.black54,
                        fontWeight: FontWeight.w600,
                        fontSize: 17,
                      ),
                    ),
                  ),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isOnline
                  ? CkColors.success500
                  : (isDark ? CkColors.neutral600 : CkColors.neutral400),
              border: Border.all(
                color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                width: 2,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChatList(
    AsyncValue<List<ChatConversation>> chatsAsync,
    bool isDark, {
    required bool isDesktop,
    required bool isBusinessMode,
    Widget Function()? headerBuilder,
  }) {
    final hasHeader = headerBuilder != null;

    final myClientId = ref.watch(clientIdProvider);
    return chatsAsync.when(
      data: (rawChats) {
        final query = _searchText.trim().toLowerCase();

        // Collapse duplicate rows for the same partner (can happen when an
        // older row without business_id coexists with a newer business-scoped
        // one). Keep the one with the most recent activity.
        final dedupedByPartner = <String, ChatConversation>{};
        for (final c in rawChats) {
          final pid = c.isGroup
              ? 'group:${c.id}'
              : 'client:${(c.contact['client_id'] as num?)?.toInt() ?? (c.contact['id'] as num?)?.toInt() ?? c.id}';
          final existing = dedupedByPartner[pid];
          if (existing == null ||
              c.lastActivityTime.isAfter(existing.lastActivityTime)) {
            dedupedByPartner[pid] = c;
          }
        }

        // The archive feature is not in use anymore — show every conversation
        // regardless of the `archived` flag. Old rows (e.g. conv 171) that
        // were marked archived by since-removed code stay visible. Delete is
        // the only way to remove a chat from the list now.
        final chats = dedupedByPartner.values.where((c) {
          // Defensive: never show a non-group "chat with yourself". Happens
          // when the backend hasn't been updated to identify groups (groups
          // are stored with client1=client2=myClientId and an outdated
          // backend renders them as a self-conversation).
          if (!c.isGroup) {
            final partnerClientId =
                (c.contact['client_id'] as num?)?.toInt();
            if (partnerClientId != null &&
                myClientId != null &&
                partnerClientId == myClientId) {
              return false;
            }
          }
          if (_filter == _ChatFilter.groups && !c.isGroup) return false;
          // "Todo" = solo chats 1:1; los grupos viven solo en su pestaña.
          if (_filter == _ChatFilter.all && c.isGroup) return false;
          if (_filter == _ChatFilter.unread && c.unreadCount <= 0) {
            return false;
          }
          if (_filter == _ChatFilter.favorites) {
            // Until ChatConversation gets a proper `favorite` flag, treat
            // pinned conversations as favorites so the chip is functional.
            final pinned = (c.contact['pinned'] as bool?) ??
                (c.contact['favorite'] as bool?) ??
                false;
            if (!pinned) return false;
          }
          if (query.isEmpty) return true;
          final name = c.displayName.toLowerCase();
          final lastContent =
              (c.lastMessage?['content'] as String? ?? '').toLowerCase();
          return name.contains(query) || lastContent.contains(query);
        }).toList()
          ..sort((a, b) => b.lastActivityTime.compareTo(a.lastActivityTime));
        if (chats.isEmpty) {
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              if (hasHeader) headerBuilder(),
              const SizedBox(height: 32),
              Center(
                child: Column(
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedMessage01,
                      size: 48,
                      color: CkBnk.bnk2,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      query.isEmpty
                          ? 'No conversations yet'
                          : 'Sin resultados',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        final itemCount = chats.length + (hasHeader ? 1 : 0);

        return ListView.separated(
          padding: const EdgeInsets.only(bottom: 100),
          itemCount: itemCount,
          separatorBuilder: (ctx, i) => const SizedBox.shrink(),
          itemBuilder: (context, index) {
            if (hasHeader && index == 0) {
              return headerBuilder();
            }

            final chatIndex = hasHeader ? index - 1 : index;
            final chat = chats[chatIndex];
            // "Vaciar chat" hides the last-message preview locally — the
            // chat itself stays in the list, just without the snippet, so
            // the user can still tap in to write something new.
            final clearedAt = ClearedChatsStore.get(chat.id);
            final rawLast = chat.lastMessage;
            final lastTs = rawLast?['created_at']?.toString();
            final lastMsgTime =
                lastTs != null ? DateTime.tryParse(lastTs)?.toUtc() : null;
            final isClearedSnippet = clearedAt != null &&
                lastMsgTime != null &&
                !lastMsgTime.isAfter(clearedAt);
            final lastMsg = isClearedSnippet ? null : rawLast;
            final timeStr = lastMsg != null
                ? _formatTime(lastMsg['created_at'])
                : '';

            // Unread: last message was sent to me and not yet delivered/read
            final isUnread =
                lastMsg != null &&
                lastMsg['status'] == 'sent' &&
                (lastMsg['receiver'] as num?)?.toInt() ==
                    ref.read(clientIdProvider);

            final isSelected = _selectedConversationId == chat.id;
            final displayName = chat.displayName;
            final displayImage = chat.displayImage;

            return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (isDesktop) {
                    setState(() => _selectedConversationId = chat.id);
                  } else {
                    context.push('/chats/${chat.id}', extra: displayName);
                  }
                },
                onLongPress: () => _showChatActionsMenu(context, chat),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isDesktop && isSelected
                        ? (isDark
                              ? CkColors.neutral0.withValues(alpha: 0.04)
                              : CkColors.neutral100)
                        : null,
                    border: Border(
                      bottom: BorderSide(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.05)
                            : CkColors.neutral500.withValues(alpha: 0.15),
                      ),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Avatar with online/offline presence dot
                      _buildAvatarWithPresence(
                        chat: chat,
                        displayImage: displayImage,
                        displayName: displayName,
                        isDark: isDark,
                      ),
                      const SizedBox(width: 12),
                      // Content
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Row 1: Name + time + chevron
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    displayName,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  timeStr,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    color: CkColors.neutral500,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.chevron_right,
                                  size: 16,
                                  color: CkColors.neutral400,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            // Row 2: Type badge — colored chip per kind so the
                            // list isn't a wall of grey.
                            _buildTypeBadge(
                              chat: chat,
                              hasMessages: lastMsg != null,
                              isDark: isDark,
                            ),
                            const SizedBox(height: 4),
                            // Row 3: Last message + unread badge
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _formatLastMessage(lastMsg),
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 13,
                                      fontStyle: lastMsg == null
                                          ? FontStyle.italic
                                          : FontStyle.normal,
                                      color: lastMsg == null
                                          ? (isDark
                                              ? CkColors.white38
                                              : CkColors.black38)
                                          : (chat.unreadCount > 0
                                              ? (isDark
                                                  ? CkColors.neutral0
                                                  : CkColors.black87)
                                              : (isDark
                                                  ? CkColors.neutral400
                                                  : CkColors.neutral700)),
                                      fontWeight: chat.unreadCount > 0
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (chat.unreadCount > 0) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: CkColors.info500,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '${chat.unreadCount}',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        color: CkColors.neutral0,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            );
          },
        );
      },
      loading: () => hasHeader
          ? ListView(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 10),
              children: [
                headerBuilder(),
                const SizedBox(height: 80),
                const Center(child: CircularProgressIndicator()),
              ],
            )
          : const Center(child: CircularProgressIndicator()),
      error: (err, stack) => Center(
        child: hasHeader
            ? ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 30,
                  vertical: 10,
                ),
                children: [
                  headerBuilder(),
                  Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Text(
                      'Error: $err',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: CkColors.error500),
                    ),
                  ),
                ],
              )
            : Padding(
                padding: const EdgeInsets.all(20.0),
                child: Text(
                  'Error: $err',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: CkColors.error500),
                ),
              ),
      ),
    );
  }

  String _formatTime(String dateString) {
    try {
      final date = DateTime.parse(dateString).toLocal();
      final now = DateTime.now();
      if (date.year == now.year &&
          date.month == now.month &&
          date.day == now.day) {
        return DateFormat.Hm().format(date); // HH:MM
      } else {
        // Should use a date formatter for Yesterday/Date
        return '${date.day}/${date.month}';
      }
    } catch (e) {
      return '';
    }
  }
}

/// Lists clients the business already has (bookings / leads / team) that
/// don't yet have an open conversation, so the business can start chatting
/// with them. Tapping a row creates the conversation and opens it.
class _NewContactSheet extends ConsumerStatefulWidget {
  const _NewContactSheet();

  @override
  ConsumerState<_NewContactSheet> createState() => _NewContactSheetState();
}

class _NewContactSheetState extends ConsumerState<_NewContactSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  List<Map<String, dynamic>> _candidates = const [];
  bool _loading = true;
  int? _busyClientId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final suggested = await ref
          .read(chatProvider.notifier)
          .getSuggestedUsers(filter: 'clients');

      // Drop clients that already have a chat thread with me — those are
      // already in the list, so they aren't "new contacts" anymore.
      final existingIds = <int>{};
      final existing = ref.read(chatProvider).valueOrNull ?? const [];
      for (final c in existing) {
        final cid = (c.contact['client_id'] as num?)?.toInt() ??
            (c.contact['id'] as num?)?.toInt();
        if (cid != null) existingIds.add(cid);
      }

      final seen = <int>{};
      final fresh = <Map<String, dynamic>>[];
      for (final s in suggested) {
        final cid = (s['id'] as num?)?.toInt();
        if (cid == null || cid <= 0) continue;
        if (existingIds.contains(cid)) continue;
        if (!seen.add(cid)) continue;
        fresh.add(s);
      }

      if (!mounted) return;
      setState(() {
        _candidates = fresh;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[NewContactSheet] load failed: $e');
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _candidates;
    return _candidates
        .where((c) => ((c['name'] as String?) ?? '').toLowerCase().contains(q))
        .toList();
  }

  Future<void> _addContact(Map<String, dynamic> candidate) async {
    debugPrint('[NewContactSheet] _addContact tapped: ${candidate['name']} '
        '(id=${candidate['id']})');
    final rootNav = Navigator.of(context, rootNavigator: true);
    final goRouter = GoRouter.of(context);

    setState(() => _errorMessage = null);

    final clientId = (candidate['id'] as num?)?.toInt();
    if (clientId == null) {
      setState(() => _errorMessage = 'Cliente sin ID válido');
      return;
    }
    final myClientId = ref.read(clientIdProvider);
    if (myClientId == null) {
      setState(() => _errorMessage =
          'No se pudo resolver tu cuenta. Reinicia sesión y reintenta.');
      return;
    }
    // In business mode we must include business1 so the conversation is
    // linked to my business and shows up in the business chat list.
    final myBusinessId = ref.read(businessIdProvider);

    setState(() => _busyClientId = clientId);
    debugPrint(
      '[NewContactSheet] creating conversation: '
      'client1=$myClientId client2=$clientId business1=$myBusinessId',
    );

    int? conversationId;
    String? errorDetails;
    try {
      conversationId = await ref
          .read(chatProvider.notifier)
          .getOrCreateConversation(
            client1: myClientId,
            client2: clientId,
            business1: myBusinessId,
          );
    } catch (e) {
      errorDetails = e.toString();
      debugPrint('[NewContactSheet] getOrCreateConversation error: $e');
    }

    if (!mounted) return;
    setState(() => _busyClientId = null);

    if (conversationId == null) {
      setState(() => _errorMessage = errorDetails == null
          ? 'No se pudo crear la conversación (backend devolvió null).'
          : 'Error backend: $errorDetails');
      return;
    }

    // Refresh chat list so the new thread shows up immediately.
    ref.invalidate(chatProvider);

    final name = (candidate['name'] as String?) ?? '';
    // Pop the sheet first, then push the chat on the next frame so the
    // navigator isn't still finalising the sheet removal when we push.
    rootNav.pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      goRouter.push('/chats/$conversationId', extra: name);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final subText = isDark ? CkColors.white70 : CkColors.black54;
    final list = _filtered;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        height: MediaQuery.of(context).size.height * 0.75,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(
                  children: [
                    Icon(HugeIcons.strokeRoundedUserAdd01, color: textColor),
                    const SizedBox(width: 10),
                    Text(
                      'Nuevo contacto',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Elige un cliente existente para iniciar una conversación.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subText),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.error500.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: CkColors.error500.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 18,
                          color: CkColors.error500,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 12,
                              color: CkColors.error500,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => setState(() => _errorMessage = null),
                          child: const Icon(
                            Icons.close,
                            size: 16,
                            color: CkColors.error500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.06)
                        : CkColors.neutral100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.search, size: 18, color: CkColors.neutral500),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _query = v),
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            color: textColor,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            hintText: 'Buscar por nombre',
                            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              color: CkColors.neutral500,
                            ),
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          child: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: CkColors.neutral500,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : (list.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Text(
                                _candidates.isEmpty
                                    ? 'Todos tus clientes ya están en la lista de chats.'
                                    : 'Sin resultados para "$_query"',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                              ),
                            ),
                          )
                        : ListView.builder(
                            itemCount: list.length,
                            itemBuilder: (_, i) {
                              final c = list[i];
                              final cid = (c['id'] as num?)?.toInt() ?? 0;
                              final name = (c['name'] as String?) ?? '';
                              final img = c['image'] as String?;
                              final tag = (c['tag'] as String?) ?? 'cliente';
                              final hasImg = img != null &&
                                  img.isNotEmpty &&
                                  img.startsWith('http');
                              final busy = _busyClientId == cid;
                              return ListTile(
                                leading: CircleAvatar(
                                  radius: 22,
                                  backgroundColor: CkBnk.bnk2,
                                  backgroundImage: hasImg
                                      ? CachedNetworkImageProvider(img)
                                      : null,
                                  child: !hasImg
                                      ? Text(
                                          name.isNotEmpty
                                              ? name[0].toUpperCase()
                                              : '?',
                                          style: const TextStyle(
                                              color: CkColors.neutral0),
                                        )
                                      : null,
                                ),
                                title: Text(
                                  name,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    color: textColor,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                subtitle: Text(
                                  tag == 'lead' ? 'Lead' : 'Cliente',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 12,
                                    color: CkColors.neutral500,
                                  ),
                                ),
                                trailing: busy
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : IconButton(
                                        icon: const Icon(
                                          HugeIcons.strokeRoundedAdd01,
                                          color: CkColors.info500,
                                        ),
                                        tooltip: 'Añadir contacto',
                                        onPressed: () => _addContact(c),
                                      ),
                                onTap: busy ? null : () => _addContact(c),
                              );
                            },
                          )),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// _NewChatSheet — WhatsApp-style "Nuevo chat" bottom sheet, Connek-flavoured.
// Loads the user's real Connek contacts (leads / clients / team members the
// business already knows about) and lets them start a chat with one tap.
// Also surfaces the WhatsApp shortcuts: New Group / New Contact / New
// Channel (broadcast).
// ═══════════════════════════════════════════════════════════════════════════

class _NewChatSheet extends ConsumerStatefulWidget {
  final VoidCallback onNewGroup;
  final VoidCallback onNewContact;

  const _NewChatSheet({
    required this.onNewGroup,
    required this.onNewContact,
  });

  @override
  ConsumerState<_NewChatSheet> createState() => _NewChatSheetState();
}

class _NewChatSheetState extends ConsumerState<_NewChatSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  List<Map<String, dynamic>> _contacts = const [];
  bool _loading = true;
  int? _busyClientId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadContacts() async {
    try {
      // `getSuggestedUsers` already returns leads/clients/team in Connek.
      // Doesn't filter out people you already chat with — we want to show
      // them too in the "frequent" list so the picker matches WhatsApp.
      final suggested = await ref
          .read(chatProvider.notifier)
          .getSuggestedUsers(filter: 'clients');

      final seen = <int>{};
      final fresh = <Map<String, dynamic>>[];
      for (final s in suggested) {
        final cid = (s['id'] as num?)?.toInt();
        if (cid == null || cid <= 0) continue;
        if (!seen.add(cid)) continue;
        fresh.add(s);
      }

      if (!mounted) return;
      setState(() {
        _contacts = fresh;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[NewChatSheet] load failed: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = 'No se pudieron cargar los contactos.';
      });
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _contacts;
    return _contacts.where((c) {
      final name = ((c['name'] as String?) ?? '').toLowerCase();
      final phone = ((c['phone'] as String?) ?? '').toLowerCase();
      final email = ((c['email'] as String?) ?? '').toLowerCase();
      return name.contains(q) || phone.contains(q) || email.contains(q);
    }).toList();
  }

  Future<void> _startChatWith(Map<String, dynamic> contact) async {
    final clientId = (contact['id'] as num?)?.toInt();
    if (clientId == null) return;

    final myClientId = ref.read(clientIdProvider);
    if (myClientId == null) {
      setState(() => _errorMessage =
          'No se pudo resolver tu cuenta. Reinicia sesión.');
      return;
    }
    final myBusinessId = ref.read(businessIdProvider);

    setState(() {
      _busyClientId = clientId;
      _errorMessage = null;
    });

    final rootNav = Navigator.of(context, rootNavigator: true);
    final goRouter = GoRouter.of(context);

    int? conversationId;
    try {
      conversationId = await ref
          .read(chatProvider.notifier)
          .getOrCreateConversation(
            client1: myClientId,
            client2: clientId,
            business1: myBusinessId,
          );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyClientId = null;
        _errorMessage = 'Error al iniciar el chat: $e';
      });
      return;
    }

    if (!mounted) return;
    setState(() => _busyClientId = null);

    if (conversationId == null) {
      setState(() =>
          _errorMessage = 'No se pudo crear la conversación.');
      return;
    }

    ref.invalidate(chatProvider);

    final name = (contact['name'] as String?) ?? '';
    rootNav.pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      goRouter.push('/chats/$conversationId', extra: name);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final subColor = isDark ? CkColors.white60 : CkColors.black54;
    final tileBg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final list = _filtered;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollCtrl) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 10),
                decoration: BoxDecoration(
                  color: isDark ? CkColors.white24 : CkColors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 12, 8),
                child: Row(
                  children: [
                    const SizedBox(width: 38),
                    Expanded(
                      child: Text(
                        'Nuevo chat',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.of(ctx).pop(),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tileBg,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: textColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Search
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: tileBg,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedSearch01,
                        size: 18,
                        color: subColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _query = v),
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            color: textColor,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            hintText: 'Buscar un nombre, teléfono o email',
                            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              color: subColor,
                            ),
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          child: Icon(Icons.close_rounded,
                              size: 18, color: subColor),
                        ),
                    ],
                  ),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color:
                          CkColors.error500.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: CkColors.error500
                            .withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 18,
                          color: CkColors.error500,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 12,
                              color: CkColors.error500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              // Body
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                  children: [
                    // ── Quick action tiles ──────────────────────────────
                    _action(
                      icon: HugeIcons.strokeRoundedUserGroup,
                      label: 'Nuevo grupo',
                      hint: 'Crea un grupo con tu equipo o clientes',
                      isDark: isDark,
                      onTap: widget.onNewGroup,
                    ),
                    const SizedBox(height: 6),
                    _action(
                      icon: HugeIcons.strokeRoundedUserAdd01,
                      label: 'Nuevo contacto',
                      hint: 'Agrega un cliente o lead manualmente',
                      isDark: isDark,
                      onTap: widget.onNewContact,
                    ),
                    const SizedBox(height: 6),
                    _action(
                      icon: HugeIcons.strokeRoundedMegaphone01,
                      label: 'Nuevo canal de información',
                      hint: 'Anuncios y novedades en una sola vía',
                      isDark: isDark,
                      onTap: () => _openNewChannelComingSoon(ctx),
                      accent: true,
                    ),
                    const SizedBox(height: 22),
                    // ── Contacts header ─────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: [
                          Text(
                            _query.isEmpty
                                ? 'Contactos en Connek'
                                : 'Resultados',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: subColor,
                              letterSpacing: 0.4,
                            ),
                          ),
                          const Spacer(),
                          if (!_loading)
                            Text(
                              '${list.length}',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: subColor,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    // ── Contact list ────────────────────────────────────
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else if (list.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(
                                HugeIcons.strokeRoundedUserMultiple,
                                size: 40,
                                color: subColor,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _query.isEmpty
                                    ? 'Aún no tienes contactos en Connek.'
                                    : 'Sin resultados para "$_query".',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 13,
                                  color: subColor,
                                ),
                              ),
                              if (_query.isEmpty) ...[
                                const SizedBox(height: 14),
                                _ctaInline(
                                  label: 'Agregar el primero',
                                  isDark: isDark,
                                  onTap: widget.onNewContact,
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    else
                      ...list.map(
                        (c) => _contactRow(
                          c,
                          isDark: isDark,
                          textColor: textColor,
                          subColor: subColor,
                          onTap: () => _startChatWith(c),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Sub-widgets ────────────────────────────────────────────────────────

  Widget _action({
    required IconData icon,
    required String label,
    required String hint,
    required bool isDark,
    required VoidCallback onTap,
    bool accent = false,
  }) {
    final tileBg = accent
        ? (isDark ? CkColors.primary800 : CkColors.info100)
        : (isDark ? CkBnk.bnk1 : CkColors.neutral100);
    final fg = accent
        ? (isDark ? CkColors.info300 : CkColors.info700)
        : (isDark ? CkColors.neutral0 : CkColors.neutral1000);
    final hintColor = isDark ? CkColors.white54 : CkColors.black54;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: tileBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: accent
                    ? CkColors.info500.withValues(alpha: 0.18)
                    : (isDark
                        ? CkColors.neutral0.withValues(alpha: 0.05)
                        : CkColors.neutral1000.withValues(alpha: 0.04)),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: fg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hint,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: hintColor,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              HugeIcons.strokeRoundedArrowRight01,
              size: 18,
              color: hintColor,
            ),
          ],
        ),
      ),
    );
  }

  Widget _contactRow(
    Map<String, dynamic> c, {
    required bool isDark,
    required Color textColor,
    required Color subColor,
    required VoidCallback onTap,
  }) {
    final id = (c['id'] as num?)?.toInt();
    final isBusy = _busyClientId != null && _busyClientId == id;
    final name = (c['name'] as String?) ?? 'Sin nombre';
    final imageUrl = (c['image'] as String?)?.trim();
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;
    final source = (c['source'] as String?) ?? '';
    String? sub;
    if (source == 'lead') {
      sub = 'Lead nuevo';
    } else if (source == 'team') {
      sub = 'Equipo';
    } else if (source == 'booking') {
      sub = 'Cliente';
    } else {
      final phone = (c['phone'] as String?) ?? '';
      final email = (c['email'] as String?) ?? '';
      sub = phone.isNotEmpty ? phone : (email.isNotEmpty ? email : null);
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: isBusy ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: isDark
                    ? CkColors.white12
                    : CkColors.neutral300,
                backgroundImage: hasImage
                    ? CachedNetworkImageProvider(imageUrl)
                    : null,
                child: hasImage
                    ? null
                    : Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: isDark ? CkColors.neutral0 : CkColors.black87,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                    if (sub != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: subColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isBusy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  HugeIcons.strokeRoundedMessage01,
                  size: 18,
                  color: CkColors.info500,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ctaInline({
    required String label,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [CkColors.info500, CkColors.info600],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: CkColors.neutral0,
          ),
        ),
      ),
    );
  }

  void _openNewChannelComingSoon(BuildContext ctx) {
    // Real channel creation lives behind a separate flow; for now we surface
    // a clear "coming soon" so the entry point exists in the UI but doesn't
    // dead-end to a blank page.
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    showDialog<void>(
      context: ctx,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        title: Row(
          children: [
            const Icon(
              HugeIcons.strokeRoundedMegaphone01,
              color: CkColors.info500,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Canal de información',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Pronto podrás crear canales para enviar anuncios a tus '
          'clientes y equipo en un solo flujo, sin respuestas. '
          '¿Quieres que te avisemos cuando esté listo?',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            color: isDark ? CkColors.white70 : CkColors.black87,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Más tarde'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: CkColors.info500,
              foregroundColor: CkColors.neutral0,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Avísame'),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// _ChatSearchOverlay — full-screen blurred search panel.
// Shows the previous screen behind a translucent blur, centres the search
// input, and groups live results in three card sections: Contactos,
// Mensajes, Llamadas.
// ═══════════════════════════════════════════════════════════════════════════

class _ChatSearchOverlay extends ConsumerStatefulWidget {
  final String initialQuery;
  const _ChatSearchOverlay({this.initialQuery = ''});

  @override
  ConsumerState<_ChatSearchOverlay> createState() =>
      _ChatSearchOverlayState();
}

class _ChatSearchOverlayState extends ConsumerState<_ChatSearchOverlay>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialQuery);
  late final FocusNode _focus = FocusNode();
  String _query = '';
  List<Map<String, dynamic>> _contacts = const [];
  bool _loadingContacts = true;

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
    _loadContacts();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _loadContacts() async {
    try {
      final list = await ref
          .read(chatProvider.notifier)
          .getSuggestedUsers(filter: 'clients');
      if (!mounted) return;
      setState(() {
        _contacts = list;
        _loadingContacts = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingContacts = false);
    }
  }

  void _close([String? returnQuery]) {
    Navigator.of(context).pop(returnQuery ?? _query);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final subColor = isDark ? CkColors.white60 : CkColors.black54;
    final tileBg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral1000.withValues(alpha: 0.04);

    final q = _query.trim().toLowerCase();
    final hasQuery = q.isNotEmpty;

    // ── Filter the three sections live ─────────────────────────────────
    final contacts = hasQuery
        ? _contacts.where((c) {
            final name = ((c['name'] as String?) ?? '').toLowerCase();
            final phone = ((c['phone'] as String?) ?? '').toLowerCase();
            final email = ((c['email'] as String?) ?? '').toLowerCase();
            return name.contains(q) ||
                phone.contains(q) ||
                email.contains(q);
          }).toList()
        : _contacts.take(8).toList();

    final chatsAsync = ref.watch(chatProvider);
    final messageHits = chatsAsync.maybeWhen(
      data: (rows) {
        final out = <ChatConversation>[];
        for (final c in rows) {
          if (c.archived) continue;
          final name = c.displayName.toLowerCase();
          final last = (c.lastMessage?['content'] as String? ?? '')
              .toLowerCase();
          if (hasQuery
              ? (name.contains(q) || last.contains(q))
              : c.unreadCount > 0) {
            out.add(c);
          }
        }
        out.sort((a, b) =>
            b.lastActivityTime.compareTo(a.lastActivityTime));
        return out;
      },
      orElse: () => const <ChatConversation>[],
    );

    final myClientId = ref.watch(clientIdProvider);
    final isBusinessMode = ref.watch(userModeProvider);
    final myBizId = ref.watch(businessIdProvider);
    final callsParam = (
      userId: isBusinessMode ? (myBizId ?? myClientId ?? 0) : (myClientId ?? 0),
      userType: isBusinessMode ? 'business' : 'client',
    );
    final callsAsync = (callsParam.userId == 0)
        ? const AsyncValue<List<Map<String, dynamic>>>.data(<Map<String, dynamic>>[])
        : ref.watch(callHistoryProvider(callsParam));
    final calls = callsAsync.maybeWhen(
      data: (rows) {
        if (!hasQuery) return rows.take(5).toList();
        return rows.where((r) {
          final name = ((r['name'] as String?) ?? '').toLowerCase();
          return name.contains(q);
        }).toList();
      },
      orElse: () => const <Map<String, dynamic>>[],
    );

    // The overlay is pushed via PageRouteBuilder, so there's no Scaffold or
    // Material above us. A transparent Scaffold both provides the Material
    // context that TextField + InkWell need AND lets the underlying chat
    // list show through the blur. Plain `Material(type: transparency)` was
    // not enough on the platform's hot-reload path.
    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: GestureDetector(
      // Tap on the dimmed area outside the search column closes the overlay.
      behavior: HitTestBehavior.opaque,
      onTap: _close,
      child: Stack(
        children: [
          // Blur layer — visually splits the underlying screen from the
          // search panel. The route is non-opaque so the chat list is still
          // painted underneath; we just blur it.
          Positioned.fill(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                color: CkColors.neutral1000.withValues(alpha: isDark ? 0.55 : 0.25),
              ),
            ),
          ),
          SafeArea(
            child: GestureDetector(
              // Stop tap-to-close from triggering on widgets inside the panel.
              onTap: () {},
              behavior: HitTestBehavior.opaque,
              child: Column(
                children: [
                  // ── Centred search bar + cancel ───────────────────────
                  Padding(
                    padding:
                        const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 46,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                            ),
                            decoration: BoxDecoration(
                              color: isDark ? CkBnk.bnk1
                                  : CkColors.neutral0,
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [
                                BoxShadow(
                                  color: CkColors.neutral1000
                                      .withValues(alpha: 0.18),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  HugeIcons.strokeRoundedSearch01,
                                  size: 20,
                                  color: subColor,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _ctrl,
                                    focusNode: _focus,
                                    onChanged: (v) =>
                                        setState(() => _query = v),
                                    autofocus: true,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 15,
                                      color: textColor,
                                    ),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                      border: InputBorder.none,
                                      hintText:
                                          'Buscar contactos, mensajes, llamadas',
                                      hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 14,
                                        color: subColor,
                                      ),
                                    ),
                                  ),
                                ),
                                if (_query.isNotEmpty)
                                  GestureDetector(
                                    onTap: () {
                                      _ctrl.clear();
                                      setState(() => _query = '');
                                    },
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: subColor,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        TextButton(
                          onPressed: () => _close(),
                          style: TextButton.styleFrom(
                            foregroundColor:
                                CkColors.info500,
                          ),
                          child: Text(
                            'Cancelar',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ── Visual divider that emphasises the "split" ─────────
                  Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                              .withValues(alpha: 0),
                          (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                              .withValues(alpha: 0.18),
                          (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                              .withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                  // ── Results ─────────────────────────────────────────────
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      children: [
                        _sectionCard(
                          title: 'Contactos',
                          icon: HugeIcons.strokeRoundedUserMultiple,
                          count: contacts.length,
                          isDark: isDark,
                          tileBg: tileBg,
                          textColor: textColor,
                          subColor: subColor,
                          loading: _loadingContacts,
                          emptyHint: hasQuery
                              ? 'No encontramos contactos que coincidan con "$_query".'
                              : 'Tus resultados de búsqueda aparecerán aquí.',
                          children: [
                            for (final c in contacts.take(6))
                              _searchResultRow(
                                title: (c['name'] as String?) ?? 'Sin nombre',
                                subtitle: (c['source'] as String?) ?? '',
                                imageUrl:
                                    (c['image'] as String?)?.trim() ?? '',
                                trailingIcon:
                                    HugeIcons.strokeRoundedMessage01,
                                onTap: () => _startChatWith(c),
                                textColor: textColor,
                                subColor: subColor,
                                isDark: isDark,
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _sectionCard(
                          title: 'Mensajes',
                          icon: HugeIcons.strokeRoundedMessage01,
                          count: messageHits.length,
                          isDark: isDark,
                          tileBg: tileBg,
                          textColor: textColor,
                          subColor: subColor,
                          loading: chatsAsync.isLoading,
                          emptyHint: hasQuery
                              ? 'No encontramos mensajes que coincidan con "$_query".'
                              : 'Tus resultados de búsqueda aparecerán aquí.',
                          children: [
                            for (final c in messageHits.take(6))
                              _searchResultRow(
                                title: c.displayName,
                                subtitle:
                                    _formatLastMessageContent(c.lastMessage),
                                imageUrl: (c.contact['image'] as String?) ??
                                    (c.contact['profile_url'] as String?) ??
                                    '',
                                trailingIcon:
                                    HugeIcons.strokeRoundedArrowRight01,
                                onTap: () {
                                  _close();
                                  GoRouter.of(context).push(
                                    '/chats/${c.id}',
                                    extra: c.displayName,
                                  );
                                },
                                textColor: textColor,
                                subColor: subColor,
                                isDark: isDark,
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _sectionCard(
                          title: 'Llamadas',
                          icon: HugeIcons.strokeRoundedCall,
                          count: calls.length,
                          isDark: isDark,
                          tileBg: tileBg,
                          textColor: textColor,
                          subColor: subColor,
                          loading: callsAsync.isLoading,
                          emptyHint: hasQuery
                              ? 'No encontramos llamadas que coincidan con "$_query".'
                              : 'Tus resultados de búsqueda aparecerán aquí.',
                          children: [
                            for (final r in calls.take(6))
                              _searchResultRow(
                                title:
                                    (r['name'] as String?) ?? 'Llamada',
                                subtitle:
                                    (r['type'] as String?) ?? 'Llamada',
                                imageUrl: (r['image'] as String?) ?? '',
                                trailingIcon: HugeIcons.strokeRoundedCall,
                                onTap: () {
                                  _close();
                                  GoRouter.of(context)
                                      .push('/call-history');
                                },
                                textColor: textColor,
                                subColor: subColor,
                                isDark: isDark,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  // ── Sub-widgets ────────────────────────────────────────────────────────

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required int count,
    required bool isDark,
    required Color tileBg,
    required Color textColor,
    required Color subColor,
    required bool loading,
    required String emptyHint,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.04)
            : CkColors.neutral0.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                Icon(icon, size: 18, color: CkColors.info500),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const Spacer(),
                if (!loading)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tileBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: subColor,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (children.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: Text(
                emptyHint,
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: subColor),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(children: children),
            ),
        ],
      ),
    );
  }

  Widget _searchResultRow({
    required String title,
    required String subtitle,
    required String imageUrl,
    required IconData trailingIcon,
    required VoidCallback onTap,
    required Color textColor,
    required Color subColor,
    required bool isDark,
  }) {
    final hasImg = imageUrl.isNotEmpty &&
        (imageUrl.startsWith('http://') || imageUrl.startsWith('https://'));
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: isDark
                    ? CkColors.white12
                    : CkColors.neutral300,
                backgroundImage:
                    hasImg ? CachedNetworkImageProvider(imageUrl) : null,
                child: hasImg
                    ? null
                    : Text(
                        title.isNotEmpty ? title[0].toUpperCase() : '?',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isDark ? CkColors.neutral0 : CkColors.black87,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: subColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                trailingIcon,
                size: 18,
                color: CkColors.info500,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startChatWith(Map<String, dynamic> contact) async {
    final myClientId = ref.read(clientIdProvider);
    final clientId = (contact['id'] as num?)?.toInt();
    if (myClientId == null || clientId == null) return;
    final myBizId = ref.read(businessIdProvider);
    int? convId;
    try {
      convId = await ref.read(chatProvider.notifier).getOrCreateConversation(
            client1: myClientId,
            client2: clientId,
            business1: myBizId,
          );
    } catch (_) {}
    if (!mounted || convId == null) return;
    ref.invalidate(chatProvider);
    final name = (contact['name'] as String?) ?? '';
    _close();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      GoRouter.of(context).push('/chats/$convId', extra: name);
    });
  }
}
