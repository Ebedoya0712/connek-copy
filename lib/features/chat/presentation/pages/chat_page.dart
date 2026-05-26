import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/chat/presentation/providers/chat_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../providers/chat_provider.dart';
import '../widgets/modern_chat_input.dart';
import '../widgets/message_content_view.dart';
import '../widgets/chat_background_layer.dart';
import '../widgets/typing_indicator.dart';
import '../widgets/chat_message_row.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/locale_provider.dart';
import '../../../../features/auth/providers/user_mode_provider.dart';
import '../../../../core/ui/componentes/widgets/swipe_back_wrapper.dart';
import '../../../social/models/contact_model.dart';
import 'package:connek_frontend/features/buy/services/bookmark_service.dart';
import '../../data/muted_groups.dart';
import '../../data/chat_theme.dart';
import '../../data/cleared_chats.dart';
import 'chat_theme_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ChatPage extends ConsumerStatefulWidget {
  final String chatId;
  final bool isEmbedded;

  /// Cuando se abre el chat desde una notificacion push de booking,
  /// la ruta lleva `?highlightBooking={id}`. La ChatPage scroll-eea
  /// al mensaje con esa booking compartida y le aplica un glow
  /// pulsante de 2s para que el usuario lo encuentre rapido en
  /// historiales largos.
  final String? highlightBookingId;

  const ChatPage({
    super.key,
    required this.chatId,
    this.isEmbedded = false,
    this.highlightBookingId,
  });

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final ScrollController _scrollController = ScrollController();
  SupabaseClient get _supabase => Supabase.instance.client;
  int _myClientId = 0;
  int _myBusinessId = 0;
  int? _luciAgentId;
  bool _isPartnerTyping = false;
  String? _partnerTypingName;
  String? _partnerTypingPhoto;
  StreamSubscription? _typingSubscription;
  RealtimeChannel? _typingChannel;

  // Passive Greg status listener — `/greg/ws/listen/conv_{conversationId}`
  // pushes `{status, node}` events ("thinking", "tool", "idle", …) while the
  // agents pipeline produces a reply. Drives the typing indicator label
  // ("Greg · thinking") for both sides of a 1:1 chat where Greg is active.
  WebSocketChannel? _statusWs;
  StreamSubscription? _statusWsSub;
  String _gregStatus = 'idle';
  ProviderSubscription? _statusWsListener;

  int conversationId = 0; // Class property to solve scope getter issues
  late final Stream<List<ChatMessage>> _messagesStream;
  bool _showAttachPanel = false;
  bool _isPaying = false;
  // In-chat search (toggled via the 3-dot "Buscar" option in groups). When
  // active, the AppBar shows a TextField and the message list is filtered
  // to messages whose content contains `_chatSearchQuery` (case-insensitive).
  bool _chatSearchActive = false;
  String _chatSearchQuery = '';
  final FocusNode _chatSearchFocus = FocusNode();
  final TextEditingController _chatSearchCtrl = TextEditingController();
  // Drives the "Pagar / Ver factura" entry in the + menu. Flipped to true
  // whenever we observe an invoice_request / unpaid invoice tied to this
  // conversation + user, and back to false after the user has paid.
  bool _hasPendingInvoiceForUser = false;
  // Client-mode gate for "Solicitar Factura". True only when the current
  // client has at least one lead/booking with the business on the other
  // side of this conversation. Requested by the user: "solicitar factura
  // solo si yo he solicitado algun servicio con la empresa".
  bool _hasRequestedService = false;

  // Mute toggle for group chats — drives the "Silenciar notificaciones"
  // menu label/icon and short-circuits notification chime + banner in the
  // chat provider for this conversation.
  bool _isMuted = false;

  // WhatsApp-style disappearing messages. NULL = off; otherwise messages
  // older than (now - _ephemeralSeconds) are filtered out at render time.
  int? _ephemeralSeconds;

  // Per-conversation chat theme (bubble colors + background). Local-only —
  // each user picks their own theme. Falls back to brightness-aware defaults.
  ChatTheme? _chatTheme;

  // Local "vaciar chat" cutoff. Hides messages older than this timestamp
  // for THIS device only — other participants keep seeing everything.
  DateTime? _clearedAt;

  // Cache of group member info by client_id (only populated for group chats).
  // Used to render each incoming message with the SENDER's avatar + name
  // instead of the group's avatar + name. Hydrated once per chat open.
  final Map<int, Map<String, dynamic>> _groupMembersInfo = {};

  // Audio playback for voice messages in chat
  final AudioPlayer _audioPlayer = AudioPlayer();

  /// Booking id "vivo" para el efecto pulse-glow. Arranca con el valor
  /// de `widget.highlightBookingId` cuando el chat abre desde un push,
  /// y se limpia tras 2.5s para que el glow desaparezca y la card
  /// quede como cualquier otro mensaje. Null = sin highlight.
  String? _activeHighlightBookingId;
  Timer? _highlightExpireTimer;

  @override
  void initState() {
    super.initState();
    conversationId = int.tryParse(widget.chatId) ?? 0;

    // Inicializar highlight si el chat abrio desde una push de booking.
    // Auto-clear tras 2.5s (la animacion del pulse dura 2s + buffer).
    final initialHighlight = widget.highlightBookingId;
    if (initialHighlight != null && initialHighlight.trim().isNotEmpty) {
      _activeHighlightBookingId = initialHighlight;
      _highlightExpireTimer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) {
          setState(() => _activeHighlightBookingId = null);
        }
      });
    }

    // Initialize the stream using the provider
    _messagesStream = ref
        .read(chatProvider.notifier)
        .getMessagesStream(conversationId);

    _fetchMyIds();
    _setupTypingListener();
    _setupGregStatusListener();
    _loadMuteState();
    _loadEphemeralState();
    _loadChatTheme();
    _loadClearedAt();
    _loadGroupMembersInfo();

    // Telemetry: First mark as delivered (Double Gray), then as read (Double Blue)
    _markEntireChatAsDelivered();
    _markEntireChatAsRead();
  }

  Future<void> _loadMuteState() async {
    await MutedGroups.load();
    if (!mounted) return;
    setState(() => _isMuted = MutedGroups.isMuted(conversationId));
  }

  Future<void> _loadChatTheme() async {
    await ChatThemeStore.load();
    if (!mounted) return;
    setState(() => _chatTheme = ChatThemeStore.get(conversationId));
  }

  Future<void> _loadClearedAt() async {
    await ClearedChatsStore.load();
    if (!mounted) return;
    setState(() => _clearedAt = ClearedChatsStore.get(conversationId));
  }

  /// Hydrates `_groupMembersInfo` with each member's name + avatar URL so
  /// incoming group messages can be rendered with the SENDER's identity
  /// rather than the shared group avatar/name. Best-effort — silently no-op
  /// for 1:1 chats and on errors.
  Future<void> _loadGroupMembersInfo() async {
    try {
      final convRow = await _supabase
          .from('conversations')
          .select('is_group')
          .eq('id', conversationId)
          .maybeSingle();
      if (convRow == null || convRow['is_group'] != true) return;

      final members = await _supabase
          .from('group_members')
          .select('client_id')
          .eq('conversation_id', conversationId);
      final ids = (members as List)
          .map((r) => ((r as Map)['client_id'] as num?)?.toInt())
          .whereType<int>()
          .toList();
      if (ids.isEmpty) return;

      final clients = await _supabase
          .from('client')
          .select('id, first_name, last_name, profile_url, photo_id')
          .inFilter('id', ids);
      final byId = <int, Map<String, dynamic>>{
        for (final r in (clients as List))
          ((r as Map)['id'] as num).toInt(): Map<String, dynamic>.from(r),
      };

      // Fall back to business.profile_image when neither profile_url nor
      // photo_id is set on the client row (mirrors _showGroupInfo).
      final missing = byId.entries
          .where(
            (e) =>
                (e.value['profile_url']?.toString().trim() ?? '').isEmpty &&
                (e.value['photo_id']?.toString().trim() ?? '').isEmpty,
          )
          .map((e) => e.key)
          .toList();
      if (missing.isNotEmpty) {
        try {
          final bs = await _supabase
              .from('business')
              .select('id, owner_client_id, profile_image')
              .inFilter('owner_client_id', missing);
          for (final r in (bs as List)) {
            final m = r as Map;
            final ownerId = (m['owner_client_id'] as num?)?.toInt();
            final img = (m['profile_image'] as String?)?.trim();
            if (ownerId != null &&
                img != null &&
                img.isNotEmpty &&
                byId[ownerId] != null) {
              byId[ownerId]!['business_image'] = img;
              byId[ownerId]!['business_id'] = m['id'];
            }
          }
        } catch (_) {
          /* best-effort */
        }
      }

      // Pre-resolve a display name + a final avatar URL per member so the
      // hot path in itemBuilder is just a Map lookup.
      for (final entry in byId.entries) {
        final c = entry.value;
        final name = '${c['first_name'] ?? ''} ${c['last_name'] ?? ''}'.trim();
        final pu = c['profile_url']?.toString().trim();
        final pid = c['photo_id']?.toString().trim();
        final raw = (pu != null && pu.isNotEmpty)
            ? pu
            : (pid != null && pid.isNotEmpty ? pid : null);
        final bizImg = c['business_image']?.toString().trim();
        final businessId = (c['business_id'] as num?)?.toInt();
        final avatar =
            _resolveAvatarUrl(raw, 'client', entry.key) ??
            _resolveAvatarUrl(bizImg, 'business', businessId);
        c['_display_name'] = name.isEmpty ? 'Miembro' : name;
        c['_avatar_url'] = avatar;
      }

      if (!mounted) return;
      setState(() {
        _groupMembersInfo
          ..clear()
          ..addAll(byId);
      });
    } catch (e) {
      debugPrint('[chat_page] _loadGroupMembersInfo failed: $e');
    }
  }

  /// Bottom sheet that lists every other group member; tapping one starts
  /// a 1:1 audio/video call against that contact. Real mesh group calls
  /// (everyone-to-everyone) would need extra signaling work — this
  /// covers the common WhatsApp-style "call someone in this group" flow
  /// without blocking on that.
  Future<void> _pickGroupMemberToCall({required bool isVideo}) async {
    // Hydrate on demand if the cache is empty (e.g. user tapped before
    // _loadGroupMembersInfo settled).
    if (_groupMembersInfo.isEmpty) {
      await _loadGroupMembersInfo();
    }
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final candidates = _groupMembersInfo.entries
        .where((e) => e.key != _myClientId)
        .toList();
    if (candidates.isEmpty) {
      _snack('No hay miembros para llamar');
      return;
    }

    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral500.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Row(
                children: [
                  Icon(
                    isVideo ? Icons.videocam_outlined : Icons.call_outlined,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isVideo ? 'Videollamada' : 'Llamada',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                ],
              ),
            ),
            ...candidates.map((entry) {
              final c = entry.value;
              final name = c['_display_name']?.toString() ?? 'Miembro';
              final avatar = c['_avatar_url']?.toString();
              final hasImg = avatar != null && avatar.startsWith('http');
              return ListTile(
                leading: CircleAvatar(
                  radius: 22,
                  backgroundColor: CkBnk.bnk2,
                  backgroundImage: hasImg
                      ? CachedNetworkImageProvider(avatar)
                      : null,
                  child: !hasImg
                      ? Text(
                          name.isNotEmpty ? name[0].toUpperCase() : '?',
                          style: const TextStyle(color: CkColors.neutral0),
                        )
                      : null,
                ),
                title: Text(
                  name,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                trailing: Icon(
                  isVideo ? Icons.videocam_outlined : Icons.call_outlined,
                  color: CkColors.info500,
                ),
                onTap: () => Navigator.pop(ctx, entry.key),
              );
            }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (picked == null || !mounted) return;
    await _initiateCall({'id': picked, 'is_business': false}, isVideo: isVideo);
  }

  /// Resolves a raw avatar field (full URL, storage path, or bare filename)
  /// to a public URL the renderer can display. Mirrors the resolution that
  /// _showGroupInfo's member list does so avatars look consistent across
  /// the group menu and the kick-member sheet.
  String? _resolveAvatarUrl(String? value, String bucket, int? prefix) {
    if (value == null || value.isEmpty) return null;
    if (value.startsWith('http')) return value;
    final path = value.contains('/') ? value : '${prefix ?? ''}/$value';
    try {
      return _supabase.storage.from(bucket).getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }

  /// Bottom-sheet "Más" menu for the group 3-dot menu. Shows:
  ///   - Vaciar chat       (local-only — only the current device hides msgs)
  ///   - Añadir contacto   (opens the existing contact picker)
  ///   - Eliminar miembro  (admin-only; lists members for one-tap kick)
  ///   - Salir del grupo   (deletes my group_members row)
  Future<void> _showGroupMoreMenu() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral1000;

    // Resolve admin status: the conversation creator (`client1`) is the
    // group admin per the 20260424_group_chats.sql migration.
    bool isAdmin = false;
    try {
      final row = await _supabase
          .from('conversations')
          .select('client1')
          .eq('id', conversationId)
          .maybeSingle();
      final creatorId = (row?['client1'] as num?)?.toInt();
      isAdmin = creatorId != null && creatorId == _myClientId;
    } catch (e) {
      debugPrint('[group_more] admin check failed: $e');
    }

    if (!mounted) return;
    await showModalBottomSheet<void>(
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
              _moreMenuItem(
                ctx: ctx,
                icon: Icons.cleaning_services_outlined,
                label: 'Vaciar chat',
                color: fg,
                onTap: _vaciarChat,
              ),
              if (isAdmin)
                _moreMenuItem(
                  ctx: ctx,
                  icon: Icons.person_add_alt_1_outlined,
                  label: 'Añadir contacto',
                  color: fg,
                  onTap: _addGroupMember,
                ),
              if (isAdmin)
                _moreMenuItem(
                  ctx: ctx,
                  icon: Icons.person_remove_outlined,
                  label: 'Eliminar a alguien del grupo',
                  color: fg,
                  onTap: _removeGroupMember,
                ),
              _moreMenuItem(
                ctx: ctx,
                icon: Icons.logout,
                label: 'Salir del grupo',
                color: CkColors.error500,
                onTap: _leaveGroup,
              ),
              if (isAdmin)
                _moreMenuItem(
                  ctx: ctx,
                  icon: Icons.delete_forever_outlined,
                  label: 'Eliminar grupo',
                  color: CkColors.error500,
                  onTap: _deleteGroup,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _moreMenuItem({
    required BuildContext ctx,
    required IconData icon,
    required String label,
    required Color color,
    required Future<void> Function() onTap,
  }) {
    return InkWell(
      onTap: () async {
        Navigator.pop(ctx);
        await onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(width: 16),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _vaciarChat() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        title: Text('Vaciar chat', style: TextStyle(fontFamily: 'GoogleSansFlex', )),
        content: Text(
          'Los mensajes se ocultarán solo en este dispositivo. Los demás miembros del grupo seguirán viendo todo el historial.',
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
              'Vaciar',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final now = DateTime.now().toUtc();
    await ClearedChatsStore.clearAt(conversationId, now);
    if (!mounted) return;
    setState(() => _clearedAt = now);
    _snack('Chat vaciado para ti');
  }

  /// Lists members and inserts the picked one into group_members.
  Future<void> _addGroupMember() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Pull contacts that aren't already in the group.
    List<Map<String, dynamic>> existing = const [];
    try {
      final r = await _supabase
          .from('group_members')
          .select('client_id')
          .eq('conversation_id', conversationId);
      existing = (r as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (e) {
      debugPrint('[group_more] members fetch failed: $e');
    }
    final already = existing
        .map((m) => (m['client_id'] as num?)?.toInt())
        .whereType<int>()
        .toSet();

    List<Map<String, dynamic>> candidates = const [];
    try {
      final list = await ref
          .read(chatProvider.notifier)
          .getSuggestedUsers(filter: 'all');
      candidates = list.where((c) {
        final cid = (c['id'] as num?)?.toInt();
        return cid != null && !already.contains(cid);
      }).toList();
    } catch (e) {
      debugPrint('[group_more] candidates fetch failed: $e');
    }

    if (!mounted) return;
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (_, scrollCtrl) => SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Añadir contacto al grupo',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                ),
              ),
              if (candidates.isEmpty)
                const Expanded(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No hay contactos disponibles para añadir'),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: candidates.length,
                    itemBuilder: (_, i) {
                      final c = candidates[i];
                      final name = (c['name'] as String?) ?? '';
                      final img = c['image'] as String?;
                      final hasImg = img != null && img.startsWith('http');
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 22,
                          backgroundColor: CkBnk.bnk2,
                          backgroundImage: hasImg
                              ? CachedNetworkImageProvider(img)
                              : null,
                          child: !hasImg
                              ? Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                                  style: const TextStyle(color: CkColors.neutral0),
                                )
                              : null,
                        ),
                        title: Text(
                          name,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        onTap: () => Navigator.pop(ctx, c),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (picked == null) return;
    final addClientId = (picked['id'] as num?)?.toInt();
    if (addClientId == null) return;
    try {
      await _supabase.from('group_members').insert({
        'conversation_id': conversationId,
        'client_id': addClientId,
        'role': 'member',
      });
      if (!mounted) return;
      _snack('${picked['name'] ?? 'Contacto'} añadido al grupo');
    } catch (e) {
      if (!mounted) return;
      _snack('No se pudo añadir: $e');
    }
  }

  /// Admin-only: pick a non-self member and remove their group_members row.
  Future<void> _removeGroupMember() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    List<Map<String, dynamic>> members = const [];
    try {
      final res = await _supabase
          .from('group_members')
          .select('client_id, role')
          .eq('conversation_id', conversationId);
      members = (res as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((m) => (m['client_id'] as num?)?.toInt() != _myClientId)
          .toList();
      // Hydrate each row with the matching `client` record (the embedded
      // join is unreliable on some PostgREST setups — see _showGroupInfo).
      final ids = members
          .map((m) => (m['client_id'] as num?)?.toInt())
          .whereType<int>()
          .toList();
      if (ids.isNotEmpty) {
        final cs = await _supabase
            .from('client')
            .select('id, first_name, last_name, profile_url, photo_id')
            .inFilter('id', ids);
        final byId = <int, Map<String, dynamic>>{
          for (final r in (cs as List))
            ((r as Map)['id'] as num).toInt(): Map<String, dynamic>.from(r),
        };
        // Fallback to business profile_image when neither field is set.
        final missing = byId.entries
            .where(
              (e) =>
                  (e.value['profile_url']?.toString().trim() ?? '').isEmpty &&
                  (e.value['photo_id']?.toString().trim() ?? '').isEmpty,
            )
            .map((e) => e.key)
            .toList();
        if (missing.isNotEmpty) {
          try {
            final bs = await _supabase
                .from('business')
                .select('id, owner_client_id, profile_image')
                .inFilter('owner_client_id', missing);
            for (final r in (bs as List)) {
              final ownerId = ((r as Map)['owner_client_id'] as num?)?.toInt();
              final img = (r['profile_image'] as String?)?.trim();
              if (ownerId != null &&
                  img != null &&
                  img.isNotEmpty &&
                  byId[ownerId] != null) {
                byId[ownerId]!['business_image'] = img;
                byId[ownerId]!['business_id'] = r['id'];
              }
            }
          } catch (_) {
            /* fallback is best-effort */
          }
        }
        for (final m in members) {
          final cid = (m['client_id'] as num?)?.toInt();
          if (cid != null) m['client'] = byId[cid];
        }
      }
    } catch (e) {
      debugPrint('[group_more] member list failed: $e');
    }

    if (!mounted) return;
    if (members.isEmpty) {
      _snack('No hay miembros para eliminar');
      return;
    }

    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral500.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Eliminar miembro',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
              ),
            ),
            ...members.map((m) {
              final c = m['client'] as Map?;
              final first = c?['first_name']?.toString() ?? '';
              final last = c?['last_name']?.toString() ?? '';
              final name = '$first $last'.trim();
              final clientId = (c?['id'] as num?)?.toInt();
              // Resolve in the same order as _showGroupInfo:
              //   profile_url → photo_id → business.profile_image → letter
              final pu = c?['profile_url']?.toString().trim();
              final pid = c?['photo_id']?.toString().trim();
              final raw = (pu != null && pu.isNotEmpty)
                  ? pu
                  : (pid != null && pid.isNotEmpty ? pid : null);
              final bizImg = c?['business_image']?.toString().trim();
              final businessId = (c?['business_id'] as num?)?.toInt();
              final avatarUrl =
                  _resolveAvatarUrl(raw, 'client', clientId) ??
                  _resolveAvatarUrl(bizImg, 'business', businessId);
              final hasImg = avatarUrl != null && avatarUrl.startsWith('http');
              return ListTile(
                leading: CircleAvatar(
                  radius: 22,
                  backgroundColor: CkBnk.bnk2,
                  backgroundImage: hasImg
                      ? CachedNetworkImageProvider(avatarUrl)
                      : null,
                  child: !hasImg
                      ? Text(
                          name.isNotEmpty ? name[0].toUpperCase() : '?',
                          style: const TextStyle(color: CkColors.neutral0),
                        )
                      : null,
                ),
                title: Text(
                  name.isEmpty ? 'Miembro' : name,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                trailing: const Icon(
                  Icons.person_remove,
                  color: CkColors.error500,
                  size: 20,
                ),
                onTap: () => Navigator.pop(ctx, m),
              );
            }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (picked == null) return;
    final cid = (picked['client_id'] as num?)?.toInt();
    if (cid == null) return;
    try {
      await _supabase
          .from('group_members')
          .delete()
          .eq('conversation_id', conversationId)
          .eq('client_id', cid);
      if (!mounted) return;
      _snack('Miembro eliminado del grupo');
    } catch (e) {
      if (!mounted) return;
      _snack('No se pudo eliminar: $e');
    }
  }

  /// Admin-only: deletes the conversation row. The FK cascade on
  /// group_members.conversation_id (see 20260424_group_chats.sql) wipes
  /// every member in the same transaction, and the messages table is
  /// dropped along with it. Irreversible — confirmation required.
  Future<void> _deleteGroup() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        title: Text('Eliminar grupo', style: TextStyle(fontFamily: 'GoogleSansFlex', )),
        content: Text(
          'Si eliminas este grupo, todos los integrantes serán removidos y se borrará el historial del chat. Esta acción no se puede deshacer.',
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
              'Eliminar grupo',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _supabase.from('conversations').delete().eq('id', conversationId);
      ref.invalidate(chatProvider);
      if (!mounted) return;
      _snack('Grupo eliminado');
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        context.go('/chats');
      }
    } catch (e) {
      if (!mounted) return;
      _snack('No se pudo eliminar el grupo: $e');
    }
  }

  /// Drops my group_members row and pops back to the chat list.
  Future<void> _leaveGroup() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        title: Text('Salir del grupo', style: TextStyle(fontFamily: 'GoogleSansFlex', )),
        content: Text(
          'Dejarás de recibir mensajes de este grupo. Tendrás que pedir el enlace de invitación para volver a entrar.',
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
              'Salir',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (_myClientId == 0) {
      _snack('No se pudo resolver tu cuenta');
      return;
    }
    try {
      await _supabase
          .from('group_members')
          .delete()
          .eq('conversation_id', conversationId)
          .eq('client_id', _myClientId);
      ref.invalidate(chatProvider);
      if (!mounted) return;
      _snack('Saliste del grupo');
      // Back out of the chat — the chat list will re-fetch and hide it.
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        context.go('/chats');
      }
    } catch (e) {
      if (!mounted) return;
      _snack('No se pudo salir: $e');
    }
  }

  Future<void> _openChatThemePage() async {
    final brightness = Theme.of(context).brightness;
    final initial = _chatTheme ?? ChatTheme.defaultFor(brightness);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ChatThemePage(conversationId: conversationId, initial: initial),
      ),
    );
    if (!mounted) return;
    setState(() => _chatTheme = ChatThemeStore.get(conversationId));
  }

  Future<void> _loadEphemeralState() async {
    try {
      final res = await _supabase
          .from('conversations')
          .select('ephemeral_seconds')
          .eq('id', conversationId)
          .maybeSingle();
      if (!mounted) return;
      setState(
        () => _ephemeralSeconds = (res?['ephemeral_seconds'] as num?)?.toInt(),
      );
    } catch (e) {
      debugPrint('[chat_page] _loadEphemeralState failed: $e');
    }
  }

  /// WhatsApp-style picker for the disappearing-message TTL. Persists the
  /// chosen value (or null = Off) on `conversations.ephemeral_seconds` so it
  /// applies to every member of the group.
  Future<void> _openEphemeralPicker() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final options = <(String, int?)>[
      ('Desactivado', null),
      ('24 horas', 24 * 3600),
      ('7 días', 7 * 24 * 3600),
      ('90 días', 90 * 24 * 3600),
    ];
    final picked = await showModalBottomSheet<int?>(
      context: context,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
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
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      color: isDark ? CkColors.white70 : CkColors.black87,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Mensajes temporales',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Los mensajes nuevos desaparecerán de este chat después '
                  'del tiempo seleccionado.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: isDark ? CkColors.white60 : CkColors.black54,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final (label, seconds) in options)
                RadioListTile<int?>(
                  value: seconds,
                  groupValue: _ephemeralSeconds,
                  onChanged: (v) => Navigator.pop(ctx, v),
                  activeColor: CkColors.info500,
                  title: Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 15,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    // showModalBottomSheet returns null when dismissed without a tap, so
    // distinguish "tapped Desactivado (null)" from "dismissed" by comparing
    // to the previous value before deciding whether to persist.
    final dismissed = picked == null && _ephemeralSeconds == null;
    if (dismissed) return;
    try {
      await _supabase
          .from('conversations')
          .update({'ephemeral_seconds': picked})
          .eq('id', conversationId);
      if (!mounted) return;
      setState(() => _ephemeralSeconds = picked);
      _snack(
        picked == null
            ? 'Mensajes temporales: desactivados'
            : 'Mensajes temporales: ${_ephemeralLabel(picked)}',
      );
    } catch (e) {
      _snack('No se pudo actualizar: $e');
    }
  }

  String _ephemeralLabel(int seconds) {
    if (seconds >= 24 * 3600 && seconds % (24 * 3600) == 0) {
      final days = seconds ~/ (24 * 3600);
      return days == 1 ? '24 horas' : '$days días';
    }
    final hours = seconds ~/ 3600;
    return '$hours h';
  }

  void _markEntireChatAsDelivered() {
    final conversationId = int.tryParse(widget.chatId) ?? 0;
    if (conversationId > 0) {
      ref.read(chatProvider.notifier).markAsDeliveredBatch(conversationId);
    }
  }

  void _markEntireChatAsRead() {
    final conversationId = int.tryParse(widget.chatId) ?? 0;
    if (conversationId > 0) {
      ref.read(chatProvider.notifier).markAsReadBatch(conversationId);
    }
  }

  void _setupTypingListener() {
    final conversationId = int.tryParse(widget.chatId) ?? 0;
    _typingChannel = _supabase.channel('chat:$conversationId');

    _typingChannel!
        .onBroadcast(
          event: 'typing',
          callback: (payload) {
            final isTyping = payload['isTyping'] as bool? ?? false;
            final senderUserId = payload['userId']
                ?.toString()
                .trim()
                .toLowerCase();
            final myUserId = _supabase.auth.currentUser?.id
                .toString()
                .trim()
                .toLowerCase();
            final senderPhoto = payload['userPhoto']?.toString();
            final senderName = payload['userName']?.toString();

            // Only show if the signal is DEFINITELY NOT from me
            bool isMe = (senderUserId != null && senderUserId == myUserId);

            if (isMe) {
              debugPrint('📥 [Chat] Signal filtered: IsMe');
              return;
            }

            if (mounted) {
              debugPrint(
                '✅ [Chat] UPDATING UI: isPartnerTyping=$isTyping, name=$senderName',
              );
              setState(() {
                _isPartnerTyping = isTyping;
                _partnerTypingPhoto = senderPhoto;
                if (senderName != null) _partnerTypingName = senderName;
              });
            }
          },
        )
        .subscribe((status, [error]) {
          debugPrint(
            '📡 [Chat] Subscription Status: $status${error != null ? " Error: $error" : ""}',
          );
          if (status == RealtimeSubscribeStatus.subscribed) {
            debugPrint('✅ [Chat] Ready for real-time typing events');
          }
        });
  }

  void _sendTypingStatus(bool isTyping) {
    final user = _supabase.auth.currentUser;
    if (user == null || _typingChannel == null) return;

    // We include our profile data so the receiver can show our photo and name
    final profile = ref.read(profileProvider).value;
    final myPhoto =
        profile?.photoId ?? ref.read(activeBusinessProvider)?.profileImage;
    final myName = profile != null
        ? "${profile.firstName} ${profile.lastName}"
        : null;

    _typingChannel!.sendBroadcastMessage(
      event: 'typing',
      payload: {
        'isTyping': isTyping,
        'userId': user.id,
        'userPhoto': myPhoto,
        'userName': myName,
      },
    );
  }

  Future<void> _fetchMyIds() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    try {
      // Use centralized accounts provider first (most reliable)
      final accounts = ref.read(accountsProvider).valueOrNull;
      if (accounts != null) {
        if (mounted) {
          setState(() {
            _myClientId = accounts.clientId;
            if (accounts.businessId != null)
              _myBusinessId = accounts.businessId!;
          });
        }
      } else {
        // Fallback: direct Supabase query
        final res = await _supabase
            .from('client')
            .select('id')
            .eq('user_id', user.id)
            .maybeSingle();
        if (res != null && mounted) {
          setState(() => _myClientId = res['id']);
        }
      }

      // If businessId still 0, try direct query as fallback
      if (_myBusinessId == 0) {
        final busRes = await _supabase
            .from('business')
            .select('id')
            .eq('owner_user', user.id)
            .maybeSingle();

        if (busRes != null && mounted) {
          final bId = busRes['id'] as int;
          setState(() => _myBusinessId = bId);
        }
      }

      // Once we know who I am, figure out whether I (as a client) have
      // actually requested a service from the business on the other side
      // of this chat. Drives the "Solicitar Factura" entry visibility.
      _refreshHasRequestedService();

      if (_myBusinessId != 0) {
        final bId = _myBusinessId;
        // Load Luci agent if configured
        _supabase
            .from('luci_agents')
            .select('id')
            .eq('business_id', bId)
            .eq('active', true)
            .maybeSingle()
            .then((r) {
              if (r != null && mounted) {
                setState(() => _luciAgentId = (r['id'] as num).toInt());
              }
            });
        // NOTE: Greg used to be force-activated on every chat open here.
        // That overrode the user's toggle and kept resetting bot_active
        // to true behind their back, so we removed it. Greg now respects
        // whatever the DB row says — the empresario flips it on/off
        // explicitly via the Greg-avatar toggle next to the "+" pill.
      }
    } catch (e) {
      debugPrint('Error fetching my IDs: $e');
    }
  }

  // Subscribe to chatProvider changes so the Greg status WS connects when
  // botActive flips on (and disconnects when it flips off, when the chat is a
  // group, or when the conversation isn't yet loaded). The agents service
  // publishes `{status, node}` frames to `/greg/ws/listen/conv_{id}`; we read
  // them here purely to drive the typing indicator label.
  void _setupGregStatusListener() {
    _statusWsListener = ref.listenManual<AsyncValue<List<ChatConversation>>>(
      chatProvider,
      (_, __) => _syncStatusWsForCurrentChat(),
      fireImmediately: true,
    );
  }

  void _syncStatusWsForCurrentChat() {
    if (!mounted) return;
    final chats = ref.read(chatProvider).asData?.value ?? const [];
    final chat = chats.firstWhere(
      (c) => c.id == conversationId,
      orElse: () =>
          ChatConversation(id: 0, contact: {}, createdAt: DateTime.now()),
    );
    final shouldListen =
        chat.id != 0 && chat.botActive && !chat.isGroup && conversationId > 0;

    if (shouldListen && _statusWs == null) {
      // Greg lives on the business side of the chat. If the partner is a
      // business, that's their id; otherwise this user is the business owner
      // and we use _myBusinessId.
      final partnerBizId =
          (chat.contact['business_id'] as num?)?.toInt() ?? 0;
      final bizId = partnerBizId > 0 ? partnerBizId : _myBusinessId;
      _connectStatusWebSocket(bizId);
    } else if (!shouldListen && _statusWs != null) {
      _disconnectStatusWs();
    }
  }

  /// Subscribe to `/greg/ws/listen/conv_{conversationId}` for `{status, node}`
  /// events. Receive-only; the page never sends on this channel.
  void _connectStatusWebSocket(int bizId) {
    final baseUrl = ApiConfig.baseUrl;
    final wsUrl = baseUrl
        .replaceFirst('https://', 'wss://')
        .replaceFirst('http://', 'ws://');

    // Pass business_id so the agents-side proxy can attach the per-business
    // API key. Missing it is a warning during rollout; once enforcement is on
    // the backend, the WS will be rejected without it.
    final qs = bizId > 0 ? '?business_id=$bizId' : '';
    if (bizId <= 0) {
      debugPrint(
          '[ChatPage] WARNING: connecting Greg status WS without business_id '
          '(conv=$conversationId) — auth will fail once enforced');
    }
    final uri =
        Uri.parse('$wsUrl/greg/ws/listen/conv_$conversationId$qs');

    debugPrint('[ChatPage] Connecting Greg status WS to $uri');

    try {
      _statusWs = WebSocketChannel.connect(uri);
      _statusWs!.ready.then((_) {
        debugPrint('[ChatPage] Greg status WS ready (handshake OK)');
      }).catchError((e) {
        debugPrint('[ChatPage] Greg status WS handshake failed: $e');
      });
      _statusWsSub = _statusWs!.stream.listen(
        (raw) {
          if (!mounted) return;
          try {
            final data = jsonDecode(raw as String) as Map<String, dynamic>;
            final status = data['status'] as String?;
            if (status != null && status != _gregStatus) {
              setState(() => _gregStatus = status);
              debugPrint(
                  '[ChatPage] Greg status=$status node=${data['node']}');
            }
          } catch (e) {
            debugPrint('[ChatPage] Greg status WS parse error: $e');
          }
        },
        onError: (e) => debugPrint('[ChatPage] Greg status WS error: $e'),
        onDone: () => debugPrint('[ChatPage] Greg status WS closed'),
      );
    } catch (e) {
      debugPrint('[ChatPage] Greg status WS connect error: $e');
      _statusWs = null;
    }
  }

  void _disconnectStatusWs() {
    _statusWsSub?.cancel();
    _statusWsSub = null;
    _statusWs?.sink.close();
    _statusWs = null;
    if (mounted && _gregStatus != 'idle') {
      setState(() => _gregStatus = 'idle');
    } else {
      _gregStatus = 'idle';
    }
  }

  @override
  void dispose() {
    _highlightExpireTimer?.cancel();
    _scrollController.dispose();
    _typingChannel?.unsubscribe();
    _statusWsListener?.close();
    _statusWsSub?.cancel();
    _statusWs?.sink.close();
    _audioPlayer.dispose();
    _chatSearchFocus.dispose();
    _chatSearchCtrl.dispose();
    super.dispose();
  }

  // ── Chat Action helpers for the 3-dot menu ──────────────────────────────
  void _sendChatAction(String jsonContent) {
    final conversationId = int.tryParse(widget.chatId) ?? 0;
    ref
        .read(chatProvider.notifier)
        .sendMessage(conversationId, jsonContent, contentType: 'chat_action');
    Future.delayed(const Duration(milliseconds: 100), _scrollToBottom);
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 14,
            color: CkColors.neutral0,
            fontWeight: FontWeight.w500,
          ),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: CkColors.info500,
        elevation: 4,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  void _closePanel() => setState(() => _showAttachPanel = false);

  // ── Group chat menu (WhatsApp-style) ─────────────────────────────────────

  /// Items shown in the 3-dot menu when this conversation is a group.
  List<PopupMenuEntry<String>> _buildGroupMenuItems(bool isDark) {
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final iconColor = isDark ? CkColors.white70 : CkColors.black87;
    PopupMenuItem<String> item(String value, IconData icon, String label) {
      return PopupMenuItem<String>(
        value: value,
        child: Row(
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(color: fg, fontSize: 15)),
          ],
        ),
      );
    }

    return [
      item('group_info', Icons.info_outline, 'Info. del grupo'),
      item('group_files', Icons.folder_outlined, 'Archivos del grupo'),
      item('group_search', Icons.search, 'Buscar'),
      item(
        'group_mute',
        _isMuted
            ? Icons.notifications_active_outlined
            : Icons.notifications_off_outlined,
        _isMuted ? 'Activar notificaciones' : 'Silenciar notificaciones',
      ),
      item('group_ephemeral', Icons.timer_outlined, 'Mensajes temporales'),
      item('group_theme', Icons.palette_outlined, 'Tema del chat'),
      item('group_more', Icons.more_horiz, 'Más'),
    ];
  }

  /// Bottom-sheet info card for the current group (name, image, invite link).
  /// Full-height bottom sheet that mimics WhatsApp's group-info screen:
  /// avatar, name, member count, quick actions (call/video/add/search),
  /// description, creation info, and the member list with admin badges.
  Future<void> _showGroupInfo() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Map<String, dynamic>? groupRow;
    List<Map<String, dynamic>> members = const [];
    String? creatorName;
    DateTime? createdAt;
    try {
      final res = await _supabase
          .from('conversations')
          .select(
            'id, group_name, group_image, group_description, invite_token, '
            'created_at, client1, client1_data:client1(id, first_name, last_name, profile_url)',
          )
          .eq('id', conversationId)
          .maybeSingle();
      groupRow = res == null ? null : Map<String, dynamic>.from(res);
      if (groupRow != null) {
        final c1 = groupRow['client1_data'];
        if (c1 is Map) {
          creatorName =
              ((c1['first_name'] ?? '').toString() +
                      ' ' +
                      (c1['last_name'] ?? '').toString())
                  .trim();
        }
        final ts = groupRow['created_at']?.toString();
        if (ts != null) createdAt = DateTime.tryParse(ts);
      }
      final m = await _supabase
          .from('group_members')
          .select('role, joined_at, client_id')
          .eq('conversation_id', conversationId)
          .order('role', ascending: true)
          .order('joined_at', ascending: true);
      members = (m as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();
      // Hydrate each member with its `client` row in a separate query —
      // the FK embed `client:client_id(...)` was returning null in some
      // PostgREST setups (cache lag / RLS); the explicit join below is
      // robust and only adds one extra round-trip.
      final clientIds = members
          .map((r) => (r['client_id'] as num?)?.toInt())
          .whereType<int>()
          .toSet()
          .toList();
      if (clientIds.isNotEmpty) {
        try {
          // Fetch BOTH `profile_url` (used by some flows) and `photo_id`
          // (used by ProfileRepository when uploading from settings — this
          // is where the user's own avatar actually lives). Coalesce to a
          // single `profile_url` field so the render path stays simple.
          final cs = await _supabase
              .from('client')
              .select('id, first_name, last_name, profile_url, photo_id')
              .inFilter('id', clientIds);
          final byId = <int, Map<String, dynamic>>{
            for (final r in (cs as List))
              ((r as Map)['id'] as num).toInt(): Map<String, dynamic>.from(r),
          };

          // Coalesce: if profile_url is empty but photo_id is set, use it.
          for (final entry in byId.entries) {
            final m = entry.value;
            final pu = m['profile_url']?.toString().trim() ?? '';
            final pid = m['photo_id']?.toString().trim() ?? '';
            if (pu.isEmpty && pid.isNotEmpty) {
              m['profile_url'] = pid;
            }
          }

          // Fallback: when both `profile_url` and `photo_id` are empty,
          // fetch the business this user owns (if any) and use its
          // profile_image — that's the photo the chat list shows.
          final missingPhotoIds = byId.entries
              .where(
                (e) =>
                    (e.value['profile_url']?.toString().trim() ?? '').isEmpty,
              )
              .map((e) => e.key)
              .toList();
          if (missingPhotoIds.isNotEmpty) {
            debugPrint(
              '[GroupInfo] business fallback for clients without profile_url: $missingPhotoIds',
            );
            try {
              final bs = await _supabase
                  .from('business')
                  .select('id, owner_client_id, profile_image')
                  .inFilter('owner_client_id', missingPhotoIds);
              debugPrint(
                '[GroupInfo] business query returned ${(bs as List).length} row(s)',
              );
              for (final r in bs) {
                debugPrint('[GroupInfo]   biz row: $r');
                final ownerId = ((r as Map)['owner_client_id'] as num?)
                    ?.toInt();
                final img = (r['profile_image'] as String?)?.trim();
                if (ownerId != null &&
                    img != null &&
                    img.isNotEmpty &&
                    byId[ownerId] != null) {
                  byId[ownerId]!['business_image'] = img;
                  byId[ownerId]!['business_id'] = r['id'];
                }
              }
            } catch (e) {
              debugPrint('[GroupInfo] business fallback failed: $e');
            }
          }

          for (final mm in members) {
            final cid = (mm['client_id'] as num?)?.toInt();
            if (cid != null) mm['client'] = byId[cid];
          }
        } catch (e) {
          debugPrint('[GroupInfo] client hydrate failed: $e');
        }
      }
      for (final mm in members) {
        debugPrint('[GroupInfo] member raw: $mm');
      }
    } catch (e) {
      debugPrint('[GroupInfo] fetch failed: $e');
    }
    if (!mounted) return;

    final name = groupRow?['group_name']?.toString() ?? 'Grupo';
    final image = groupRow?['group_image']?.toString();
    final description = groupRow?['group_description']?.toString() ?? '';
    final token = groupRow?['invite_token']?.toString();
    final inviteUrl = token == null ? null : 'https://connek.app/join/$token';
    final memberCount = members.length;

    String formatDate(DateTime? d) {
      if (d == null) return '';
      final dd = d.day.toString().padLeft(2, '0');
      final mm = d.month.toString().padLeft(2, '0');
      return '$dd/$mm/${d.year}';
    }

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: CkColors.neutral1000.withValues(alpha: isDark ? 0.55 : 0.35),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      isScrollControlled: true,
      builder: (ctx) {
        final h = MediaQuery.of(ctx).size.height * 0.92;
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Container(
              height: h,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isDark
                      ? [
                          CkColors.neutral800.withValues(alpha: 0.85),
                          CkColors.neutral900.withValues(alpha: 0.95),
                        ]
                      : [
                          CkColors.neutral0.withValues(alpha: 0.85),
                          CkColors.neutral0.withValues(alpha: 0.95),
                        ],
                ),
                border: Border(
                  top: BorderSide(
                    color: CkColors.neutral0.withValues(alpha: isDark ? 0.08 : 0.4),
                    width: 1,
                  ),
                ),
              ),
              child: SafeArea(
                child: Column(
                  children: [
                    // Drag handle
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 6),
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: CkColors.neutral500.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          const SizedBox(height: 8),
                          // ─ Avatar + name + member count ─
                          Center(
                            child: Container(
                              width: 130,
                              height: 130,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(
                                  0xFF2F80ED,
                                ).withValues(alpha: 0.15),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: (image != null && image.startsWith('http'))
                                  ? CachedNetworkImage(
                                      imageUrl: image,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, __, ___) => Icon(
                                        HugeIcons.strokeRoundedUserGroup,
                                        size: 56,
                                        color: CkColors.info500,
                                      ),
                                    )
                                  : Icon(
                                      HugeIcons.strokeRoundedUserGroup,
                                      size: 56,
                                      color: CkColors.info500,
                                    ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Text(
                              name,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Grupo · $memberCount miembro${memberCount == 1 ? '' : 's'}',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 13,
                              color: CkColors.neutral500,
                            ),
                          ),
                          const SizedBox(height: 20),
                          // ─ Quick actions row (Llamar / Video / Añadir / Buscar) ─
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _groupQuickAction(
                                  icon: HugeIcons.strokeRoundedCall,
                                  label: 'Llamar',
                                  isDark: isDark,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _initiateGroupCall(isVideo: false);
                                  },
                                ),
                                _groupQuickAction(
                                  icon: HugeIcons.strokeRoundedVideo01,
                                  label: 'Video',
                                  isDark: isDark,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _initiateGroupCall(isVideo: true);
                                  },
                                ),
                                _groupQuickAction(
                                  icon: HugeIcons.strokeRoundedUserAdd01,
                                  label: 'Añadir',
                                  isDark: isDark,
                                  onTap: () async {
                                    Navigator.pop(ctx);
                                    final added =
                                        await _showAddMembersToGroupSheet();
                                    if (added && mounted) {
                                      // Re-open the info sheet with refreshed
                                      // member list.
                                      await _showGroupInfo();
                                    }
                                  },
                                ),
                                _groupQuickAction(
                                  icon: HugeIcons.strokeRoundedSearch01,
                                  label: 'Buscar',
                                  isDark: isDark,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _openChatSearchBar();
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          // ─ Description (or "Añadir descripción del grupo") ─
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(
                                  sigmaX: 14,
                                  sigmaY: 14,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? CkColors.neutral0.withValues(alpha: 0.06)
                                        : CkColors.neutral0.withValues(alpha: 0.55),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: CkColors.neutral0.withValues(
                                        alpha: isDark ? 0.08 : 0.6,
                                      ),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Descripción',
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 0.5,
                                          color: isDark
                                              ? CkColors.white54
                                              : CkColors.black54,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        description.isEmpty
                                            ? 'Añadir descripción del grupo'
                                            : description,
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontSize: 14,
                                          color: description.isEmpty
                                              ? CkColors.info500
                                              : (isDark
                                                    ? CkColors.neutral0
                                                    : CkColors.black87),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          // ─ Created by ─
                          if (creatorName != null && creatorName.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              child: Text(
                                'Creado por $creatorName${createdAt == null ? '' : ', ${formatDate(createdAt)}'}',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 12,
                                  color: CkColors.neutral500,
                                ),
                              ),
                            ),
                          const SizedBox(height: 24),
                          // ─ "Añadir miembros" tile ─
                          _groupActionTile(
                            isDark: isDark,
                            leading: const CircleAvatar(
                              backgroundColor: CkColors.info500,
                              child: Icon(
                                Icons.person_add_alt_1,
                                color: CkColors.neutral0,
                                size: 20,
                              ),
                            ),
                            title: 'Añadir miembros',
                            onTap: () async {
                              Navigator.pop(ctx);
                              final added = await _showAddMembersToGroupSheet();
                              if (added && mounted) {
                                await _showGroupInfo();
                              }
                            },
                          ),
                          // ─ Invite link tile ─
                          if (inviteUrl != null)
                            _groupActionTile(
                              isDark: isDark,
                              leading: const CircleAvatar(
                                backgroundColor: CkColors.info500,
                                child: Icon(
                                  Icons.link,
                                  color: CkColors.neutral0,
                                  size: 20,
                                ),
                              ),
                              title: 'Invitar con enlace',
                              subtitle: inviteUrl,
                              onTap: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: inviteUrl),
                                );
                                if (!ctx.mounted) return;
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                    content: Text('Enlace copiado'),
                                  ),
                                );
                              },
                            ),
                          const SizedBox(height: 16),
                          // ─ Member list ─
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Text(
                              '$memberCount miembro${memberCount == 1 ? '' : 's'}',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.5,
                                color: CkColors.neutral500,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...members.map((m) {
                            final c = m['client'] as Map?;
                            final fname = (c?['first_name'] ?? '').toString();
                            final lname = (c?['last_name'] ?? '').toString();
                            final fullName = '$fname $lname'.trim();
                            final displayName = fullName.isEmpty
                                ? 'Usuario'
                                : fullName;
                            final clientId = (c?['id'] as num?)?.toInt();
                            final raw = c?['profile_url']?.toString().trim();
                            final bizImg = c?['business_image']
                                ?.toString()
                                .trim();
                            final businessId = (c?['business_id'] as num?)
                                ?.toInt();
                            // Resolution order:
                            //   1. client.profile_url (full URL or storage path
                            //      under the `client` bucket)
                            //   2. business.profile_image of a business they
                            //      own (this is what the chat list shows for
                            //      these users) — under the `business` bucket
                            //   3. letter fallback
                            String? avatarUrl;
                            String? resolveUrl(
                              String? value,
                              String bucket,
                              int? prefix,
                            ) {
                              if (value == null || value.isEmpty) return null;
                              if (value.startsWith('http')) return value;
                              final path = value.contains('/')
                                  ? value
                                  : '${prefix ?? ''}/$value';
                              try {
                                return _supabase.storage
                                    .from(bucket)
                                    .getPublicUrl(path);
                              } catch (_) {
                                return null;
                              }
                            }

                            avatarUrl =
                                resolveUrl(raw, 'client', clientId) ??
                                resolveUrl(bizImg, 'business', businessId);
                            final hasImg =
                                avatarUrl != null &&
                                avatarUrl.startsWith('http');
                            final isAdmin = m['role'] == 'admin';
                            final isMe = clientId == _myClientId;
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 4,
                              ),
                              leading: CircleAvatar(
                                radius: 22,
                                backgroundColor: CkBnk.bnk2,
                                backgroundImage: hasImg
                                    ? CachedNetworkImageProvider(avatarUrl)
                                    : null,
                                child: !hasImg
                                    ? Text(
                                        displayName.isNotEmpty
                                            ? displayName[0].toUpperCase()
                                            : '?',
                                        style: const TextStyle(
                                          color: CkColors.neutral0,
                                        ),
                                      )
                                    : null,
                              ),
                              title: Text(
                                isMe ? 'Tú' : displayName,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                                ),
                              ),
                              trailing: isAdmin
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0xFF2F80ED,
                                        ).withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'Admin. del grupo',
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontSize: 11,
                                          color: CkColors.info500,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    )
                                  : null,
                            );
                          }),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Sheet that lets the user add new members to the current group.
  /// Lists every chat partner who isn't already a member and inserts the
  /// selected ones into group_members. Returns true if at least one was
  /// added so the caller can refresh the info sheet.
  Future<bool> _showAddMembersToGroupSheet() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Set<int> existingMemberIds = {};
    try {
      final res = await _supabase
          .from('group_members')
          .select('client_id')
          .eq('conversation_id', conversationId);
      existingMemberIds = (res as List)
          .map((r) => (r['client_id'] as num?)?.toInt())
          .whereType<int>()
          .toSet();
    } catch (e) {
      debugPrint('[AddMembers] fetch existing failed: $e');
    }
    if (!mounted) return false;

    final allChats = ref.read(chatProvider).valueOrNull ?? const [];
    final myCid = _myClientId;
    final seen = <int>{};
    final candidates = <ChatConversation>[];
    for (final c in allChats) {
      if (c.isGroup) continue;
      final cid = (c.contact['client_id'] as num?)?.toInt() ?? c.contactId;
      if (cid <= 0) continue;
      if (cid == myCid) continue;
      if (existingMemberIds.contains(cid)) continue;
      if (seen.contains(cid)) continue;
      seen.add(cid);
      candidates.add(c);
    }

    final selected = <int>{};
    bool didAdd = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        String search = '';
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final filtered = search.isEmpty
                ? candidates
                : candidates
                      .where(
                        (c) => c.displayName.toLowerCase().contains(search),
                      )
                      .toList();
            return SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.85,
              child: SafeArea(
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
                      padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
                      child: Row(
                        children: [
                          Text(
                            'Añadir miembros',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                            ),
                          ),
                          const Spacer(),
                          if (selected.isNotEmpty)
                            TextButton(
                              onPressed: () async {
                                final rows = selected
                                    .map(
                                      (cid) => {
                                        'conversation_id': conversationId,
                                        'client_id': cid,
                                        'role': 'member',
                                      },
                                    )
                                    .toList();
                                try {
                                  await _supabase
                                      .from('group_members')
                                      .insert(rows);
                                  didAdd = true;
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) {
                                    _snack(
                                      '${rows.length} miembro${rows.length == 1 ? '' : 's'} añadido${rows.length == 1 ? '' : 's'}',
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    _snack('Error añadiendo miembros: $e');
                                  }
                                }
                              },
                              child: Text(
                                'Añadir (${selected.length})',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.info500,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Container(
                        height: 42,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.06)
                              : CkColors.neutral100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              HugeIcons.strokeRoundedSearch01,
                              size: 16,
                              color: CkColors.neutral500,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                onChanged: (v) => setSheetState(
                                  () => search = v.trim().toLowerCase(),
                                ),
                                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13),
                                decoration: InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                  border: InputBorder.none,
                                  hintText: 'Buscar contacto',
                                  hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 13,
                                    color: CkColors.neutral500,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  candidates.isEmpty
                                      ? 'Todos tus contactos ya son miembros del grupo.'
                                      : 'No se encontró este contacto',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                                ),
                              ),
                            )
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final c = filtered[i];
                                final cid =
                                    (c.contact['client_id'] as num?)?.toInt() ??
                                    c.contactId;
                                final picked = selected.contains(cid);
                                final img = c.displayImage;
                                final hasImg =
                                    img != null && img.startsWith('http');
                                return CheckboxListTile(
                                  value: picked,
                                  onChanged: (v) => setSheetState(() {
                                    if (v == true) {
                                      selected.add(cid);
                                    } else {
                                      selected.remove(cid);
                                    }
                                  }),
                                  secondary: CircleAvatar(
                                    radius: 20,
                                    backgroundColor: CkBnk.bnk2,
                                    backgroundImage: hasImg
                                        ? CachedNetworkImageProvider(img)
                                        : null,
                                    child: !hasImg
                                        ? Text(
                                            c.displayName.isNotEmpty
                                                ? c.displayName[0].toUpperCase()
                                                : '?',
                                            style: const TextStyle(
                                              color: CkColors.neutral0,
                                            ),
                                          )
                                        : null,
                                  ),
                                  title: Text(c.displayName),
                                  subtitle: c.isBusiness
                                      ? Text(
                                          'Negocio · se invita al dueño',
                                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                            fontSize: 11,
                                            color: CkColors.info500,
                                          ),
                                        )
                                      : null,
                                  activeColor: CkColors.info500,
                                  controlAffinity:
                                      ListTileControlAffinity.trailing,
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    return didAdd;
  }

  /// Open the WhatsApp-style group files browser as a full-screen route
  /// with three tabs: Archivos (images/videos), Documentos (pdfs/docs),
  /// Enlaces (URLs found in text messages).
  Future<void> _showGroupFiles() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            _GroupFilesPage(conversationId: conversationId, isDark: isDark),
      ),
    );
  }

  /// Toggles in-chat search: filters the visible messages by content match
  /// (case-insensitive). Stored in `_chatSearchQuery`; when non-empty the
  /// build pipeline filters on it.
  Future<void> _openChatSearchBar() async {
    setState(() => _chatSearchActive = true);
    // Defer focus to next frame so the TextField is mounted.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _chatSearchFocus.requestFocus();
    });
  }

  /// Initiate a multi-peer group call: start a call with every other member
  /// of the group at once. The mesh service supports multiple peers — each
  /// invitee receives the offer via the realtime signaling channel keyed
  /// by the call id.
  Future<void> _initiateGroupCall({required bool isVideo}) async {
    try {
      final res = await _supabase
          .from('group_members')
          .select(
            'client_id, client:client_id(id, first_name, last_name, profile_url)',
          )
          .eq('conversation_id', conversationId);
      final members = (res as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();
      final myCid = _myClientId;
      final others = members
          .where((m) => (m['client_id'] as num?)?.toInt() != myCid)
          .toList();
      if (others.isEmpty) {
        _snack('El grupo no tiene otros miembros para llamar');
        return;
      }
      // Use the first member as the primary contact to drive the call UI;
      // the rest get a call_invite message they can tap to join. The mesh
      // service handles the multi-peer SDP exchange via the shared call id.
      final first = others.first;
      final fc = first['client'] as Map?;
      final firstName = ('${fc?['first_name'] ?? ''} ${fc?['last_name'] ?? ''}')
          .trim();
      final firstId = (first['client_id'] as num?)?.toInt() ?? 0;
      final contactInfo = <String, dynamic>{
        'id': firstId,
        'client_id': firstId,
        'name': firstName.isEmpty ? 'Miembro' : firstName,
        'image': fc?['profile_url'],
        'is_business': false,
      };
      // Notify the rest via a chat_action message in the group chat so they
      // can tap "Unirse".
      final inviteIds = others
          .skip(1)
          .map((m) => (m['client_id'] as num?)?.toInt())
          .whereType<int>()
          .toList();
      if (inviteIds.isNotEmpty) {
        try {
          final invitePayload = jsonEncode({
            'action': 'group_call_invite',
            'is_video': isVideo,
            'conversation_id': conversationId,
            'invitees': inviteIds,
          });
          await ref
              .read(chatProvider.notifier)
              .sendMessage(
                conversationId,
                invitePayload,
                contentType: 'chat_action',
              );
        } catch (e) {
          debugPrint('[GroupCall] invite broadcast failed: $e');
        }
      }
      _initiateCall(contactInfo, isVideo: isVideo);
    } catch (e) {
      debugPrint('[GroupCall] failed: $e');
      _snack('No se pudo iniciar la llamada de grupo: $e');
    }
  }

  /// Compact circular icon button used in the group-info quick actions row
  /// (Llamar / Video / Añadir / Buscar). Mirrors WhatsApp's layout.
  Widget _groupQuickAction({
    required IconData icon,
    required String label,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: CkColors.info500.withValues(alpha: 0.12),
              border: Border.all(
                color: CkColors.info500.withValues(alpha: 0.4),
                width: 1,
              ),
            ),
            child: Icon(icon, size: 22, color: CkColors.info500),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              color: CkColors.info500,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  /// Full-width tile used in the group-info screen for actions like
  /// "Añadir miembros" or "Invitar con enlace".
  Widget _groupActionTile({
    required bool isDark,
    required Widget leading,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: leading,
      title: Text(
        title,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontWeight: FontWeight.w500,
          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
            ),
      onTap: onTap,
    );
  }

  // ── Media / File helpers ──────────────────────────────────────────────────

  Future<void> _handleAttachment(String type) async {
    final picker = ImagePicker();
    XFile? file;
    if (type == 'camera') {
      file = await picker.pickImage(source: ImageSource.camera);
    } else if (type == 'image') {
      file = await picker.pickImage(source: ImageSource.gallery);
    } else if (type == 'video') {
      file = await picker.pickVideo(source: ImageSource.gallery);
    }
    if (file != null) _uploadAndSend(file, type);
  }

  Future<void> _pickDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'ppt',
        'pptx',
        'txt',
        'zip',
      ],
      // withData ensures bytes are available on all platforms (including web,
      // where `path` is null).
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final pf = result.files.single;
    final bytes = pf.bytes ?? await pf.xFile.readAsBytes();
    final conversationId = int.tryParse(widget.chatId) ?? 0;
    _snack('Subiendo archivo...');
    final url = await ref
        .read(chatProvider.notifier)
        .uploadFile(bytes, pf.name, conversationId);
    if (!mounted) return;
    if (url != null) {
      await ref
          .read(chatProvider.notifier)
          .sendMessage(
            conversationId,
            jsonEncode({'url': url, 'name': pf.name, 'size': pf.size}),
            contentType: 'document',
          );
    } else {
      _snack('No se pudo subir el archivo. Revisa el bucket "chat_files".');
    }
  }

  Future<void> _uploadAndSend(XFile file, String type) async {
    _snack(
      ref.read(translationProvider).value?['chat_uploading'] ?? 'Subiendo...',
    );
    try {
      // Parse "audio:15200" → contentType=audio, audioDurationMs=15200
      String contentType = 'file';
      int audioDurationMs = 0;
      if (type.startsWith('audio')) {
        contentType = 'audio';
        final parts = type.split(':');
        if (parts.length > 1) {
          audioDurationMs = int.tryParse(parts[1]) ?? 0;
        }
      } else if (type == 'camera' || type == 'image') {
        contentType = 'image';
      } else if (type == 'video') {
        contentType = 'video';
      }

      // On web, prefer eagerly-cached bytes from webAudioBytesCache.
      // The blob URL may have become stale if the user started a new recording
      // after this upload was queued.
      final Uint8List bytes;
      if (kIsWeb && webAudioBytesCache.containsKey(file.path)) {
        bytes = webAudioBytesCache.remove(file.path)!;
      } else {
        bytes = await file.readAsBytes();
      }

      final conversationId = int.tryParse(widget.chatId) ?? 0;

      // On web, blob URLs produce file names without extensions which breaks
      // MIME type detection during Supabase Storage upload.
      String fileName = file.name;
      if (kIsWeb && !fileName.contains('.')) {
        final ts = DateTime.now().millisecondsSinceEpoch;
        switch (contentType) {
          case 'audio':
            fileName = 'audio_$ts.webm';
            break;
          case 'image':
            fileName = 'image_$ts.png';
            break;
          case 'video':
            fileName = 'video_$ts.webm';
            break;
          default:
            // For generic files on web with no extension, sniff the magic
            // bytes so the saved file is openable by its receiver. Falls
            // back to .bin if the type is unknown rather than leaving it
            // extensionless (which Windows treats as "Archivo").
            String inferredExt = 'bin';
            if (bytes.length >= 4) {
              final h0 = bytes[0], h1 = bytes[1], h2 = bytes[2], h3 = bytes[3];
              if (h0 == 0x25 && h1 == 0x50 && h2 == 0x44 && h3 == 0x46) {
                inferredExt = 'pdf'; // %PDF
              } else if (h0 == 0x50 && h1 == 0x4B) {
                inferredExt = 'zip'; // PK — zip family (incl. docx, xlsx, pptx)
              } else if (h0 == 0xD0 && h1 == 0xCF && h2 == 0x11 && h3 == 0xE0) {
                inferredExt = 'doc'; // legacy MS Office (doc/xls/ppt)
              } else if (h0 == 0xFF && h1 == 0xD8 && h2 == 0xFF) {
                inferredExt = 'jpg';
              } else if (h0 == 0x89 && h1 == 0x50 && h2 == 0x4E && h3 == 0x47) {
                inferredExt = 'png';
              }
            }
            fileName = 'file_$ts.$inferredExt';
            break;
        }
      }

      final url = await ref
          .read(chatProvider.notifier)
          .uploadFile(bytes, fileName, conversationId);
      if (url != null) {
        // Wrap with metadata so the receiver renders a proper card:
        //   - audio: include duration so the player shows the length
        //     immediately without waiting for the audio to load.
        //   - file:  include name + size so the document card shows the
        //     real filename instead of a raw URL.
        late final String content;
        if (contentType == 'audio') {
          content = jsonEncode({'url': url, 'duration_ms': audioDurationMs});
        } else if (contentType == 'file') {
          content = jsonEncode({
            'url': url,
            'name': fileName,
            'size': bytes.lengthInBytes,
          });
        } else {
          content = url;
        }
        await ref
            .read(chatProvider.notifier)
            .sendMessage(conversationId, content, contentType: contentType);
      } else {
        if (mounted) _snack('Falló la subida');
      }
    } catch (e) {
      if (mounted) _snack('Error: $e');
    }
  }

  // ── Special message senders ───────────────────────────────────────────────

  /// Resolves the partner business_id for this conversation and checks
  /// whether the current client has any lead, booking or quote with that
  /// business. The "Solicitar Factura" entry only makes sense when such a
  /// service relationship exists — otherwise there's nothing to invoice.
  Future<void> _refreshHasRequestedService() async {
    if (_myClientId == 0) return;
    final convId = int.tryParse(widget.chatId) ?? 0;
    if (convId <= 0) return;
    try {
      final conv = await _supabase
          .from('conversations')
          .select('client1, client2, business1, business2')
          .eq('id', convId)
          .maybeSingle();
      if (conv == null) return;

      final business1 = conv['business1'] as int?;
      final business2 = conv['business2'] as int?;
      // Partner business = the business slot that isn't mine (if any).
      int? partnerBusinessId;
      if (business1 != null && business1 != _myBusinessId) {
        partnerBusinessId = business1;
      } else if (business2 != null && business2 != _myBusinessId) {
        partnerBusinessId = business2;
      }
      if (partnerBusinessId == null) {
        if (mounted) setState(() => _hasRequestedService = false);
        return;
      }

      bool found = false;
      try {
        final leadRows = await _supabase
            .from('leads')
            .select('id')
            .eq('client_id', _myClientId)
            .eq('business_id', partnerBusinessId)
            .limit(1);
        if ((leadRows as List).isNotEmpty) found = true;
      } catch (_) {}

      if (!found) {
        try {
          final bookingRows = await _supabase
              .from('bookings')
              .select('id')
              .eq('client_id', _myClientId)
              .eq('business_id', partnerBusinessId)
              .limit(1);
          if ((bookingRows as List).isNotEmpty) found = true;
        } catch (_) {}
      }

      if (mounted) setState(() => _hasRequestedService = found);
    } catch (e) {
      debugPrint('refreshHasRequestedService error: $e');
    }
  }

  /// Client-side counterpart to "Solicitar Pago": sends an `invoice_request`
  /// message to the business asking them to issue an invoice. Keeps the same
  /// content_type so the existing renderer (InvoiceChatCard) can display it
  /// on the business side as an incoming request.
  Future<void> _sendInvoiceRequestToBusiness() async {
    final convId = int.tryParse(widget.chatId) ?? 0;
    if (convId <= 0) return;
    final payload = jsonEncode({
      'type': 'invoice_request_from_client',
      'requested_at': DateTime.now().toIso8601String(),
      'note': 'El cliente solicita una factura para este servicio.',
    });
    try {
      await ref
          .read(chatProvider.notifier)
          .sendMessage(convId, payload, contentType: 'invoice_request');
      if (mounted) _snack('Solicitud de factura enviada');
    } catch (e) {
      if (mounted) _snack('No se pudo enviar la solicitud: $e');
    }
  }

  /// Opens a sheet listing invoices tied to THIS user that are associated
  /// with this chat's conversation/partner. Replaces the old popup-menu entry.
  Future<void> _showUserInvoicesSheet() async {
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    // Pull invoices where I am the client (or my business for business mode).
    List<Map<String, dynamic>> invoices = const [];
    try {
      final query = _supabase
          .from('invoices')
          .select('id, status, amountCents, currency, description, created_at');
      final res = _myBusinessId != 0
          ? await query
                .eq('business_id', _myBusinessId)
                .order('id', ascending: false)
                .limit(20)
          : await query
                .eq('client_id', _myClientId)
                .order('id', ascending: false)
                .limit(20);
      invoices = List<Map<String, dynamic>>.from(res as List);
    } catch (_) {}

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: CkColors.neutral500.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Mis facturas',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
              const SizedBox(height: 12),
              if (invoices.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'No tienes facturas asociadas todavía.',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                    ),
                  ),
                )
              else
                ...invoices.map((inv) {
                  final amountCents =
                      (inv['amountCents'] as num?)?.toInt() ?? 0;
                  final amount = amountCents / 100;
                  final status = (inv['status'] as String?) ?? 'pending';
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.receipt_long,
                      color: CkColors.warning500,
                    ),
                    title: Text(
                      (inv['description'] as String?) ??
                          'Factura #${inv['id']}',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      '${inv['currency'] ?? 'USD'} \$${amount.toStringAsFixed(2)} · $status',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral500,
                        fontSize: 12,
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showInvoiceCreator() async {
    if (_myBusinessId == 0) {
      _snack('Solo los negocios pueden crear solicitudes de pago');
      return;
    }
    final conversationId = int.tryParse(widget.chatId) ?? 0;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    List<Map<String, dynamic>> existingQuotes = [];
    List<Map<String, dynamic>> bookingInvoices = [];
    if (_myBusinessId != 0) {
      try {
        final rows = await _supabase
            .from('quote')
            .select(
              'id, amountCents, description, status, leads!inner(business_id)',
            )
            .eq('leads.business_id', _myBusinessId)
            .inFilter('status', ['pending', 'sent', 'draft'])
            .order('id', ascending: false)
            .limit(8);
        existingQuotes = List<Map<String, dynamic>>.from(rows as List);
      } catch (_) {}

      try {
        final rows = await _supabase
            .from('booking_invoices')
            .select(
              'id, booking_id, total_amount_cents, currency, payment_status',
            )
            .eq('business_id', _myBusinessId)
            .eq('payment_status', 'pending')
            .order('id', ascending: false)
            .limit(8);
        bookingInvoices = List<Map<String, dynamic>>.from(rows as List);
      } catch (_) {}
    }
    if (!mounted) return;

    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    bool showForm = existingQuotes.isEmpty && bookingInvoices.isEmpty;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.8,
            ),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: CkColors.neutral500.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFFEF4444,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          HugeIcons.strokeRoundedReceiptDollar,
                          color: CkColors.error500,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Solicitud de Pago',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  if (!showForm && existingQuotes.isNotEmpty) ...[
                    Text(
                      'Cotizaciones existentes',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? CkColors.white54 : CkColors.black45,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...existingQuotes.map((q) {
                      final cents = (q['amountCents'] as num?) ?? 0;
                      final amtStr = '\$${(cents / 100).toStringAsFixed(2)}';
                      final status = q['status'] as String? ?? '';
                      return GestureDetector(
                        onTap: () async {
                          Navigator.pop(ctx);
                          final content = jsonEncode({
                            'quoteId': q['id'],
                            'amount': cents / 100,
                            'currency': 'USD',
                            'description': q['description'] ?? '',
                            'status': status,
                            'created_at': DateTime.now().toIso8601String(),
                          });
                          await ref
                              .read(chatProvider.notifier)
                              .sendMessage(
                                conversationId,
                                content,
                                contentType: 'invoice_request',
                              );
                          Future.delayed(
                            const Duration(milliseconds: 100),
                            _scrollToBottom,
                          );
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isDark ? CkBnk.bnk1
                                : CkColors.neutral50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDark
                                  ? CkColors.white10
                                  : CkColors.neutral200,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      amtStr,
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        color: CkColors.error500,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if ((q['description'] as String? ?? '')
                                        .isNotEmpty)
                                      Text(
                                        q['description'],
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          color: isDark
                                              ? CkColors.white54
                                              : CkColors.black45,
                                          fontSize: 12,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFFEF4444,
                                  ).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  status.toUpperCase(),
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    color: CkColors.error500,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                HugeIcons.strokeRoundedArrowRight01,
                                size: 13,
                                color: CkColors.neutral500,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 4),
                    TextButton.icon(
                      onPressed: () => setSheetState(() => showForm = true),
                      icon: const Icon(
                        HugeIcons.strokeRoundedAdd01,
                        color: CkColors.error500,
                        size: 18,
                      ),
                      label: const Text(
                        'Nueva solicitud',
                        style: TextStyle(color: CkColors.error500),
                      ),
                    ),
                  ],

                  if (!showForm && bookingInvoices.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Facturas de bookings',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark ? CkColors.white54 : CkColors.black45,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...bookingInvoices.map((inv) {
                      final cents = (inv['total_amount_cents'] as num?) ?? 0;
                      final amtStr = '\$${(cents / 100).toStringAsFixed(2)}';
                      final bookingId = inv['booking_id'];
                      return GestureDetector(
                        onTap: () async {
                          Navigator.pop(ctx);
                          final content = jsonEncode({
                            'invoiceId': inv['id'],
                            'bookingId': bookingId,
                            'amount': cents / 100,
                            'currency': inv['currency'] ?? 'USD',
                            'description': 'Factura booking #$bookingId',
                            'status': 'pending',
                            'created_at': DateTime.now().toIso8601String(),
                          });
                          await ref
                              .read(chatProvider.notifier)
                              .sendMessage(
                                conversationId,
                                content,
                                contentType: 'invoice_request',
                              );
                          Future.delayed(
                            const Duration(milliseconds: 100),
                            _scrollToBottom,
                          );
                        },
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isDark ? CkBnk.bnk1
                                : CkColors.neutral50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isDark
                                  ? CkColors.white10
                                  : CkColors.neutral200,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: CkColors.primary500.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  HugeIcons.strokeRoundedReceiptDollar,
                                  color: CkColors.primary500,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      amtStr,
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        color: CkColors.primary500,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      'Booking #$bookingId',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        color: isDark
                                            ? CkColors.white54
                                            : CkColors.black45,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                HugeIcons.strokeRoundedArrowRight01,
                                size: 13,
                                color: CkColors.neutral500,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],

                  if (showForm) ...[
                    if (existingQuotes.isNotEmpty || bookingInvoices.isNotEmpty)
                      GestureDetector(
                        onTap: () => setSheetState(() => showForm = false),
                        child: Row(
                          children: [
                            const Icon(
                              HugeIcons.strokeRoundedArrowLeft01,
                              size: 16,
                              color: CkColors.neutral500,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Ver facturas',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: isDark ? CkColors.white54 : CkColors.black45,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (existingQuotes.isNotEmpty || bookingInvoices.isNotEmpty)
                      const SizedBox(height: 16),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: TextStyle(
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Monto',
                        labelStyle: const TextStyle(color: CkColors.primary500),
                        prefixText: '\$ ',
                        filled: true,
                        fillColor: isDark ? CkBnk.bnk1
                            : CkColors.neutral100,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descCtrl,
                      maxLines: 3,
                      style: TextStyle(
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Descripción del trabajo',
                        labelStyle: const TextStyle(color: CkColors.primary500),
                        filled: true,
                        fillColor: isDark ? CkBnk.bnk1
                            : CkColors.neutral100,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () async {
                          final amount = double.tryParse(
                            amountCtrl.text.replaceAll(',', '.'),
                          );
                          if (amount == null || amount <= 0) return;
                          Navigator.pop(ctx);
                          final content = jsonEncode({
                            'amount': amount,
                            'currency': 'USD',
                            'description': descCtrl.text.trim(),
                            'status': 'pending',
                            'created_at': DateTime.now().toIso8601String(),
                          });
                          await ref
                              .read(chatProvider.notifier)
                              .sendMessage(
                                conversationId,
                                content,
                                contentType: 'invoice_request',
                              );
                          Future.delayed(
                            const Duration(milliseconds: 100),
                            _scrollToBottom,
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CkColors.error500,
                          foregroundColor: CkColors.neutral0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          'Enviar Solicitud',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showBusinessPicker() async {
    final conversationId = int.tryParse(widget.chatId) ?? 0;

    final List<Map<String, dynamic>> businesses = [];
    if (_myBusinessId != 0) {
      try {
        final res = await _supabase
            .from('business')
            .select('id, name, description, profile_image')
            .eq('id', _myBusinessId)
            .maybeSingle();
        if (res != null) businesses.add({...res, '_isOwn': true});
      } catch (_) {}
    }
    if (_myClientId != 0) {
      try {
        final bookingRows = await _supabase
            .from('bookings')
            .select('business_id')
            .eq('client_id', _myClientId)
            .not('business_id', 'is', null)
            .limit(20);
        final bookedIds = (bookingRows as List)
            .map((r) => r['business_id'])
            .whereType<int>()
            .toSet()
            .where((id) => !businesses.any((b) => b['id'] == id))
            .toList();
        if (bookedIds.isNotEmpty) {
          final bizRows = await _supabase
              .from('business')
              .select('id, name, description, profile_image')
              .inFilter('id', bookedIds);
          for (final row in (bizRows as List)) {
            businesses.add({
              ...Map<String, dynamic>.from(row as Map),
              '_isOwn': false,
            });
          }
        }
      } catch (_) {}
    }
    if (businesses.isEmpty) {
      try {
        final rows = await _supabase
            .from('business')
            .select('id, name, description, profile_image')
            .order('id', ascending: false)
            .limit(20);
        for (final row in (rows as List)) {
          businesses.add({
            ...Map<String, dynamic>.from(row as Map),
            '_isOwn': false,
          });
        }
      } catch (_) {}
    }
    if (businesses.isEmpty) {
      _snack('No hay negocios disponibles');
      return;
    }

    final Map<int, int> favBizBookmarkIds = {};
    if (_myClientId != 0) {
      try {
        final bms = await _supabase
            .from('bookmark')
            .select('id, book_business_id, notes')
            .eq('client_id', _myClientId);
        for (final bm in (bms as List)) {
          final notes = bm['notes'] as String?;
          if (notes != null && notes.isNotEmpty) {
            try {
              if ((jsonDecode(notes) as Map)['t'] == 's') continue;
            } catch (_) {}
          }
          final bid = bm['book_business_id'];
          if (bid != null) favBizBookmarkIds[bid as int] = bm['id'] as int;
        }
      } catch (_) {}
    }

    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.75,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: CkColors.neutral500.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: CkColors.primary500.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            HugeIcons.strokeRoundedStore01,
                            color: CkColors.primary500,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Compartir Negocio',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: businesses.length,
                      itemBuilder: (_, i) {
                        final b = businesses[i];
                        final isOwn = b['_isOwn'] == true;
                        final image = b['profile_image'] as String? ?? '';
                        final bizId = b['id'] as int?;
                        final isFav =
                            bizId != null &&
                            favBizBookmarkIds.containsKey(bizId);
                        final cardBg = isDark ? CkBnk.bnk1
                            : CkColors.neutral0;
                        return GestureDetector(
                          onTap: () async {
                            Navigator.pop(ctx);
                            final content = jsonEncode({
                              'id': b['id'],
                              'name': b['name'],
                              'description': b['description'] ?? '',
                              'image': b['profile_image'] ?? '',
                            });
                            await ref
                                .read(chatProvider.notifier)
                                .sendMessage(
                                  conversationId,
                                  content,
                                  contentType: 'business_card',
                                );
                            Future.delayed(
                              const Duration(milliseconds: 100),
                              _scrollToBottom,
                            );
                          },
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark
                                    ? CkColors.neutral0.withValues(alpha: 0.07)
                                    : CkColors.neutral1000.withValues(alpha: 0.06),
                              ),
                              boxShadow: isDark
                                  ? []
                                  : [
                                      BoxShadow(
                                        color: CkColors.neutral1000.withValues(
                                          alpha: 0.04,
                                        ),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: image.isNotEmpty
                                      ? CachedNetworkImage(
                                          imageUrl: image,
                                          width: 56,
                                          height: 56,
                                          fit: BoxFit.cover,
                                          errorWidget: (_, __, ___) =>
                                              _bizPlaceholderLg(),
                                        )
                                      : _bizPlaceholderLg(),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        b['name'] ?? 'Negocio',
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                          color: isDark
                                              ? CkColors.neutral0
                                              : CkColors.neutral800,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        isOwn ? 'Mi negocio' : 'Visitado',
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontSize: 11,
                                          color: isOwn
                                              ? CkColors.primary500
                                              : CkColors.neutral500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () async {
                                    if (bizId == null || _myClientId == 0)
                                      return;
                                    if (isFav) {
                                      final bmId = favBizBookmarkIds[bizId]!;
                                      await ref
                                          .read(bookmarkServiceProvider)
                                          .deleteBookmark(bookmarkId: bmId);
                                      setModalState(
                                        () => favBizBookmarkIds.remove(bizId),
                                      );
                                    } else {
                                      final bm = await ref
                                          .read(bookmarkServiceProvider)
                                          .createBusinessBookmark(
                                            clientId: _myClientId,
                                            bookBusinessId: bizId,
                                          );
                                      if (bm != null)
                                        setModalState(
                                          () => favBizBookmarkIds[bizId] =
                                              bm['id'] as int,
                                        );
                                    }
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.all(6),
                                    child: Icon(
                                      isFav
                                          ? HugeIcons.strokeRoundedHeartAdd
                                          : HugeIcons.strokeRoundedHeartbreak,
                                      size: 20,
                                      color: isFav
                                          ? Colors.redAccent
                                          : CkColors.neutral400,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  HugeIcons.strokeRoundedSent,
                                  size: 18,
                                  color: CkColors.primary500.withValues(alpha: 0.7),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _bizPlaceholderLg() => Container(
    width: 56,
    height: 56,
    decoration: BoxDecoration(
      color: CkColors.primary500.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Icon(
      HugeIcons.strokeRoundedStore01,
      color: CkColors.primary500,
      size: 26,
    ),
  );

  Future<void> _showServicePicker() async {
    final conversationId = int.tryParse(widget.chatId) ?? 0;

    final Set<int> businessIds = {};
    if (_myBusinessId != 0) businessIds.add(_myBusinessId);
    if (_myClientId != 0) {
      try {
        final rows = await _supabase
            .from('bookings')
            .select('business_id')
            .eq('client_id', _myClientId)
            .not('business_id', 'is', null)
            .limit(10);
        for (final row in (rows as List)) {
          final bid = row['business_id'];
          if (bid != null) businessIds.add(bid as int);
        }
      } catch (_) {}
    }

    List<Map<String, dynamic>> services = [];
    if (businessIds.isNotEmpty) {
      try {
        final rows = await _supabase
            .from('services')
            .select('id, name, description, price, profile_image, business_id')
            .inFilter('business_id', businessIds.toList())
            .limit(20);
        final rawServices = List<Map<String, dynamic>>.from(rows as List);
        final bizIdSet = rawServices
            .map((s) => s['business_id'])
            .whereType<int>()
            .toSet();
        final Map<int, String> bizNames = {};
        if (bizIdSet.isNotEmpty) {
          try {
            final bizRows = await _supabase
                .from('business')
                .select('id, name')
                .inFilter('id', bizIdSet.toList());
            for (final r in (bizRows as List))
              bizNames[r['id'] as int] = r['name'] as String? ?? '';
          } catch (_) {}
        }
        for (final s in rawServices) {
          services.add({...s, '_biz_name': bizNames[s['business_id']] ?? ''});
        }
      } catch (_) {}
    }
    if (services.isEmpty) {
      try {
        final rows = await _supabase
            .from('services')
            .select('id, name, description, price, profile_image, business_id')
            .order('id', ascending: false)
            .limit(20);
        final rawServices = List<Map<String, dynamic>>.from(rows as List);
        final bizIdSet = rawServices
            .map((s) => s['business_id'])
            .whereType<int>()
            .toSet();
        final Map<int, String> bizNames = {};
        if (bizIdSet.isNotEmpty) {
          try {
            final bizRows = await _supabase
                .from('business')
                .select('id, name')
                .inFilter('id', bizIdSet.toList());
            for (final r in (bizRows as List))
              bizNames[r['id'] as int] = r['name'] as String? ?? '';
          } catch (_) {}
        }
        for (final s in rawServices) {
          services.add({...s, '_biz_name': bizNames[s['business_id']] ?? ''});
        }
      } catch (_) {}
    }

    final Map<int, int> favSvcBookmarkIds = {};
    if (_myClientId != 0) {
      try {
        final bms = await _supabase
            .from('bookmark')
            .select('id, book_business_id, notes')
            .eq('client_id', _myClientId);
        for (final bm in (bms as List)) {
          final notes = bm['notes'] as String?;
          if (notes == null || notes.isEmpty) continue;
          try {
            final decoded = jsonDecode(notes) as Map;
            if (decoded['t'] == 's') {
              final sid = (decoded['sid'] as num?)?.toInt();
              if (sid != null) favSvcBookmarkIds[sid] = bm['id'] as int;
            }
          } catch (_) {}
        }
      } catch (_) {}
    }

    if (!mounted) return;

    String resolveServiceImage(Map<String, dynamic> s) {
      final raw = s['profile_image']?.toString() ?? '';
      if (raw.isEmpty) return '';
      if (raw.startsWith('http')) return raw;
      var p = raw.trim();
      if (p.startsWith('/')) p = p.substring(1);
      final bid = s['business_id'];
      final sid = s['id'];
      if (!p.contains('/') && bid != null && sid != null) {
        p = '$bid/services/$sid/$p';
      }
      return _supabase.storage.from('business').getPublicUrl(p);
    }

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.75,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: CkColors.neutral500.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF14B8A6,
                            ).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            HugeIcons.strokeRoundedPenTool01,
                            color: CkColors.success500,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Compartir Servicio',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: services.isEmpty
                        ? Center(
                            child: Text(
                              'No hay servicios disponibles',
                              style: TextStyle(
                                color: isDark ? CkColors.white54 : CkColors.black45,
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                            itemCount: services.length,
                            itemBuilder: (_, i) {
                              final s = services[i];
                              final price = s['price'];
                              final bizName = s['_biz_name'] as String? ?? '';
                              final imageUrl = resolveServiceImage(s);
                              final svcId = s['id'] as int?;
                              final isFav =
                                  svcId != null &&
                                  favSvcBookmarkIds.containsKey(svcId);
                              final cardBg = isDark ? CkBnk.bnk1
                                  : CkColors.neutral0;
                              return GestureDetector(
                                onTap: () async {
                                  Navigator.pop(ctx);
                                  final content = jsonEncode({
                                    'id': s['id'],
                                    'name': s['name'],
                                    'description': s['description'] ?? '',
                                    'price': price?.toString() ?? '0',
                                    'image': imageUrl,
                                    'business_id': s['business_id'],
                                    'business_name': bizName,
                                  });
                                  await ref
                                      .read(chatProvider.notifier)
                                      .sendMessage(
                                        conversationId,
                                        content,
                                        contentType: 'service_card',
                                      );
                                  Future.delayed(
                                    const Duration(milliseconds: 100),
                                    _scrollToBottom,
                                  );
                                },
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: isDark
                                          ? CkColors.neutral0.withValues(alpha: 0.07)
                                          : CkColors.neutral1000.withValues(
                                              alpha: 0.06,
                                            ),
                                    ),
                                    boxShadow: isDark
                                        ? []
                                        : [
                                            BoxShadow(
                                              color: CkColors.neutral1000.withValues(
                                                alpha: 0.04,
                                              ),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                  ),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: imageUrl.isNotEmpty
                                            ? CachedNetworkImage(
                                                imageUrl: imageUrl,
                                                width: 56,
                                                height: 56,
                                                fit: BoxFit.cover,
                                                errorWidget: (_, __, ___) =>
                                                    _serviceIconBox(),
                                              )
                                            : _serviceIconBox(),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s['name'] ?? 'Servicio',
                                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                                color: isDark
                                                    ? CkColors.neutral0
                                                    : CkColors.neutral800,
                                              ),
                                            ),
                                            if (bizName.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                bizName,
                                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                                  fontSize: 11,
                                                  color: const Color(
                                                    0xFF14B8A6,
                                                  ),
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                            if (price != null) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                '\$$price',
                                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                                  color: const Color(
                                                    0xFF14B8A6,
                                                  ),
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      GestureDetector(
                                        onTap: () async {
                                          if (svcId == null || _myClientId == 0)
                                            return;
                                          final bizId =
                                              s['business_id'] as int?;
                                          if (isFav) {
                                            final bmId =
                                                favSvcBookmarkIds[svcId]!;
                                            await ref
                                                .read(bookmarkServiceProvider)
                                                .deleteBookmark(
                                                  bookmarkId: bmId,
                                                );
                                            setModalState(
                                              () => favSvcBookmarkIds.remove(
                                                svcId,
                                              ),
                                            );
                                          } else {
                                            final bm = await ref
                                                .read(bookmarkServiceProvider)
                                                .createServiceBookmark(
                                                  clientId: _myClientId,
                                                  serviceId: svcId,
                                                  businessId: bizId ?? 0,
                                                  serviceName:
                                                      s['name'] as String? ??
                                                      '',
                                                  serviceImage: imageUrl,
                                                  servicePrice:
                                                      price?.toString() ?? '0',
                                                  businessName: bizName,
                                                );
                                            if (bm != null)
                                              setModalState(
                                                () => favSvcBookmarkIds[svcId] =
                                                    bm['id'] as int,
                                              );
                                          }
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: Icon(
                                            isFav
                                                ? HugeIcons
                                                      .strokeRoundedHeartAdd
                                                : HugeIcons
                                                      .strokeRoundedHeartbreak,
                                            size: 20,
                                            color: isFav
                                                ? Colors.redAccent
                                                : CkColors.neutral400,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        HugeIcons.strokeRoundedSent,
                                        size: 18,
                                        color: const Color(
                                          0xFF14B8A6,
                                        ).withValues(alpha: 0.7),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _serviceIconBox() => Container(
    width: 56,
    height: 56,
    decoration: BoxDecoration(
      color: CkColors.success500.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Icon(
      HugeIcons.strokeRoundedPenTool01,
      color: CkColors.success500,
      size: 26,
    ),
  );

  Future<void> _showEventPicker() async {
    final conversationId = int.tryParse(widget.chatId) ?? 0;

    final Set<int> businessIds = {};
    if (_myBusinessId != 0) businessIds.add(_myBusinessId);
    if (_myClientId != 0) {
      try {
        final rows = await _supabase
            .from('bookings')
            .select('business_id')
            .eq('client_id', _myClientId)
            .not('business_id', 'is', null)
            .limit(10);
        for (final row in (rows as List)) {
          final bid = row['business_id'];
          if (bid != null) businessIds.add(bid as int);
        }
      } catch (_) {}
    }

    List<Map<String, dynamic>> events = [];
    if (businessIds.isNotEmpty) {
      try {
        final rows = await _supabase
            .from('events')
            .select(
              'id, title, description, start_date, location, price_cents, profile_image, business_id',
            )
            .inFilter('business_id', businessIds.toList())
            .gte('start_date', DateTime.now().toIso8601String())
            .order('start_date')
            .limit(15);
        events = List<Map<String, dynamic>>.from(rows as List);
      } catch (_) {}
    }
    if (events.isEmpty) {
      try {
        final rows = await _supabase
            .from('events')
            .select(
              'id, title, description, start_date, location, price_cents, profile_image, business_id',
            )
            .gte('start_date', DateTime.now().toIso8601String())
            .order('start_date')
            .limit(15);
        events = List<Map<String, dynamic>>.from(rows as List);
      } catch (_) {}
    }
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.7,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral500.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Compartir Evento',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: events.isEmpty
                    ? Center(
                        child: Text(
                          'No hay eventos próximos',
                          style: TextStyle(
                            color: isDark ? CkColors.white54 : CkColors.black45,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        itemCount: events.length,
                        itemBuilder: (_, i) {
                          final e = events[i];
                          final startDate = e['start_date'] != null
                              ? DateTime.tryParse(e['start_date'])
                              : null;
                          final priceCents = e['price_cents'];
                          final priceStr = priceCents != null
                              ? '\$${((priceCents as num) / 100).toStringAsFixed(2)}'
                              : 'Gratis';
                          final image = e['profile_image'] as String? ?? '';
                          return ListTile(
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: image.isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: image,
                                      width: 44,
                                      height: 44,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, __, ___) =>
                                          _eventPlaceholder(),
                                    )
                                  : _eventPlaceholder(),
                            ),
                            title: Text(
                              e['title'] ?? 'Evento',
                              style: TextStyle(
                                color: isDark ? CkColors.neutral0 : CkColors.black87,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (startDate != null)
                                  Text(
                                    '${startDate.day}/${startDate.month}/${startDate.year}',
                                    style: TextStyle(
                                      color: isDark
                                          ? CkColors.white54
                                          : CkColors.black45,
                                      fontSize: 11,
                                    ),
                                  ),
                                Text(
                                  '${e['location'] ?? ''} · $priceStr',
                                  style: TextStyle(
                                    color: isDark
                                        ? CkColors.white54
                                        : CkColors.black45,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            isThreeLine: true,
                            onTap: () async {
                              Navigator.pop(ctx);
                              final content = jsonEncode({
                                'id': e['id'],
                                'title': e['title'],
                                'description': e['description'] ?? '',
                                'start_date': e['start_date'],
                                'location': e['location'] ?? '',
                                'price_cents': priceCents,
                                'image': e['profile_image'] ?? '',
                                'business_id': e['business_id'],
                              });
                              await ref
                                  .read(chatProvider.notifier)
                                  .sendMessage(
                                    conversationId,
                                    content,
                                    contentType: 'event_card',
                                  );
                              Future.delayed(
                                const Duration(milliseconds: 100),
                                _scrollToBottom,
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _eventPlaceholder() => Container(
    width: 44,
    height: 44,
    color: CkColors.info500.withValues(alpha: 0.15),
    child: const Icon(
      HugeIcons.strokeRoundedCalendar01,
      color: CkColors.info500,
      size: 22,
    ),
  );

  void _showPollCreator() {
    final conversationId = int.tryParse(widget.chatId) ?? 0;
    final questionCtrl = TextEditingController();
    final List<TextEditingController> optionCtrls = [
      TextEditingController(),
      TextEditingController(),
    ];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: CkColors.neutral500.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFFF97316,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          HugeIcons.strokeRoundedBarChart,
                          color: CkColors.warning500,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Crear Encuesta',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: questionCtrl,
                    style: TextStyle(
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Pregunta',
                      labelStyle: const TextStyle(color: CkColors.warning500),
                      filled: true,
                      fillColor: isDark ? CkBnk.bnk1
                          : CkColors.neutral100,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ...optionCtrls.asMap().entries.map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextField(
                        controller: e.value,
                        style: TextStyle(
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Opción ${e.key + 1}',
                          labelStyle: TextStyle(color: CkColors.neutral500),
                          filled: true,
                          fillColor: isDark ? CkBnk.bnk1
                              : CkColors.neutral100,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (optionCtrls.length < 4)
                    TextButton.icon(
                      onPressed: () => setSheetState(
                        () => optionCtrls.add(TextEditingController()),
                      ),
                      icon: const Icon(
                        HugeIcons.strokeRoundedAddCircle,
                        color: CkColors.warning500,
                      ),
                      label: const Text(
                        'Agregar opción',
                        style: TextStyle(color: CkColors.warning500),
                      ),
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        final q = questionCtrl.text.trim();
                        final opts = optionCtrls
                            .map((c) => c.text.trim())
                            .where((s) => s.isNotEmpty)
                            .toList();
                        if (q.isEmpty || opts.length < 2) return;
                        Navigator.pop(ctx);
                        final votes = {for (var o in opts) o: 0};
                        final content = jsonEncode({
                          'question': q,
                          'options': opts,
                          'votes': votes,
                          'total': 0,
                        });
                        await ref
                            .read(chatProvider.notifier)
                            .sendMessage(
                              conversationId,
                              content,
                              contentType: 'poll',
                            );
                        Future.delayed(
                          const Duration(milliseconds: 100),
                          _scrollToBottom,
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CkColors.warning500,
                        foregroundColor: CkColors.neutral0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        'Publicar Encuesta',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _uploadPaymentProof({
    String? quoteId,
    double? amount,
    String? invoiceId,
  }) async {
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final String? source = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Subir comprobante',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: CkColors.info500.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedCamera01,
                    color: CkColors.info500,
                  ),
                ),
                title: Text(
                  'Cámara',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: CkColors.secondary500.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedImage01,
                    color: CkColors.secondary500,
                  ),
                ),
                title: Text(
                  'Galería',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: CkColors.warning500.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedFile01,
                    color: CkColors.warning500,
                  ),
                ),
                title: Text(
                  'PDF / Archivo',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, 'file'),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null) return;
    XFile? xfile;
    String fileType = 'image';

    if (source == 'camera') {
      xfile = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );
    } else if (source == 'gallery') {
      xfile = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
    } else {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (result != null && result.files.single.path != null) {
        xfile = result.files.single.xFile;
        fileType = (result.files.single.extension ?? '').toLowerCase() == 'pdf'
            ? 'pdf'
            : 'image';
      }
    }

    if (xfile == null || !mounted) return;
    _snack('Subiendo comprobante...');

    try {
      final bytes = await xfile.readAsBytes();
      final conversationId = int.tryParse(widget.chatId) ?? 0;
      final url = await ref
          .read(chatProvider.notifier)
          .uploadFile(bytes, xfile.name, conversationId);
      if (url == null) {
        if (mounted) _snack('Error subiendo archivo');
        return;
      }

      final content = jsonEncode({
        'url': url,
        'fileType': fileType,
        'quoteId': quoteId,
        'invoiceId': invoiceId,
        'amount': amount,
        'name': xfile.name,
      });
      await ref
          .read(chatProvider.notifier)
          .sendMessage(conversationId, content, contentType: 'payment_proof');

      if (quoteId != null) {
        try {
          await _supabase
              .from('quote')
              .update({'status': 'review'})
              .eq('id', int.tryParse(quoteId) ?? 0);
        } catch (e) {
          debugPrint('Error updating quote status: $e');
        }
      }

      if (invoiceId != null) {
        try {
          await ref
              .read(apiClientProvider)
              .patch(
                '/payments/booking-invoice/$invoiceId/submit-proof',
                body: {'proof_url': url, 'payment_method_type': 'external'},
              );
        } catch (e) {
          debugPrint('Error registering proof: $e');
        }
      }

      if (mounted) _snack('Comprobante enviado ✓');
      Future.delayed(const Duration(milliseconds: 100), _scrollToBottom);
    } catch (e) {
      if (mounted) _snack('Error: $e');
    }
  }

  Future<void> _showPaymentModal({
    required double amount,
    required String currency,
    String? invoiceId,
    String? quoteId,
    bool forceStripe = false,
  }) async {
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final conversationId = int.tryParse(widget.chatId) ?? 0;

    double walletBalance = 0;
    bool loadingBalance = true;
    String? balanceError;

    try {
      final resp = await ref
          .read(apiClientProvider)
          .get(
            '/payments/balance',
            queryParameters: {'client_id': _myClientId.toString()},
          );
      if (resp != null && resp['success'] == true) {
        final bal =
            resp['data']?['balance'] ?? resp['data']?['total_balance'] ?? 0;
        walletBalance = (bal as num).toDouble() / 100;
      }
      loadingBalance = false;
    } catch (e) {
      balanceError = 'No se pudo obtener el saldo';
      loadingBalance = false;
    }

    if (!mounted) return;

    if (forceStripe) {
      _payWithStripe(
        amount: amount,
        currency: currency,
        invoiceId: invoiceId,
        quoteId: quoteId,
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        bool paying = false;
        return StatefulBuilder(
          builder: (ctx, setS) {
            Future<void> payWithWallet() async {
              if (invoiceId == null) {
                _snack(
                  'Pago con wallet solo disponible para facturas de booking',
                );
                return;
              }
              setS(() => paying = true);
              try {
                final resp = await ref
                    .read(apiClientProvider)
                    .post(
                      '/payments/booking-invoice/$invoiceId/pay-wallet',
                      body: {'client_id': _myClientId},
                    );
                if (resp != null && resp['success'] == true) {
                  Navigator.pop(ctx);
                  final confirmContent = jsonEncode({
                    'invoiceId': invoiceId,
                    'amount': amount,
                    'currency': currency,
                    'method': 'wallet',
                  });
                  await ref
                      .read(chatProvider.notifier)
                      .sendMessage(
                        conversationId,
                        confirmContent,
                        contentType: 'payment_confirmed',
                      );
                  if (mounted) _snack('¡Pago realizado con éxito ✓');
                  Future.delayed(
                    const Duration(milliseconds: 100),
                    _scrollToBottom,
                  );
                } else {
                  final err = resp?['error'] ?? 'Error desconocido';
                  if (mounted) _snack('Error: $err');
                }
              } catch (e) {
                if (mounted) _snack('Error: $e');
              } finally {
                if (ctx.mounted) setS(() => paying = false);
              }
            }

            final hasSufficientBalance = walletBalance >= amount;
            final amtStr =
                '\$${amount.toStringAsFixed(2)} ${currency.toUpperCase()}';

            return Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
                left: 20,
                right: 20,
                top: 16,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: CkColors.neutral500.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: CkColors.primary500.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          HugeIcons.strokeRoundedCreditCard,
                          color: CkColors.primary500,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Pagar factura',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                          ),
                        ),
                      ),
                      Text(
                        amtStr,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: CkColors.primary500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? CkBnk.bnk1
                          : CkColors.neutral100,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: loadingBalance
                        ? const Center(
                            child: SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : balanceError != null
                        ? Text(
                            balanceError,
                            style: TextStyle(
                              color: CkColors.error400,
                              fontSize: 13,
                            ),
                          )
                        : Row(
                            children: [
                              const Icon(
                                HugeIcons.strokeRoundedWallet01,
                                color: CkColors.success500,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Tu saldo: ',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: isDark
                                      ? CkColors.white54
                                      : CkColors.black54,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                '\$${walletBalance.toStringAsFixed(2)}',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: hasSufficientBalance
                                      ? CkColors.success500
                                      : CkColors.error500,
                                ),
                              ),
                              if (!hasSufficientBalance) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '(saldo insuficiente)',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    color: CkColors.error400,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed:
                          (invoiceId != null && hasSufficientBalance && !paying)
                          ? payWithWallet
                          : null,
                      icon: paying
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: CkColors.neutral0,
                              ),
                            )
                          : const Icon(
                              HugeIcons.strokeRoundedWallet01,
                              size: 18,
                            ),
                      label: Text(
                        paying ? 'Procesando...' : 'Pagar con Wallet/Saldo',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CkColors.primary500,
                        foregroundColor: CkColors.neutral0,
                        disabledBackgroundColor: CkColors.neutral500.withValues(
                          alpha: 0.3,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: (paying || _isPaying)
                          ? null
                          : () => _payWithStripe(
                              amount: amount,
                              currency: currency,
                              invoiceId: invoiceId,
                              quoteId: quoteId,
                              onSuccess: () => Navigator.pop(ctx),
                            ),
                      icon: _isPaying
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: CkColors.neutral0,
                              ),
                            )
                          : const Icon(
                              HugeIcons.strokeRoundedCreditCard,
                              size: 18,
                            ),
                      label: Text(
                        _isPaying
                            ? 'Iniciando...'
                            : 'Pagar con Tarjeta (Stripe)',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CkColors.neutral1000,
                        foregroundColor: CkColors.neutral0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Divider(
                          color: isDark ? CkColors.white24 : CkColors.black12,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'O si pagaste por fuera',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            color: isDark ? CkColors.white38 : CkColors.black38,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Divider(
                          color: isDark ? CkColors.white24 : CkColors.black12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _uploadPaymentProof(
                          quoteId: quoteId,
                          amount: amount,
                          invoiceId: invoiceId,
                        );
                      },
                      icon: const Icon(
                        HugeIcons.strokeRoundedUpload01,
                        size: 18,
                      ),
                      label: Text(
                        'Subir comprobante',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _payWithStripe({
    required double amount,
    required String currency,
    String? invoiceId,
    String? quoteId,
    VoidCallback? onSuccess,
  }) async {
    if (invoiceId == null && quoteId == null) {
      _snack('Referencia de cobro no válida para Stripe');
      return;
    }

    setState(() => _isPaying = true);
    try {
      String? checkoutUrl;

      // If it's a booking invoice, we likely have bookingId in the meta or we use invoiceId as the reference
      if (invoiceId != null) {
        // The backend expects booking_id for /payments/checkout/booking
        // We try to use the invoice reference
        final resp = await ref
            .read(apiClientProvider)
            .post(
              '/payments/checkout/booking?booking_id=$invoiceId',
              body: {'booking_id': invoiceId},
            );
        if (resp != null && resp['success'] == true) {
          checkoutUrl = resp['data']?['redirect_url'];
        } else {
          final err = resp?['error'] ?? 'Error al generar sesión';
          _snack('Stripe: $err');
        }
      } else if (quoteId != null) {
        final resp = await ref
            .read(apiClientProvider)
            .post(
              '/payments/checkout/quote?quote_id=$quoteId',
              body: {'quote_id': quoteId},
            );
        if (resp != null && resp['success'] == true) {
          checkoutUrl = resp['data']?['redirect_url'];
        } else {
          final err = resp?['error'] ?? 'Error al generar sesión';
          _snack('Stripe: $err');
        }
      }

      if (checkoutUrl != null && checkoutUrl.isNotEmpty) {
        onSuccess?.call();
        final uri = Uri.parse(checkoutUrl);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } else {
          _snack('No se pudo abrir el navegador de pago');
        }
      }
    } catch (e) {
      _snack('Error de conexión con Stripe: $e');
    } finally {
      if (mounted) setState(() => _isPaying = false);
    }
  }

  Future<void> _verifyPayment(String content, bool approved) async {
    Map<String, dynamic> data = {};
    try {
      data = jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {}
    final invoiceId = data['invoiceId']?.toString();
    final quoteId = data['quoteId']?.toString();
    if (invoiceId == null && quoteId == null) {
      _snack('No se encontró la referencia de pago');
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    String rejectionReason = '';

    if (!approved) {
      final reasonCtrl = TextEditingController();
      final confirmed = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: bg,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        isScrollControlled: true,
        builder: (ctx) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 20,
            right: 20,
            top: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Motivo de rechazo',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                autofocus: true,
                maxLines: 3,
                style: TextStyle(color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
                decoration: InputDecoration(
                  hintText: 'Ej: El comprobante no es legible...',
                  hintStyle: TextStyle(
                    color: isDark ? CkColors.white38 : CkColors.black38,
                  ),
                  filled: true,
                  fillColor: isDark ? CkBnk.bnk1
                      : CkColors.neutral100,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CkColors.error500,
                    foregroundColor: CkColors.neutral0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Rechazar'),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      );
      if (confirmed != true) return;
      rejectionReason = reasonCtrl.text.trim().isEmpty
          ? 'Rechazado por el negocio'
          : reasonCtrl.text.trim();
    }

    try {
      if (invoiceId != null) {
        await ref
            .read(apiClientProvider)
            .patch(
              '/payments/booking-invoice/$invoiceId/verify',
              body: approved
                  ? {'verified': true}
                  : {'verified': false, 'rejection_reason': rejectionReason},
            );
      } else {
        await _supabase
            .from('quote')
            .update({'status': approved ? 'paid' : 'rejected'})
            .eq('id', int.tryParse(quoteId!) ?? 0);
      }
      if (mounted) _snack(approved ? 'Pago aprobado ✓' : 'Pago rechazado');
    } catch (e) {
      if (mounted) _snack('Error: $e');
    }
  }

  void _showBookingManagement(String bookingId) async {
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final numericId = int.tryParse(bookingId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) return;
    final isBusinessMode = ref.read(userModeProvider);

    Map<String, dynamic>? bookingData;
    try {
      bookingData = await _supabase
          .from('bookings')
          .select(
            'id, title, status, scheduled_at, address, client_name, service_name, notes',
          )
          .eq('id', numericId)
          .maybeSingle();
    } catch (e) {
      debugPrint('Error fetching booking: $e');
    }

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          String currentStatus = bookingData?['status'] ?? 'pending';

          Future<void> updateStatus(String newStatus) async {
            try {
              await ref
                  .read(apiClientProvider)
                  .patch(
                    '/bookings/$numericId/status',
                    body: {'status': newStatus},
                  );
              setSheetState(() {
                bookingData?['status'] = newStatus;
                currentStatus = newStatus;
              });
              if (mounted) _snack('Estado actualizado');
            } catch (e) {
              if (mounted) _snack('Error: $e');
            }
          }

          final statusColor = currentStatus == 'confirmed'
              ? CkColors.success500
              : currentStatus == 'in_progress'
              ? CkColors.info500
              : currentStatus == 'completed'
              ? CkColors.primary500
              : currentStatus == 'cancelled'
              ? CkColors.error500
              : CkColors.warning500;
          final statusLabel = currentStatus == 'confirmed'
              ? 'Confirmada'
              : currentStatus == 'in_progress'
              ? 'En Progreso'
              : currentStatus == 'completed'
              ? 'Completada'
              : currentStatus == 'cancelled'
              ? 'Cancelada'
              : 'Pendiente';

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
              left: 16,
              right: 16,
              top: 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          bookingData?['title'] ?? 'Booking #$numericId',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isDark ? CkColors.neutral0 : CkColors.black87,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: statusColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (bookingData?['scheduled_at'] != null)
                    _bookingInfoRow(
                      HugeIcons.strokeRoundedTime01,
                      'Fecha',
                      _formatBookingDate(bookingData!['scheduled_at']),
                      isDark,
                    ),
                  if (bookingData?['service_name'] != null)
                    _bookingInfoRow(
                      HugeIcons.strokeRoundedPenTool01,
                      'Servicio',
                      bookingData!['service_name'].toString(),
                      isDark,
                    ),
                  if (bookingData?['client_name'] != null)
                    _bookingInfoRow(
                      HugeIcons.strokeRoundedUser,
                      'Cliente',
                      bookingData!['client_name'].toString(),
                      isDark,
                    ),
                  if (bookingData?['address'] != null)
                    _bookingInfoRow(
                      HugeIcons.strokeRoundedLocation01,
                      'Dirección',
                      bookingData!['address'].toString(),
                      isDark,
                    ),
                  if (bookingData?['notes'] != null &&
                      (bookingData!['notes'] as String).isNotEmpty)
                    _bookingInfoRow(
                      HugeIcons.strokeRoundedNote01,
                      'Notas',
                      bookingData['notes'].toString(),
                      isDark,
                    ),
                  const SizedBox(height: 16),
                  if (isBusinessMode) ...[
                    if (currentStatus == 'pending')
                      Row(
                        children: [
                          Expanded(
                            child: _mgmtButton(
                              'Confirmar',
                              CkColors.success500,
                              () => updateStatus('confirmed'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _mgmtButton(
                              'Cancelar',
                              CkColors.error500,
                              () => updateStatus('cancelled'),
                            ),
                          ),
                        ],
                      )
                    else if (currentStatus == 'confirmed')
                      _mgmtButton(
                        'Iniciar servicio',
                        CkColors.info500,
                        () => updateStatus('in_progress'),
                      )
                    else if (currentStatus == 'in_progress')
                      _mgmtButton(
                        'Marcar completado',
                        CkColors.primary500,
                        () => updateStatus('completed'),
                      ),
                  ] else ...[
                    if (currentStatus == 'pending')
                      _mgmtButton(
                        'Cancelar reserva',
                        CkColors.error500,
                        () => updateStatus('cancelled'),
                      ),
                  ],
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        if (isBusinessMode) {
                          context.push(
                            '/business/bookings/$numericId',
                          );
                        } else {
                          // Cliente: abre el sheet via ConnekSheet en
                          // /client/booking?id=X (deep-linkable, sin
                          // perder la lista de fondo).
                          context.go('/client/booking?id=$numericId');
                        }
                      },
                      icon: const Icon(
                        HugeIcons.strokeRoundedArrowUpRight01,
                        size: 16,
                      ),
                      label: Text(
                        'Ver detalles completos',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _bookingInfoRow(
    IconData icon,
    String label,
    String value,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: isDark ? CkColors.white54 : CkColors.black45),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: isDark ? CkColors.white54 : CkColors.black45,
              fontWeight: FontWeight.w600,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: isDark ? CkColors.neutral0 : CkColors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mgmtButton(String label, Color color, VoidCallback onPressed) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: CkColors.neutral0,
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  String _formatBookingDate(dynamic scheduledAt) {
    try {
      final dt = DateTime.parse(scheduledAt.toString()).toLocal();
      return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}  ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return scheduledAt.toString();
    }
  }

  Future<void> _initiateCall(
    Map<String, dynamic>? contactInfo, {
    bool isVideo = true,
  }) async {
    if (contactInfo == null) return;
    // `receiverId` is the original contact id (business_id if contact is a
    // business, client_id otherwise). It's what we persist to /calls/start
    // as `receiver_id` so the backend can key the row correctly.
    //
    // `signalReceiverClientId` is ALWAYS a client_id and is what we use to
    // subscribe to the signaling channel (channels are always keyed by
    // user:<client_id> even when the contact is a business — we have to
    // resolve the business's owner_client_id to get there).
    //
    // Before this fix the two were collapsed into one variable, so we were
    // sending `receiver_id=<owner_client_id>` alongside `receiver_type=
    // 'business'`, which gave the backend inconsistent keys and the call
    // never showed up in Llamadas for business contacts.
    int receiverId = contactInfo['id'] ?? 0;
    if (receiverId == 0) return;
    int signalReceiverClientId = receiverId;

    if (contactInfo['is_business'] == true) {
      try {
        final res = await _supabase
            .from('business')
            .select('owner_client_id')
            .eq('id', receiverId)
            .maybeSingle();
        if (res != null && res['owner_client_id'] != null) {
          signalReceiverClientId = (res['owner_client_id'] as num).toInt();
        }
      } catch (e) {
        debugPrint('Error resolving business owner: $e');
      }
    }

    if (signalReceiverClientId == _myClientId || receiverId == _myBusinessId) {
      _snack('No puedes llamarte a ti mismo');
      return;
    }
    String myName = 'Usuario';
    String? myImage;
    int myId = _myClientId;
    try {
      if (_myClientId != 0) {
        final res = await _supabase
            .from('client')
            .select('first_name, last_name, photo_id')
            .eq('id', _myClientId)
            .single();
        final fName = res['first_name'] ?? '';
        final lName = res['last_name'] ?? '';
        myName = '$fName $lName'.trim();
        if (myName.isEmpty) myName = 'Usuario';
        if (res['photo_id'] != null &&
            res['photo_id'].toString().startsWith('http'))
          myImage = res['photo_id'];
      }
    } catch (_) {}
    // Originate the call. Three independent paths run in parallel and
    // the receiver only needs ONE to land:
    //   1. Backend /calls/start → APNs/VoIP + FCM (wakes killed app).
    //   2. Realtime broadcast to user:<id> (wakes foreground app).
    //   3. Caller navigates to outgoing-call screen immediately.
    //
    // Previously every step was awaited sequentially:
    //   await /calls/start  (30s default RPC timeout when WS saturated)
    //   await subscribe()   (no timeout — could block indefinitely)
    //   inside subscribe callback: send broadcast + push /call
    // If ANY of those stalled, the user perceived "I called but nothing
    // happens — the receiver never rang". This is exactly the
    // intermittent bug reported as "la llamada se hace cuando quiere":
    // the WS subscribe ack never came back, so neither the navigation
    // nor the broadcast fired.
    //
    // The fix is to fire-and-forget both backend hits and navigate
    // synchronously. The realtime broadcast still goes out, the
    // backend still writes the call_log + fans out APNs/FCM, but the
    // user-visible UI flips into "Llamando…" the instant they tap.
    final callId = DateTime.now().millisecondsSinceEpoch.toString();
    final channelName = 'user:$signalReceiverClientId';
    debugPrint('📡 [Chat] Initiating call $callId to $channelName');

    final isBusinessMode = ref.read(userModeProvider);
    final callerId = (isBusinessMode && _myBusinessId != 0)
        ? _myBusinessId
        : _myClientId;
    final callerType =
        (isBusinessMode && _myBusinessId != 0) ? 'business' : 'client';
    final receiverType =
        (contactInfo['is_business'] == true) ? 'business' : 'client';

    final payload = {
      'call_id': callId,
      'conversation_id': conversationId,
      'caller': {
        'id': _myClientId,
        'name': myName,
        'profile_image': myImage,
        'isVideo': isVideo,
        'is_video': isVideo,
      },
    };

    // 1. Hit /calls/start FIRST con timeout corto (3 s). Si el
    //    backend responde con `handoff: true` significa que el
    //    negocio receptor tiene `auto_answer_with_luci=TRUE` y ya
    //    minteó la sesión Luci — vamos directo a LuciCallPage SIN
    //    pasar por la pantalla normal /call/<id>. El receptor del
    //    lado del negocio NO se entera (no hay push/broadcast).
    //
    //    Si el backend responde normal o timea, navegamos al flujo
    //    de llamada humana de siempre. Esto preserva la latencia
    //    del fix anterior (caller ve "Llamando…" rápido) pero
    //    permite el desvío a Luci sin un round-trip extra.
    Map<String, dynamic>? handoff;
    try {
      final callIdInt = int.tryParse(callId);
      final res = await ref
          .read(apiClientProvider)
          .post(
            '/calls/start',
            body: {
              'id': callIdInt ?? callId,
              'caller_id': callerId,
              'receiver_id': receiverId,
              'caller_type': callerType,
              'receiver_type': receiverType,
              'is_video': isVideo,
            },
          )
          .timeout(const Duration(seconds: 3));
      if (res is Map && res['handoff'] == true) {
        handoff = Map<String, dynamic>.from(res);
        debugPrint('🤖 [Chat] /calls/start handoff to Luci: ${handoff['business']}');
      } else {
        debugPrint('✅ [Chat] /calls/start OK callId=$callId');
      }
    } catch (e) {
      debugPrint('⚠️ [Chat] /calls/start failed (non-fatal): $e');
    }

    if (!mounted) return;
    if (handoff != null && (handoff['signed_url'] as String?)?.isNotEmpty == true) {
      // Caller pivots into LuciCallPage. The receiver business stays
      // undisturbed — no realtime broadcast needed in this branch.
      final biz = (handoff['business'] as Map?) ?? const {};
      final agent = (handoff['agent'] as Map?) ?? const {};
      context.push(
        '/luci-call/$callId',
        extra: {
          'signed_url': handoff['signed_url'],
          'business_name': biz['name'] ?? contactInfo['name'] ?? 'Negocio',
          'business_avatar': biz['profile_url'] ?? contactInfo['image'],
          'agent_name': agent['name'] ?? 'Asistente',
          'session_id': handoff['session_id'],
          'conversation_id': handoff['conversation_id'] ?? conversationId,
          'is_video': handoff['is_video'] ?? isVideo,
        },
      );
      return;
    }

    // 2. Navigate to the regular call screen (human → human path).
    context.push(
      '/call/$callId?isCaller=true&isVideo=$isVideo&receiverId=$signalReceiverClientId',
      extra: {
        'name': contactInfo['name'],
        'image': contactInfo['image'],
        'conversationId': conversationId,
      },
    );

    // 3. Realtime fan-out. Two sends 600 ms apart to cover the race
    // where the receiver's subscription is settling a beat after
    // ours; receiver dedupes by call_id. If the SUBSCRIBE ack never
    // lands within 4 s we still attempt the send — Supabase queues
    // a single broadcast on the channel and flushes it once the ack
    // arrives.
    // ignore: discarded_futures
    () async {
      final receiverChannel = _supabase.channel(channelName);
      try {
        final ack = Completer<void>();
        receiverChannel.subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.subscribed &&
              !ack.isCompleted) {
            ack.complete();
          }
        });
        await ack.future.timeout(
          const Duration(seconds: 4),
          onTimeout: () {},
        );
        try {
          await receiverChannel.sendBroadcastMessage(
            event: 'incoming_call',
            payload: payload,
          );
          debugPrint('✅ [Chat] broadcast 1 sent for callId=$callId');
        } catch (e) {
          debugPrint('⚠️ [Chat] broadcast 1 failed: $e');
        }
        await Future<void>.delayed(const Duration(milliseconds: 600));
        try {
          await receiverChannel.sendBroadcastMessage(
            event: 'incoming_call',
            payload: payload,
          );
          debugPrint('✅ [Chat] broadcast 2 sent for callId=$callId');
        } catch (_) {}
      } finally {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        try {
          await _supabase.removeChannel(receiverChannel);
        } catch (_) {}
      }
    }();
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;
    try {
      final int conversationId = int.tryParse(widget.chatId) ?? 0;
      await ref.read(chatProvider.notifier).sendMessage(conversationId, text);
      Future.delayed(const Duration(milliseconds: 100), _scrollToBottom);
    } catch (e) {
      if (mounted) _snack('Error enviando mensaje: $e');
    }
  }

  Future<void> _sendAudio(String path, int duration) async {
    _snack(
      ref.read(translationProvider).value?['chat_uploading'] ?? 'Subiendo...',
    );
    try {
      final file = XFile(path);
      final bytes = await file.readAsBytes();
      final conversationId = int.tryParse(widget.chatId) ?? 0;
      final url = await ref
          .read(chatProvider.notifier)
          .uploadFile(bytes, file.name, conversationId);
      if (url != null) {
        final content = jsonEncode({'url': url, 'duration_ms': duration});
        await ref
            .read(chatProvider.notifier)
            .sendMessage(conversationId, content, contentType: 'audio');
      } else {
        if (mounted) _snack('Error al subir el audio');
      }
    } catch (e) {
      if (mounted) _snack('Error: $e');
    }
  }

  void _markAsRead(int messageId) {
    // Column 'status' removed from DB. Silencing for stability.
    /*
    _supabase
        .from('messages')
        .update({'status': 'read'})
        .eq('id', messageId)
        .eq('status', 'sent')
        .then((_) => debugPrint('Message $messageId marked as read'));
    */
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultBg = Theme.of(context).scaffoldBackgroundColor;
    // Theme background overrides the scaffold color. If a background image
    // is set, the Scaffold stays the default and we paint the image as a
    // full-bleed layer behind the body.
    final bgColor = _chatTheme?.background ?? defaultBg;
    final bgImagePath = _chatTheme?.backgroundImagePath;
    final int conversationId = int.tryParse(widget.chatId) ?? 0;

    final chatsAsync = ref.watch(chatProvider);
    ChatConversation? currentChat;
    Map<String, dynamic>? contactInfo;
    bool gregActive = false;
    bool isGroupChat = false;
    final chats = chatsAsync.asData?.value ?? [];
    if (chats.isNotEmpty) {
      final chat = chats.firstWhere(
        (c) => c.id == conversationId,
        orElse: () =>
            ChatConversation(id: 0, contact: {}, createdAt: DateTime.now()),
      );
      if (chat.id != 0) {
        currentChat = chat;
        contactInfo = chat.contact;
        gregActive = chat.botActive;
        isGroupChat = chat.isGroup;
      }
    }

    final contactName =
        currentChat?.displayName ?? contactInfo?['name'] ?? 'Cargando...';
    final contactImage = currentChat?.displayImage ?? contactInfo?['image'];

    return SwipeBackWrapper(
      enabled: !widget.isEmbedded,
      onBack: () {
        final router = GoRouter.of(context);
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
          return;
        }
        if (router.canPop()) {
          router.pop();
          return;
        }
        context.go('/chats');
      },
      child: Scaffold(
        backgroundColor: bgColor,

        appBar: AppBar(
          centerTitle: true,
          toolbarHeight: 60,
          backgroundColor: bgColor.withValues(alpha: 0.95),
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          iconTheme: IconThemeData(color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
          leading: widget.isEmbedded
              ? null
              : IconButton(
                  iconSize: 28,
                  icon: Icon(
                    HugeIcons.strokeRoundedArrowLeft01,
                    color: isDark
                        ? CkColors.info600
                        : CkColors.info500,
                  ),
                  onPressed: () {
                    if (_showAttachPanel) {
                      _closePanel();
                      return;
                    }
                    final router = GoRouter.of(context);
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                      return;
                    }
                    if (router.canPop()) {
                      router.pop();
                      return;
                    }
                    context.go('/chats');
                  },
                ),
          title: _chatSearchActive
              ? TextField(
                  controller: _chatSearchCtrl,
                  focusNode: _chatSearchFocus,
                  autofocus: true,
                  style: TextStyle(
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    fontSize: 15,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Buscar en este chat',
                    hintStyle: TextStyle(
                      color: isDark ? CkColors.white54 : CkColors.black54,
                      fontSize: 15,
                    ),
                    border: InputBorder.none,
                  ),
                  onChanged: (v) =>
                      setState(() => _chatSearchQuery = v.trim().toLowerCase()),
                )
              : GestureDetector(
                  onTap: () async {
                    if (isGroupChat) return;
                    if (contactInfo != null) {
                      if (contactInfo['is_business'] == true) {
                        context.push('/public/business/${contactInfo['id']}');
                      } else {
                        try {
                          final contactId = contactInfo['id'];
                          if (contactId != null) {
                            final res = await _supabase
                                .from('client')
                                .select()
                                .eq('id', contactId)
                                .maybeSingle();
                            if (res != null) {
                              final contact = ContactDetails.fromJson(res);
                              if (context.mounted)
                                context.push(
                                  '/user/$contactId',
                                  extra: contact,
                                );
                            } else {
                              if (context.mounted)
                                context.push('/user/$contactId');
                            }
                          }
                        } catch (e) {
                          debugPrint('Error navigating to profile: $e');
                        }
                      }
                    }
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundImage:
                            contactImage != null &&
                                contactImage.isNotEmpty &&
                                (contactImage.startsWith('http') ||
                                    contactImage.startsWith('https'))
                            ? CachedNetworkImageProvider(contactImage)
                            : null,
                        backgroundColor: isDark ? CkBnk.bnk1
                            : CkColors.neutral300,
                        child:
                            contactImage == null ||
                                contactImage.isEmpty ||
                                (!contactImage.startsWith('http') &&
                                    !contactImage.startsWith('https'))
                            ? Icon(
                                HugeIcons.strokeRoundedUser,
                                size: 20,
                                color: isDark ? CkColors.neutral0 : CkColors.black54,
                              )
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          contactName,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
          actions: [
            if (_chatSearchActive)
              IconButton(
                icon: Icon(
                  Icons.close,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
                onPressed: () {
                  _chatSearchCtrl.clear();
                  setState(() {
                    _chatSearchActive = false;
                    _chatSearchQuery = '';
                  });
                },
              ),
            if (!_chatSearchActive && !isGroupChat)
              IconButton(
                iconSize: 28,
                icon: Icon(
                  HugeIcons.strokeRoundedCall,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
                onPressed: () => _initiateCall(contactInfo, isVideo: false),
              ),
            if (!_chatSearchActive && !isGroupChat)
              IconButton(
                iconSize: 28,
                icon: Icon(
                  HugeIcons.strokeRoundedVideo01,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
                onPressed: () => _initiateCall(contactInfo, isVideo: true),
              ),
            // Group calls: WhatsApp-style affordances. Tapping either icon
            // opens a member picker — the chosen member gets a 1:1 call
            // (true mesh group calls would need extra backend wiring).
            if (!_chatSearchActive && isGroupChat)
              IconButton(
                iconSize: 28,
                icon: Icon(
                  HugeIcons.strokeRoundedCall,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
                onPressed: () => _pickGroupMemberToCall(isVideo: false),
              ),
            if (!_chatSearchActive && isGroupChat)
              IconButton(
                iconSize: 28,
                icon: Icon(
                  HugeIcons.strokeRoundedVideo01,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
                onPressed: () => _pickGroupMemberToCall(isVideo: true),
              ),
            if (!_chatSearchActive)
              PopupMenuButton<String>(
                iconSize: 28,
                icon: Icon(
                  HugeIcons.strokeRoundedMoreVertical,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
                color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                onSelected: (value) async {
                  // ── Group-only menu actions ──
                  if (value == 'group_info') {
                    await _showGroupInfo();
                    return;
                  }
                  if (value == 'group_files') {
                    _showGroupFiles();
                    return;
                  }
                  if (value == 'group_search') {
                    _openChatSearchBar();
                    return;
                  }
                  if (value == 'group_mute') {
                    final next = !_isMuted;
                    await MutedGroups.setMuted(conversationId, next);
                    // Sync the flag to group_members so the connek-ai push
                    // fan-out also skips this member when muted.
                    if (_myClientId != 0) {
                      try {
                        await _supabase
                            .from('group_members')
                            .update({'muted': next})
                            .eq('conversation_id', conversationId)
                            .eq('client_id', _myClientId);
                      } catch (e) {
                        debugPrint('[chat_page] mute sync failed: $e');
                      }
                    }
                    if (!mounted) return;
                    setState(() => _isMuted = next);
                    _snack(
                      next
                          ? 'Notificaciones silenciadas para este grupo'
                          : 'Notificaciones activadas para este grupo',
                    );
                    return;
                  }
                  if (value == 'group_ephemeral') {
                    await _openEphemeralPicker();
                    return;
                  }
                  if (value == 'group_theme') {
                    await _openChatThemePage();
                    return;
                  }
                  if (value == 'group_more') {
                    await _showGroupMoreMenu();
                    return;
                  }

                  if (value == 'view_profile') {
                    if (contactInfo != null) {
                      if (contactInfo['is_business'] == true) {
                        context.push('/public/business/${contactInfo['id']}');
                      } else {
                        try {
                          final contactId = contactInfo['id'];
                          if (contactId != null) {
                            final res = await _supabase
                                .from('client')
                                .select()
                                .eq('id', contactId)
                                .maybeSingle();
                            if (res != null) {
                              final contact = ContactDetails.fromJson(res);
                              if (context.mounted)
                                context.push(
                                  '/user/$contactId',
                                  extra: contact,
                                );
                            } else {
                              if (context.mounted)
                                context.push('/user/$contactId');
                            }
                          }
                        } catch (e) {
                          debugPrint('Error navigating to profile: $e');
                        }
                      }
                    }
                  }
                  if (value == 'block') _snack('Usuario reportado/bloqueado');
                  if (value == 'greg_toggle') {
                    ref
                        .read(chatProvider.notifier)
                        .setGregActive(conversationId, !gregActive);
                  }
                  if (value == 'luci_call') {
                    final contactId = contactInfo?['id'];
                    if (_luciAgentId != null) {
                      context.push(
                        '/luci/test/$_luciAgentId/$_myBusinessId',
                        extra: contactId is int
                            ? contactId
                            : (contactId != null
                                  ? int.tryParse(contactId.toString())
                                  : null),
                      );
                    } else {
                      _snack(
                        'Luci no está configurada o activa para este negocio',
                      );
                    }
                  }
                  // Chat-action handlers (negotiate / catalog / quote / book /
                  // pay / rate / notifications) live in the "+" panel now —
                  // they used to fan out from this onSelected when the 3-dot
                  // menu carried them. The host still wires the same
                  // _sendChatAction(...) calls through the ModernChatInput
                  // callbacks, so behavior is preserved.
                },
                // Chat actions (Negociar / Cotización / Reservar / Catálogo /
                // Calificar / Notificaciones) were moved into the "+" panel.
                // The 3-dot menu now only carries safety/identity actions:
                // Ver perfil + Bloquear/Reportar.
                itemBuilder: (_) => isGroupChat
                    ? _buildGroupMenuItems(isDark)
                    : [
                        PopupMenuItem(
                          value: 'view_profile',
                          child: Row(
                            children: [
                              Icon(
                                Icons.person_outline,
                                size: 20,
                                color: isDark
                                    ? CkColors.white54
                                    : CkColors.neutral600,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Ver perfil',
                                style: TextStyle(
                                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'block',
                          child: Row(
                            children: const [
                              Icon(
                                Icons.block,
                                size: 20,
                                color: CkColors.error600,
                              ),
                              SizedBox(width: 12),
                              Text(
                                'Bloquear / Reportar',
                                style: TextStyle(
                                  color: CkColors.error600,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (bgImagePath != null) ChatBackgroundLayer(path: bgImagePath),
            SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: _showAttachPanel ? _closePanel : null,
                      child: StreamBuilder<List<ChatMessage>>(
                        stream: _messagesStream,
                        builder: (context, snapshot) {
                          if (snapshot.hasError)
                            return const Center(
                              child: Text(
                                'Error',
                                style: TextStyle(color: CkColors.error500),
                              ),
                            );
                          if (snapshot.connectionState ==
                                  ConnectionState.waiting ||
                              _myClientId == 0) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          var messages = snapshot.data ?? [];
                          // Local "vaciar chat" — hide everything before the
                          // cutoff this user picked, only on this device.
                          final clearedAt = _clearedAt;
                          if (clearedAt != null) {
                            messages = messages
                                .where(
                                  (m) => m.createdAt.toUtc().isAfter(clearedAt),
                                )
                                .toList();
                          }
                          // Disappearing-messages: hide rows older than the TTL.
                          final ttl = _ephemeralSeconds;
                          if (ttl != null && ttl > 0) {
                            final cutoff = DateTime.now().toUtc().subtract(
                              Duration(seconds: ttl),
                            );
                            messages = messages
                                .where(
                                  (m) => m.createdAt.toUtc().isAfter(cutoff),
                                )
                                .toList();
                          }
                          // Apply in-chat search filter when active.
                          if (_chatSearchQuery.isNotEmpty) {
                            messages = messages
                                .where(
                                  (m) => m.content.toLowerCase().contains(
                                    _chatSearchQuery,
                                  ),
                                )
                                .toList();
                          }
                          if (messages.isEmpty) {
                            return Center(
                              child: Text(
                                _chatSearchQuery.isNotEmpty
                                    ? 'Sin resultados para "${_chatSearchCtrl.text}"'
                                    : 'No hay mensajes',
                                style: TextStyle(
                                  color: isDark
                                      ? CkColors.neutral600
                                      : CkColors.neutral400,
                                ),
                              ),
                            );
                          }

                          return ListView.builder(
                            controller: _scrollController,
                            reverse: true,
                            padding: const EdgeInsets.only(
                              top: 8,
                              bottom: 20,
                              left: 16,
                              right: 16,
                            ),
                            itemCount: messages.length,
                            itemBuilder: (context, index) {
                              final msg = messages[index];
                              final bool isMe =
                                  (msg.sender == _myClientId ||
                                  msg.sender == _myBusinessId);

                              // For group chats, use the SENDER's avatar + name
                              // for incoming messages (not the shared group ones).
                              String? rowContactImage = contactImage;
                              String? rowContactName = contactName;
                              if (isGroupChat && !isMe) {
                                final senderInfo =
                                    _groupMembersInfo[msg.sender];
                                if (senderInfo != null) {
                                  rowContactImage =
                                      senderInfo['_avatar_url'] as String?;
                                  rowContactName =
                                      senderInfo['_display_name'] as String?;
                                }
                              }

                              if (!isMe && msg.status != 'read') {
                                return VisibilityDetector(
                                  key: Key('msg_${msg.id}'),
                                  onVisibilityChanged: (info) {
                                    if (info.visibleFraction > 0.9) {
                                      // Trigger batch read when seeing unread messages
                                      _markEntireChatAsRead();
                                    }
                                  },
                                  child: _buildMessage(
                                    msg,
                                    isMe,
                                    context,
                                    contactImage: rowContactImage,
                                    contactName: rowContactName,
                                    isDark: isDark,
                                    isGroup: isGroupChat,
                                  ),
                                );
                              }

                              return _buildMessage(
                                msg,
                                isMe,
                                context,
                                contactImage: rowContactImage,
                                contactName: rowContactName,
                                isDark: isDark,
                                isGroup: isGroupChat,
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),

                  Builder(
                    builder: (_) {
                      // Two indicator sources can fire here: the existing
                      // Supabase-broadcast human typing flag, and the passive
                      // Greg status WS. When Greg is working we prefer its
                      // label; otherwise we fall back to the partner's name.
                      final isGregThinking = _gregStatus != 'idle';
                      final showTyping =
                          _isPartnerTyping || isGregThinking;
                      if (!showTyping) return const SizedBox.shrink();
                      final label = isGregThinking
                          ? 'Greg · $_gregStatus'
                          : _partnerTypingName;
                      final photo = isGregThinking
                          ? 'assets/images/Greg_Card_M.png'
                          : _partnerTypingPhoto;
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                          child: TypingIndicator(
                            isDark: isDark,
                            partnerName: label,
                            partnerPhoto: photo,
                          ),
                        ),
                      );
                    },
                  ),

                  ModernChatInput(
                    onSendMessage: (text, {contentType}) => _sendMessage(text),
                    onSendFile: (file, type) =>
                        _uploadAndSend(XFile(file.path), type),
                    onTypingStart: () => _sendTypingStatus(true),
                    onTypingStop: () => _sendTypingStatus(false),
                    // Reflects the currently-active mode toggle. When the user is
                    // viewing this chat as a client, `isBusinessMode` is false
                    // and the + menu shows "Solicitar Factura" instead of
                    // "Solicitar Pago".
                    isBusinessMode: ref.watch(userModeProvider),
                    hasPendingInvoice: _hasPendingInvoiceForUser,
                    hasRequestedService: _hasRequestedService,
                    // Greg avatar toggle — visible ONLY on the business
                    // owner's side (when this user is in business mode and
                    // it's a 1:1 chat). The client doesn't get the
                    // toggle: Greg is the empresario's tool to delegate
                    // replies to the AI, not something the client should
                    // be flipping.
                    gregToggleEnabled:
                        !isGroupChat && ref.watch(userModeProvider),
                    gregActive: gregActive,
                    gregImage: 'assets/images/Greg_Card_M.png',
                    onGregToggle: () {
                      ref
                          .read(chatProvider.notifier)
                          .setGregActive(conversationId, !gregActive);
                    },
                    onRequestPayment: _showInvoiceCreator,
                    onRequestInvoice: _sendInvoiceRequestToBusiness,
                    onPayOrViewInvoice: _showUserInvoicesSheet,
                    // Chat-actions migrated from the 3-dot menu — same payloads
                    // the PopupMenuButton built before.
                    onActionNegotiate: () => _sendChatAction(jsonEncode({
                      'action': 'one-action',
                      'title': 'Negociación',
                      'description':
                          '¿Te gustaría iniciar una negociación sobre el servicio?',
                      'button': {
                        'label': 'Iniciar negociación',
                        'value': 'start_negotiation',
                        'style': 'primary',
                      },
                    })),
                    onActionCatalog: () => _sendChatAction(jsonEncode({
                      'action': 'one-action',
                      'title': 'Servicios / Catálogo',
                      'description':
                          'Solicitar el catálogo de servicios disponibles',
                      'button': {
                        'label': 'Ver catálogo',
                        'value': 'view_catalog',
                      },
                    })),
                    onActionQuote: () => _sendChatAction(jsonEncode({
                      'action': 'one-action',
                      'title': 'Solicitar cotización',
                      'description':
                          '¿Deseas solicitar una cotización para un servicio?',
                      'button': {
                        'label': 'Solicitar cotización',
                        'value': 'request_quote',
                      },
                    })),
                    onActionBook: () => _sendChatAction(jsonEncode({
                      'action': 'one-action',
                      'title': 'Reservar',
                      'description': '¿Te gustaría hacer una reserva?',
                      'button': {
                        'label': 'Reservar ahora',
                        'value': 'start_booking',
                        'style': 'success',
                      },
                    })),
                    onActionRate: () => _sendChatAction(jsonEncode({
                      'action': 'single-selection',
                      'title': '¿Cómo calificarías tu experiencia?',
                      'options': [
                        {'label': '⭐', 'value': '1'},
                        {'label': '⭐⭐', 'value': '2'},
                        {'label': '⭐⭐⭐', 'value': '3'},
                        {'label': '⭐⭐⭐⭐', 'value': '4'},
                        {'label': '⭐⭐⭐⭐⭐', 'value': '5'},
                      ],
                    })),
                    onActionNotifications: () =>
                        _sendChatAction(jsonEncode({
                      'action': 'one-action',
                      'title': 'Notificaciones / Seguimiento',
                      'description':
                          'Activa las notificaciones para recibir actualizaciones de este negocio',
                      'button': {
                        'label': 'Activar notificaciones',
                        'value': 'enable_notifications',
                        'style': 'primary',
                      },
                    })),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessage(
    ChatMessage msg,
    bool isMe,
    BuildContext context, {
    String? contactImage,
    String? contactName,
    required bool isDark,
    bool isGroup = false,
  }) {
    return ChatMessageRow(
      content: msg.content,
      contentType: msg.contentType,
      isMe: isMe,
      isDark: isDark,
      createdAt: msg.createdAt,
      status: msg.status,
      senderClient: msg.senderClient,
      senderBot: msg.senderBot,
      contactImage: contactImage,
      contactName: contactName,
      myBubbleColor: _chatTheme?.myBubble,
      partnerBubbleColor: _chatTheme?.partnerBubble,
      translations: ref.read(translationProvider).value ?? const {},
      onPayInvoice:
          ({
            required double amount,
            required String currency,
            String? invoiceId,
            String? quoteId,
            bool forceStripe = false,
          }) => _showPaymentModal(
            amount: amount,
            currency: currency,
            invoiceId: invoiceId,
            quoteId: quoteId,
            forceStripe: forceStripe,
          ),
      onUploadProof: ({String? quoteId, double? amount, String? invoiceId}) =>
          _uploadPaymentProof(
            quoteId: quoteId,
            amount: amount,
            invoiceId: invoiceId,
          ),
      onVerifyPayment: (approved) => _verifyPayment(msg.content, approved),
      onChatAction: (value) {
        // If the chat_action came FROM Greg (or any bot), the user's tap is
        // a step in a multi-turn flow — forward the picked `value` as a
        // regular text message so Greg sees the selection on his next
        // turn and continues the booking / picker flow. Without this the
        // conversation stalls because Greg never hears about the choice.
        // We skip this forward when the message is from the user themselves
        // (e.g. the rating chips the client app generates locally), which
        // would otherwise loop back as a user-to-self message.
        if (msg.senderBot == true && value.trim().isNotEmpty) {
          final conversationId = int.tryParse(widget.chatId) ?? 0;
          if (conversationId > 0) {
            ref.read(chatProvider.notifier).sendMessage(
                  conversationId,
                  value,
                  contentType: 'text',
                );
            Future.delayed(const Duration(milliseconds: 100), _scrollToBottom);
          }
        }
        String readable = '';
        switch (value) {
          case 'start_negotiation':
            readable = 'Iniciando negociación...';
            break;
          case 'view_catalog':
            readable = 'Abriendo catálogo...';
            break;
          case 'request_quote':
            readable = 'Solicitando cotización...';
            break;
          case 'start_booking':
            readable = 'Iniciando reserva...';
            break;
          case 'view_invoices':
            readable = 'Abriendo facturas...';
            break;
          case 'enable_notifications':
            readable = 'Notificaciones activadas';
            break;
          case '1':
          case '2':
          case '3':
          case '4':
          case '5':
            readable = '¡Gracias por calificar con $value estrellas!';
            break;
          default:
            readable = 'Acción confirmada';
            break;
        }
        _snack(readable);

        // Automáticamente enviar la opción de calificar si finaliza una interacción clave.
        if (value == 'start_booking' ||
            value == 'view_invoices' ||
            value == 'start_negotiation') {
          Future.delayed(const Duration(seconds: 1), () {
            if (mounted) {
              _sendChatAction(
                jsonEncode({
                  'action': 'single-selection',
                  'title': '¿Cómo calificarías tu experiencia?',
                  'options': [
                    {'label': '⭐', 'value': '1'},
                    {'label': '⭐⭐', 'value': '2'},
                    {'label': '⭐⭐⭐', 'value': '3'},
                    {'label': '⭐⭐⭐⭐', 'value': '4'},
                    {'label': '⭐⭐⭐⭐⭐', 'value': '5'},
                  ],
                }),
              );
            }
          });
        }
      },
      onManageBooking: (bookingId) => _showBookingManagement(bookingId),
      // Solo pasamos highlightBookingId mientras la animacion de
      // pulse no expiro (ver _activeHighlightBookingId timer en
      // initState). Despues queda null y la card se ve normal.
      highlightBookingId: _activeHighlightBookingId,
    );
  }
}

/// Full-screen group files browser with 3 tabs: Archivos / Documentos /
/// Enlaces. Loads all messages for the conversation once and filters them
/// per tab. The data source is the `messages` table directly (RLS-scoped
/// so only members see content), no backend round-trip needed.
class _GroupFilesPage extends StatefulWidget {
  final int conversationId;
  final bool isDark;
  const _GroupFilesPage({required this.conversationId, required this.isDark});

  @override
  State<_GroupFilesPage> createState() => _GroupFilesPageState();
}

class _GroupFilesPageState extends State<_GroupFilesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this);
  bool _loading = true;
  List<Map<String, dynamic>> _messages = const [];

  // Cached groupings — recomputed when _messages changes.
  List<Map<String, dynamic>> _media = const []; // image / video
  List<Map<String, dynamic>> _documents = const []; // document / pdf
  List<({Map<String, dynamic> msg, String url})> _links = const [];

  static final RegExp _urlRegex = RegExp(
    r'(https?:\/\/[^\s<>"]+)',
    caseSensitive: false,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await Supabase.instance.client
          .from('messages')
          .select(
            'id, content, content_type, sender, created_at, conversation_id',
          )
          .eq('conversation_id', widget.conversationId)
          .order('created_at', ascending: false);
      final all = (res as List)
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();

      final media = <Map<String, dynamic>>[];
      final docs = <Map<String, dynamic>>[];
      final links = <({Map<String, dynamic> msg, String url})>[];

      for (final m in all) {
        final type = (m['content_type'] as String? ?? 'text').toLowerCase();
        final content = (m['content'] as String? ?? '');
        if (type == 'image' || type == 'video') {
          media.add(m);
        } else if (type == 'document' || type == 'pdf' || type == 'file') {
          docs.add(m);
        } else if (type == 'text') {
          for (final match in _urlRegex.allMatches(content)) {
            links.add((msg: m, url: match.group(0)!));
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _messages = all;
        _media = media;
        _documents = docs;
        _links = links;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[GroupFiles] load failed: $e');
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: isDark ? CkColors.neutral0 : CkColors.neutral1000),
        title: Text(
          'Todos los archivos',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {
              // Search across files — placeholder for future enhancement.
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Búsqueda en archivos: próximamente'),
                ),
              );
            },
          ),
        ],
        bottom: TabBar(
          controller: _tab,
          indicatorColor: CkColors.info500,
          indicatorWeight: 3,
          labelColor: CkColors.info500,
          unselectedLabelColor: isDark ? CkColors.white54 : CkColors.black54,
          labelStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
          tabs: const [
            Tab(text: 'Archivos'),
            Tab(text: 'Documentos'),
            Tab(text: 'Enlaces'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tab,
              children: [
                _buildMediaTab(isDark),
                _buildDocumentsTab(isDark),
                _buildLinksTab(isDark),
              ],
            ),
    );
  }

  Widget _emptyState(String label, IconData icon, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 48, color: CkColors.neutral500),
            const SizedBox(height: 12),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                color: isDark ? CkColors.white60 : CkColors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMediaTab(bool isDark) {
    if (_media.isEmpty) {
      return _emptyState(
        'No hay imágenes ni videos compartidos en este chat.',
        Icons.image_outlined,
        isDark,
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemCount: _media.length,
      itemBuilder: (_, i) {
        final m = _media[i];
        final url = m['content']?.toString() ?? '';
        final isVideo = m['content_type'] == 'video';
        return GestureDetector(
          onTap: () {
            if (!url.startsWith('http')) return;
            if (isVideo) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  fullscreenDialog: true,
                  builder: (_) => VideoFullscreenPlayer(url: url),
                ),
              );
            } else {
              Navigator.of(context).push(
                MaterialPageRoute(
                  fullscreenDialog: true,
                  builder: (_) => ImageFullscreenViewer(url: url),
                ),
              );
            }
          },
          child: isVideo
              ? _GroupFileVideoThumb(url: url)
              : _GroupFileImageThumb(url: url),
        );
      },
    );
  }

  Widget _buildDocumentsTab(bool isDark) {
    if (_documents.isEmpty) {
      return _emptyState(
        'No hay documentos compartidos en este chat.',
        Icons.description_outlined,
        isDark,
      );
    }
    return ListView.separated(
      itemCount: _documents.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, color: isDark ? CkColors.white12 : CkColors.black12),
      itemBuilder: (_, i) {
        final m = _documents[i];
        final raw = m['content']?.toString() ?? '';
        // Try to parse JSON metadata; fall back to using the raw URL.
        Map<String, dynamic>? meta;
        try {
          if (raw.trimLeft().startsWith('{')) {
            meta = jsonDecode(raw) as Map<String, dynamic>;
          }
        } catch (_) {}
        final name = (meta?['name'] ?? meta?['filename'] ?? 'Documento')
            .toString();
        final ext =
            (meta?['type'] ?? (raw.contains('.') ? raw.split('.').last : 'pdf'))
                .toString()
                .toUpperCase();
        final sizeStr = meta?['size']?.toString();
        final created = DateTime.tryParse(m['created_at']?.toString() ?? '');
        final dateStr = created == null
            ? ''
            : '${created.day.toString().padLeft(2, '0')}/${created.month.toString().padLeft(2, '0')}/${created.year}';
        return ListTile(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: CkColors.info500.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: Text(
                ext.length > 4 ? ext.substring(0, 4) : ext,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: CkColors.info500,
                ),
              ),
            ),
          ),
          title: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontWeight: FontWeight.w500,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
          subtitle: Text(
            [
              if (sizeStr != null) sizeStr,
              if (dateStr.isNotEmpty) dateStr,
            ].join(' · '),
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
          ),
          onTap: () async {
            final url = (meta?['url'] ?? raw).toString();
            if (!url.startsWith('http')) return;
            // Force a sensible filename + extension on the saved file via
            // Supabase Storage's `?download=...` query param so the browser
            // doesn't keep the timestamp-prefixed path name.
            String fname = name == 'Documento'
                ? 'Documento.${ext.toLowerCase()}'
                : name;
            if (!fname.contains('.') && ext.toLowerCase() != 'file') {
              fname = '$fname.${ext.toLowerCase()}';
            }
            try {
              final uri = Uri.parse(url);
              final downloadUri = uri.replace(
                queryParameters: {...uri.queryParameters, 'download': fname},
              );
              await launchUrl(
                downloadUri,
                mode: LaunchMode.externalApplication,
                webOnlyWindowName: '_blank',
              );
            } catch (_) {}
          },
        );
      },
    );
  }

  Widget _buildLinksTab(bool isDark) {
    if (_links.isEmpty) {
      return _emptyState(
        'No hay enlaces compartidos en este chat.',
        Icons.link,
        isDark,
      );
    }
    return ListView.separated(
      itemCount: _links.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, color: isDark ? CkColors.white12 : CkColors.black12),
      itemBuilder: (_, i) {
        final entry = _links[i];
        final url = entry.url;
        final uri = Uri.tryParse(url);
        final host = uri?.host ?? url;
        return ListTile(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: CkColors.info500.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(Icons.link, color: CkColors.info500),
          ),
          title: Text(
            host,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontWeight: FontWeight.w500,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            url,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () async {
            try {
              await launchUrl(
                Uri.parse(url),
                mode: LaunchMode.externalApplication,
              );
            } catch (_) {}
          },
        );
      },
    );
  }
}

/// Image thumbnail tile used in the group-files "Archivos" grid. Falls back
/// to a broken-image icon if the URL fails to load.
class _GroupFileImageThumb extends StatelessWidget {
  final String url;
  const _GroupFileImageThumb({required this.url});

  @override
  Widget build(BuildContext context) {
    if (!url.startsWith('http')) {
      return Container(color: CkColors.neutral900);
    }
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (_, __) => Container(color: CkColors.neutral800),
      errorWidget: (_, __, ___) => Container(
        color: CkBnk.bnk1,
        child: const Icon(Icons.broken_image, color: CkColors.neutral500),
      ),
    );
  }
}

/// Video thumbnail tile — loads just the first frame via VideoPlayer (no
/// auto-play) and overlays a play icon + duration so the grid mirrors what
/// you see in the chat itself.
class _GroupFileVideoThumb extends StatefulWidget {
  final String url;
  const _GroupFileVideoThumb({required this.url});

  @override
  State<_GroupFileVideoThumb> createState() => _GroupFileVideoThumbState();
}

class _GroupFileVideoThumbState extends State<_GroupFileVideoThumb> {
  VideoPlayerController? _ctrl;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      await c.initialize();
      if (!mounted) {
        c.dispose();
        return;
      }
      setState(() {
        _ctrl = c;
        _ready = true;
      });
    } catch (e) {
      debugPrint('[GroupFileVideoThumb] init failed: $e');
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  String _format(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_ready && _ctrl != null)
          FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: _ctrl!.value.size.width,
              height: _ctrl!.value.size.height,
              child: VideoPlayer(_ctrl!),
            ),
          )
        else
          Container(color: CkColors.neutral900),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Color(0x66000000)],
            ),
          ),
        ),
        const Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xCC000000),
              shape: BoxShape.circle,
            ),
            child: Padding(
              padding: EdgeInsets.all(6),
              child: Icon(
                Icons.play_arrow_rounded,
                color: CkColors.neutral0,
                size: 22,
              ),
            ),
          ),
        ),
        if (_ready && _ctrl != null)
          Positioned(
            left: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0x99000000),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                _format(_ctrl!.value.duration),
                style: const TextStyle(
                  color: CkColors.neutral0,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
