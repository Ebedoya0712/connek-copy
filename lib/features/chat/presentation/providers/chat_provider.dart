import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/push/local_notifications.dart';
import '../../../../features/auth/providers/auth_provider.dart';
import '../../../../features/auth/providers/user_mode_provider.dart'; // Added
import '../../../../features/auth/providers/accounts_provider.dart';
// import '../../../core/theme/theme_provider.dart'; // Example, redundant if not used
// import 'package:connek_frontend/features/sell/providers/business_provider.dart'; // To get Business ID // REMOVED
// import 'package:connek_frontend/features/buy/providers/client_provider.dart';
// To get Client ID
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/muted_groups.dart';
import '../../data/last_read_store.dart';
import '../../data/cleared_chats.dart';

/// Shared AudioPlayer for the message-received notification sound.
/// `PlayerMode.lowLatency` is important — the default `mediaPlayer` on web
/// has to set up an HTMLAudioElement each time, which can no-op silently
/// on rapid-fire messages.
final AudioPlayer _messageNotificationPlayer = AudioPlayer()
  ..setPlayerMode(PlayerMode.lowLatency)
  ..setReleaseMode(ReleaseMode.release);

/// Fire-and-forget playback of the chat notification chime. Never awaited
/// because it's purely a UX nicety; if audio fails (autoplay policy on web,
/// missing asset, etc.) we don't want it to block message handling.
Future<void> _playMessageNotificationSound() async {
  try {
    debugPrint('🔔 Playing message notification chime…');
    // Reset + volume + play in one go. Doing `stop` first is redundant when
    // `setReleaseMode(release)` is set and it introduced a race on web where
    // the follow-up `play` started before the stop had fully settled,
    // leaving the chime silent.
    await _messageNotificationPlayer.setVolume(0.6);
    await _messageNotificationPlayer.play(
      AssetSource('sounds/message-notification.mp3'),
    );
    debugPrint('✅ Message notification chime started');
  } catch (e, st) {
    debugPrint('❌ Message notification sound failed: $e\n$st');
  }
}

// Models
class ChatMessage {
  final int id;
  final int conversationId;
  final String content;
  final String contentType;
  final int sender;
  final int receiver;
  final bool senderClient;
  final bool senderBot;
  final DateTime createdAt;
  final String status; // 'sending', 'sent', 'error', 'read'

  ChatMessage({
    required this.id,
    required this.conversationId,
    required this.content,
    required this.contentType,
    required this.sender,
    required this.receiver,
    required this.senderClient,
    this.senderBot = false,
    required this.createdAt,
    this.status = 'sent',
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'],
      conversationId: json['conversation_id'],
      content: json['content'],
      contentType: json['content_type'],
      sender: json['sender'],
      receiver: json['receiver'],
      senderClient: json['sender_client'] == true,
      senderBot: json['sender_bot'] == true,
      createdAt: DateTime.parse(json['created_at']),
      status: json['status'] ?? 'sent',
    );
  }

  ChatMessage copyWith({
    int? id,
    String? status,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      conversationId: conversationId,
      content: content,
      contentType: contentType,
      sender: sender,
      receiver: receiver,
      senderClient: senderClient,
      senderBot: senderBot,
      createdAt: createdAt,
      status: status ?? this.status,
    );
  }
}

class ChatConversation {
  final int id;
  final Map<String, dynamic> contact; // simplified for now
  final Map<String, dynamic>? lastMessage;
  final int unreadCount;
  final DateTime createdAt; // Added for sorting
  final bool botActive;
  final bool archived;
  final bool isGroup;
  final String? groupName;
  final String? groupImage;
  final List<Map<String, dynamic>> groupMembers;

  ChatConversation({
    required this.id,
    required this.contact,
    this.lastMessage,
    this.unreadCount = 0,
    required this.createdAt,
    this.botActive = false,
    this.archived = false,
    this.isGroup = false,
    this.groupName,
    this.groupImage,
    this.groupMembers = const [],
  });

  int get contactId => (contact['id'] as int?) ?? 0;
  bool get isBusiness => contact['is_business'] == true;

  /// Display name: group name if group, else contact name
  String get displayName =>
      isGroup ? (groupName ?? 'Grupo') : (contact['name'] ?? 'Unknown');

  /// Display image: group image if group, else contact image
  String? get displayImage => isGroup ? groupImage : contact['image'] as String?;

  DateTime get lastActivityTime {
    if (lastMessage != null && lastMessage!['created_at'] != null) {
      return DateTime.parse(lastMessage!['created_at']);
    }
    return createdAt;
  }

  factory ChatConversation.fromJson(Map<String, dynamic> json) {
    return ChatConversation(
      id: json['id'],
      contact: json['contact'] ?? {},
      lastMessage: json['last_message'],
      unreadCount: 0,
      createdAt: DateTime.parse(json['created_at']),
      botActive: json['bot_active'] == true,
      archived: json['archived'] == true,
      isGroup: json['is_group'] == true,
      groupName: json['group_name'] as String?,
      groupImage: json['group_image'] as String?,
    );
  }

  /// Build from /messages/contacts API response item.
  factory ChatConversation.fromApiContact(Map<String, dynamic> json) {
    final contact = json['contact'] as Map<String, dynamic>? ?? {};
    final lastMsg = json['last_message'] as Map<String, dynamic>?;
    final isGroup = json['is_group'] == true;
    final isBiz = contact['is_business'] == true;
    final entityId = isBiz
        ? (contact['business_id'] as num?)?.toInt()
        : (contact['client_id'] as num?)?.toInt();

    // Resolve photo_id to full URL
    String? image;
    final photoId = contact['photo_id']?.toString();
    if (photoId != null && photoId.isNotEmpty) {
      if (photoId.startsWith('http')) {
        image = photoId;
      } else if (!isGroup) {
        final bucket = isBiz ? 'business' : 'client';
        final path = photoId.contains('/') ? photoId : '$entityId/$photoId';
        image = Supabase.instance.client.storage.from(bucket).getPublicUrl(path);
      }
    }

    // If there's no last message, fallback to the conversation's created_at
    // date. This ensures newly created groups (which have no messages yet)
    // appear at the top of the chat list, while old empty chats remain sorted
    // by their historical creation date.
    final createdAt = lastMsg?['created_at'] != null
        ? DateTime.tryParse(lastMsg!['created_at'].toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0)
        : (json['created_at'] != null 
            ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.fromMillisecondsSinceEpoch(0)
            : DateTime.fromMillisecondsSinceEpoch(0));

    return ChatConversation(
      id: (json['id'] as num).toInt(),
      contact: {
        'id': entityId ?? 0,
        'client_id': (contact['client_id'] as num?)?.toInt(),
        'business_id': (contact['business_id'] as num?)?.toInt(),
        'name': contact['name'] ?? (isGroup ? (json['group_name'] ?? 'Grupo') : 'Unknown'),
        'image': image,
        'is_business': isBiz,
      },
      lastMessage: lastMsg,
      createdAt: createdAt,
      isGroup: isGroup,
      groupName: json['group_name'] as String?,
      groupImage: json['group_image'] as String?,
      archived: json['archived'] == true,
    );
  }

  ChatConversation copyWith({
    bool? archived,
    bool? botActive,
    Map<String, dynamic>? lastMessage,
    int? unreadCount,
    List<Map<String, dynamic>>? groupMembers,
    String? groupName,
    String? groupImage,
  }) {
    return ChatConversation(
      id: id,
      contact: contact,
      lastMessage: lastMessage ?? this.lastMessage,
      unreadCount: unreadCount ?? this.unreadCount,
      createdAt: createdAt,
      botActive: botActive ?? this.botActive,
      archived: archived ?? this.archived,
      isGroup: isGroup,
      groupName: groupName ?? this.groupName,
      groupImage: groupImage ?? this.groupImage,
      groupMembers: groupMembers ?? this.groupMembers,
    );
  }
}

// Provider
final chatProvider =
    AsyncNotifierProvider<ChatNotifier, List<ChatConversation>>(() {
      return ChatNotifier();
    });

class ChatNotifier extends AsyncNotifier<List<ChatConversation>> {
  SupabaseClient get _supabase => Supabase.instance.client;
  RealtimeChannel? _conversationsSubscription;
  RealtimeChannel? _messagesSubscription;

  // Local controllers for each conversation to inject optimistic messages.
  // Persistentes durante la sesión: no se cierran cuando ChatPage se va,
  // así re-entrar al chat es instantáneo. Se limpian todos en logout o
  // ref.invalidate(chatProvider) via _disposeAllMessageStreams().
  final Map<int, StreamController<List<ChatMessage>>> _messagesControllers = {};
  final Map<int, List<ChatMessage>> _localMessagesCache = {};
  final Map<int, StreamSubscription<dynamic>> _messagesSubs = {};

  int tempId = 0; // Class property to solve scope getter issues
  int? _cachedMyClientId; // Cached to avoid DB hit on every telemetry call

  /// Coalesces realtime invalidation bursts into a single refetch.
  ///
  /// Postgres-changes events fan out per-row, so a single SQL update on
  /// `conversations` (last-message-pointer bump, group-member sync,
  /// unread-count recompute…) can land 3-5 callbacks within ~50 ms.
  /// Each one used to call [ref.invalidateSelf] which triggered an
  /// API hit + full enrich, saturating both the WS layer and
  /// /messages/contacts. Field reports showed the chat list looping
  /// reconnects every ~200 ms — the symptom the user described as
  /// "la llamada se está mostrando en la app cuando quiere": the
  /// WS slots were burned re-fetching, so the incoming-call broadcast
  /// raced into a busy channel and arrived intermittently.
  /// 250 ms window covers a complete burst without making interactive
  /// updates feel laggy (a fresh message still surfaces well under
  /// half a second).
  Timer? _invalidateDebounce;
  void _debouncedInvalidate() {
    _invalidateDebounce?.cancel();
    _invalidateDebounce = Timer(const Duration(milliseconds: 250), () {
      ref.invalidateSelf();
    });
  }

  @override
  Future<List<ChatConversation>> build() async {
    final authState = ref.watch(authStateProvider);
    // Rebuild when user switches client/business mode
    ref.watch(accountsProvider);

    ref.onDispose(() {
      _invalidateDebounce?.cancel();
      _invalidateDebounce = null;
      _conversationsSubscription?.unsubscribe();
      _conversationsSubscription = null;
      _messagesSubscription?.unsubscribe();
      _messagesSubscription = null;
      // Cierra los streams de mensajes individuales (uno por chat)
      // que `getMessagesStream` mantuvo vivos durante la sesion. Sin
      // esto, ref.invalidate(chatProvider) (logout, switch de cuenta,
      // resume tras background) leakea controllers + subscriptions de
      // Supabase del usuario anterior.
      _disposeAllMessageStreams();
    });

    if (authState.value?.session == null) return [];

    // Hydrate muted-group preferences once so the realtime notification path
    // can read them synchronously via MutedGroups.isMuted(...).
    unawaited(MutedGroups.load());
    // Hydrate per-conversation last-read timestamps so the chat list can
    // compute unread badges from the server count.
    await LastReadStore.load();
    // Hydrate "vaciar chat" cutoffs so the chat list preview can hide
    // last-message snippets the user has already cleared on this device.
    await ClearedChatsStore.load();

    return fetchConversations();
  }

  Future<List<ChatConversation>> fetchConversations() async {
    try {
      final accounts = ref.read(accountsProvider).valueOrNull;
      final clientId = accounts?.clientId;
      final businessId = accounts?.businessId;
      if (clientId == null) return [];

      _cachedMyClientId = clientId;

      // Setup realtime subscriptions (once)
      if (_conversationsSubscription == null) {
        _initializeChatSubscription(clientId, businessId);
      }
      if (_messagesSubscription == null) {
        _initializeMessagesSubscription(clientId);
      }

      debugPrint(
        'ChatProvider: clientId=$clientId, businessId=$businessId',
      );

      // Single API call replaces all per-conversation Supabase queries.
      // Always request archived too; the client filters per-tab so we don't
      // depend on the backend filtering behavior.
      final queryParams = <String, dynamic>{
        'client_id': clientId,
        'include_archived': 'true',
      };
      if (businessId != null) queryParams['business_id'] = businessId;

      final response = await ref.read(apiClientProvider).get(
        '/messages/contacts',
        queryParameters: queryParams,
      );

      if (response == null || response['success'] != true) {
        debugPrint('ChatProvider: contacts API error: $response');
        return [];
      }

      final data = response['data'];
      final List<dynamic> items;
      if (data is List) {
        items = data;
      } else if (data is Map) {
        items = [data];
      } else {
        items = [];
      }

      // Debug: show what the /messages/contacts endpoint is returning per
      // row so we can tell whether `is_group` is reaching the client.
      for (final item in items) {
        if (item is Map) {
          debugPrint('[ChatProvider] raw item: id=${item['id']} '
              'is_group=${item['is_group']} '
              'group_name=${item['group_name']} '
              'contact_name=${(item['contact'] as Map?)?['name']}');
        }
      }

      var conversations = items
          .map((item) => ChatConversation.fromApiContact(item as Map<String, dynamic>))
          .toList();

      // Backend bypass: if /messages/contacts didn't return is_group / group_name
      // (PostgREST schema cache lag, stale Heroku deploy, etc.), query Supabase
      // directly for those columns and patch the local objects. This way the
      // group filter and group rendering work even when the backend is behind.
      try {
        final ids = conversations.map((c) => c.id).toList();
        if (ids.isNotEmpty) {
          // We also pull `bot_active` here because the /messages/contacts
          // endpoint doesn't include it in its response. Without this
          // enrichment, every realtime refetch would reset Greg's
          // toggle to false and the avatar would flash colour-then-gray
          // the moment the user activated him.
          final groupRows = await _supabase
              .from('conversations')
              .select('id, is_group, group_name, group_image, bot_active')
              .inFilter('id', ids);
          final byId = <int, Map<String, dynamic>>{
            for (final r in (groupRows as List))
              (r as Map)['id'] as int: Map<String, dynamic>.from(r),
          };
          conversations = conversations.map((c) {
            final extra = byId[c.id];
            if (extra == null) return c;
            final isGroup = extra['is_group'] == true;
            // Always honour the DB's bot_active even on non-group rows
            // — that's what fixes the Greg toggle reset.
            final dbBotActive = extra['bot_active'] == true;
            if (!isGroup && !c.isGroup) {
              return dbBotActive == c.botActive
                  ? c
                  : c.copyWith(botActive: dbBotActive);
            }
            // Build a patched ChatConversation with the group fields.
            return ChatConversation(
              id: c.id,
              contact: isGroup
                  ? {
                      ...c.contact,
                      'name': extra['group_name'] ?? c.contact['name'] ?? 'Grupo',
                    }
                  : c.contact,
              lastMessage: c.lastMessage,
              unreadCount: c.unreadCount,
              createdAt: c.createdAt,
              botActive: dbBotActive,
              archived: c.archived,
              isGroup: isGroup || c.isGroup,
              groupName: (extra['group_name'] as String?) ?? c.groupName,
              groupImage: (extra['group_image'] as String?) ?? c.groupImage,
              groupMembers: c.groupMembers,
            );
          }).toList();
          final groupCount = conversations.where((c) => c.isGroup).length;
          debugPrint('[ChatProvider] Supabase enrich: $groupCount groups detected');
        }
      } catch (e) {
        debugPrint('[ChatProvider] Supabase enrich failed (non-fatal): $e');
      }

      // ── Group-membership backfill (frontend-side) ───────────────────────
      // The backend's /messages/contacts only returns conversations where the
      // user is client1/client2 OR (per service.py) where they appear in
      // group_members — but if Heroku is running stale code, that second
      // branch isn't there yet and the user never sees groups someone added
      // them to. Query group_members ourselves and pull in any missing
      // conversations. Idempotent + no-op when the backend is up to date.
      try {
        final memberRows = await _supabase
            .from('group_members')
            .select('conversation_id')
            .eq('client_id', clientId);
        final memberIds = (memberRows as List)
            .map((r) => ((r as Map)['conversation_id'] as num?)?.toInt())
            .whereType<int>()
            .toSet();
        final existingIds =
            conversations.map((c) => c.id).toSet();
        final missingIds =
            memberIds.difference(existingIds).toList();
        if (missingIds.isNotEmpty) {
          debugPrint(
              '[ChatProvider] backfilling ${missingIds.length} group(s) the API missed: $missingIds');
          final missingRows = await _supabase
              .from('conversations')
              .select(
                  'id, is_group, group_name, group_image, created_at, archived')
              .inFilter('id', missingIds);
          for (final r in (missingRows as List)) {
            final m = Map<String, dynamic>.from(r as Map);
            if (m['is_group'] != true) continue;
            final convId = (m['id'] as num).toInt();
            final createdAt = DateTime.tryParse(
                    m['created_at']?.toString() ?? '') ??
                DateTime.now();
            conversations.add(ChatConversation(
              id: convId,
              contact: {
                'id': 0,
                'client_id': null,
                'business_id': null,
                'name': (m['group_name'] as String?) ?? 'Grupo',
                'image': m['group_image'] as String?,
                'is_business': false,
              },
              lastMessage: null,
              unreadCount: 0,
              createdAt: createdAt,
              botActive: false,
              archived: m['archived'] == true,
              isGroup: true,
              groupName: m['group_name'] as String?,
              groupImage: m['group_image'] as String?,
              groupMembers: const [],
            ));
          }
          // Pull each backfilled group's last message so the preview row
          // doesn't show "No messages" for chats that already have history.
          if (missingIds.isNotEmpty) {
            try {
              final lastMsgs = await _supabase
                  .from('messages')
                  .select(
                      'conversation_id, content, content_type, sender, receiver, sender_client, sender_bot, status, created_at')
                  .inFilter('conversation_id', missingIds)
                  .order('created_at', ascending: false);
              final lastByConv = <int, Map<String, dynamic>>{};
              for (final r in (lastMsgs as List)) {
                final m = Map<String, dynamic>.from(r as Map);
                final convId =
                    (m['conversation_id'] as num?)?.toInt();
                if (convId == null) continue;
                lastByConv.putIfAbsent(convId, () => m);
              }
              conversations = conversations.map((c) {
                if (!missingIds.contains(c.id)) return c;
                final lm = lastByConv[c.id];
                if (lm == null) return c;
                return c.copyWith(lastMessage: lm);
              }).toList();
            } catch (e) {
              debugPrint(
                  '[ChatProvider] backfill last-message hydrate failed: $e');
            }
          }
        }
      } catch (e) {
        debugPrint('[ChatProvider] group_members backfill failed: $e');
      }

      // Unread badge enrichment: count messages newer than the device's
      // last-read timestamp per conversation, sent by anyone other than me.
      // This populates the badge for both 1:1 and group chats on first load
      // (the realtime path takes over for live updates after that).
      //
      // Bootstrap floor strategy:
      //   - If we've NEVER synced on this device, assume the user has seen
      //     every existing message → floor = now(). Avoids the "72 unread"
      //     bug on fresh install for chats with deep history.
      //   - On subsequent fetches, floor = the previous sync time, so any
      //     message that arrived between sessions actually counts as unread
      //     (this is what the user expects when they re-open the app and
      //     see "5 nuevos" for a chat they didn't get to read).
      //   - Conversations with an explicit lastReadAt (set by markAsReadBatch
      //     when the user opened the chat) keep their stored value untouched.
      try {
        final ids = conversations.map((c) => c.id).toList();
        final nowUtc = DateTime.now().toUtc();
        final prefs = await SharedPreferences.getInstance();
        final lastSyncMs = prefs.getInt('chat.last_sync_ms');
        final floor = lastSyncMs != null
            ? DateTime.fromMillisecondsSinceEpoch(lastSyncMs, isUtc: true)
            : nowUtc;
        for (final c in conversations) {
          if (LastReadStore.get(c.id) == null) {
            unawaited(LastReadStore.markRead(c.id, floor));
          }
        }
        // Persist this sync moment so the next cold start uses it as floor.
        unawaited(prefs.setInt(
          'chat.last_sync_ms',
          nowUtc.millisecondsSinceEpoch,
        ));
        if (ids.isNotEmpty) {
          final unreadRows = await _supabase
              .from('messages')
              .select('conversation_id, created_at, sender')
              .inFilter('conversation_id', ids)
              .neq('sender', clientId);
          final counts = <int, int>{};
          for (final r in (unreadRows as List)) {
            final m = r as Map;
            final convId = (m['conversation_id'] as num?)?.toInt();
            final createdAt = DateTime.tryParse(
                m['created_at']?.toString() ?? '');
            if (convId == null || createdAt == null) continue;
            // Falls back to `floor` when LastReadStore.markRead hasn't
            // flushed yet — keeps the count consistent with the bootstrap.
            final lastRead = LastReadStore.get(convId) ?? floor;
            if (!createdAt.isAfter(lastRead)) continue;
            counts[convId] = (counts[convId] ?? 0) + 1;
          }
          conversations = conversations
              .map((c) => c.copyWith(unreadCount: counts[c.id] ?? 0))
              .toList();
        }
      } catch (e) {
        debugPrint('[ChatProvider] unread enrich failed (non-fatal): $e');
      }

      conversations.sort((a, b) => b.lastActivityTime.compareTo(a.lastActivityTime));

      // State contains ALL conversations; the UI filters per-tab.
      state = AsyncValue.data(conversations);
      debugPrint('ChatProvider: Fetched ${conversations.length} contacts via API');
      return conversations;
    } catch (e) {
      debugPrint('ChatProvider: Error fetching contacts: $e');
      rethrow;
    }
  }

  void _initializeChatSubscription(int clientId, int? businessId) {
    final channelId = businessId != null
        ? 'conversations:biz:$businessId'
        : 'conversations:cli:$clientId';

    _conversationsSubscription = _supabase
        .channel(channelId)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'client1',
            value: clientId,
          ),
          callback: (_) => _debouncedInvalidate(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'client2',
            value: clientId,
          ),
          callback: (_) => _debouncedInvalidate(),
        )
        // Group memberships: when an admin adds me to a group (or removes
        // me) my client list needs to refetch — without this filter the
        // new group never shows up until the user manually pulls to refresh,
        // because the conversations.client1/client2 filters above only fire
        // for direct chats and group creator updates.
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'group_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'client_id',
            value: clientId,
          ),
          callback: (_) => _debouncedInvalidate(),
        )
        .subscribe();
  }

  /// Subscribe to new messages directed at me so the conversation list
  /// (last-message preview) refreshes in real-time when someone sends a message.
  void _initializeMessagesSubscription(int myClientId) {
    debugPrint('🔌 Realtime: Subscribing to all messages visible to me (RLS-scoped)');
    // No `receiver` filter: RLS already restricts which rows the realtime
    // server forwards, so the client sees only messages in conversations it
    // can read. That includes groups I'm a member of where `receiver` is
    // the sender sentinel (see connek-ai _send_group_message).
    _messagesSubscription = _supabase
        .channel('public:messages:me:$myClientId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (payload) {
            debugPrint('🔔 Realtime: Message event received! newRecord=${payload.newRecord}');

            final newMsg = payload.newRecord;
            final conversationId = (newMsg['conversation_id'] as num?)?.toInt();
            if (conversationId == null) return;

            // Ignore messages I sent (I already injected them optimistically
            // in sendMessage). Also ignore messages where I'm neither the
            // receiver nor a member of the group — RLS should already
            // prevent that but double-check.
            final senderOfMsg = (newMsg['sender'] as num?)?.toInt();
            final receiverOfMsg = (newMsg['receiver'] as num?)?.toInt();
            if (senderOfMsg == myClientId) return;

            final conv = state.asData?.value
                .where((c) => c.id == conversationId)
                .toList();
            final isGroupMsg = conv != null && conv.isNotEmpty && conv.first.isGroup;
            final isForMe = receiverOfMsg == myClientId || isGroupMsg;
            if (!isForMe) return;

            // ── Inject message INSTANTLY into local cache (no refetch)
            try {
              final message = ChatMessage(
                id: (newMsg['id'] as num?)?.toInt() ?? 0,
                conversationId: conversationId,
                content: newMsg['content']?.toString() ?? '',
                contentType: newMsg['content_type']?.toString() ?? 'text',
                sender: (newMsg['sender'] as num?)?.toInt() ?? 0,
                receiver: (newMsg['receiver'] as num?)?.toInt() ?? myClientId,
                senderClient: newMsg['sender_client'] == true,
                senderBot: newMsg['sender_bot'] == true,
                createdAt:
                    DateTime.tryParse(newMsg['created_at']?.toString() ?? '') ??
                        DateTime.now(),
                status: newMsg['status']?.toString() ?? 'sent',
              );

              // Inject into the open conversation stream
              final cached = _localMessagesCache[conversationId];
              if (cached != null && !cached.any((m) => m.id == message.id)) {
                cached.insert(0, message);
                _messagesControllers[conversationId]?.add(List.from(cached));
              }

              // Update the conversation list preview WITHOUT refetch
              _updateLocalConversationLastMessage(conversationId, message);
            } catch (e) {
              debugPrint('Error injecting realtime message: $e');
              ref.invalidateSelf(); // fallback if anything fails
            }

            // Telemetry: mark as delivered
            markAsDeliveredBatch(conversationId);

            // Show local notification for incoming message
            try {
              final content = newMsg['content']?.toString() ?? '';
              final contentType = newMsg['content_type']?.toString() ?? 'text';
              // Coerce to int — Postgres can return `num` which won't compare
              // cleanly against our `int myClientId` with `!=`.
              final senderId = (newMsg['sender'] as num?)?.toInt();
              debugPrint(
                '🔔 Incoming message: sender=$senderId me=$myClientId '
                'type=$contentType',
              );

              if (senderId != null && senderId != myClientId) {
                // Respect per-group mute toggle from the chat menu.
                if (isGroupMsg && MutedGroups.isMuted(conversationId)) {
                  return;
                }
                // Play the notification chime for the receiver. Safe to
                // call without awaiting — the function swallows its own
                // errors.
                // ignore: unawaited_futures
                _playMessageNotificationSound();

                String preview;
                switch (contentType) {
                  case 'chat_action':
                    preview = 'Abrir para ver el mensaje';
                    break;
                  case 'image':
                    preview = '📷 Imagen';
                    break;
                  case 'video':
                    preview = '🎥 Video';
                    break;
                  case 'audio':
                    preview = '🎤 Audio';
                    break;
                  case 'document':
                    preview = '📎 Documento';
                    break;
                  case 'invoice':
                  case 'invoice_request':
                    preview = '📄 Solicitud de pago';
                    break;
                  case 'payment_proof':
                    preview = '🧾 Comprobante de pago';
                    break;
                  case 'payment_confirmed':
                    preview = '✅ Pago confirmado';
                    break;
                  case 'business_card':
                    preview = '🏢 Tarjeta de negocio';
                    break;
                  case 'service_card':
                    preview = '🛠 Tarjeta de servicio';
                    break;
                  case 'event_card':
                    preview = '📅 Evento';
                    break;
                  case 'poll':
                    preview = '📊 Encuesta';
                    break;
                  case 'booking':
                    preview = '📆 Reserva';
                    break;
                  case 'call_log':
                    preview = '📞 Llamada';
                    break;
                  case 'call_invite':
                    preview = '📞 Invitación a llamada';
                    break;
                  default:
                    preview = content.length > 80
                        ? '${content.substring(0, 80)}...'
                        : content;
                }

                NotificationService().showNotification(
                  // ID estable POR CONVERSACIÓN: usar el conversation_id
                  // como id de la notificación local hace que mensajes
                  // nuevos del MISMO chat reemplacen al anterior en la
                  // bandeja en lugar de acumularse como entradas
                  // separadas (igual que WhatsApp). Combinado con
                  // groupKey/threadIdentifier `chat_$conversationId`,
                  // iOS y Android muestran un solo "stack" expandible
                  // por contacto.
                  id: conversationId,
                  title: 'Nuevo mensaje',
                  body: preview,
                  category: 'chat',
                  conversationId: conversationId,
                  payload:
                      '{"type":"chat","conversation_id":$conversationId}',
                );
              }
            } catch (e) {
              debugPrint('Error showing chat notification: $e');
            }
          },
        )
        // UPDATE events on messages I SENT: so the sender sees status
        // transitions (sent → delivered → read) in real time.
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'sender',
            value: myClientId,
          ),
          callback: (payload) {
            final updated = payload.newRecord;
            final msgId = (updated['id'] as num?)?.toInt();
            final conversationId =
                (updated['conversation_id'] as num?)?.toInt();
            final newStatus = updated['status']?.toString();
            if (msgId == null || conversationId == null || newStatus == null) {
              return;
            }
            // Update the open conversation stream.
            final cached = _localMessagesCache[conversationId];
            if (cached != null) {
              final idx = cached.indexWhere((m) => m.id == msgId);
              if (idx != -1 && cached[idx].status != newStatus) {
                cached[idx] = cached[idx].copyWith(status: newStatus);
                _messagesControllers[conversationId]
                    ?.add(List.from(cached));
              }
            }
            // Also update the conversation list preview status (for the
            // single check → double check tick next to the last message).
            final current = state.asData?.value;
            if (current != null) {
              final updatedList = current.map((c) {
                if (c.id == conversationId) {
                  final lm = Map<String, dynamic>.from(c.lastMessage ?? {});
                  if ((lm['id'] as num?)?.toInt() == msgId) {
                    lm['status'] = newStatus;
                    return c.copyWith(lastMessage: lm);
                  }
                }
                return c;
              }).toList();
              state = AsyncValue.data(updatedList);
            }
          },
        )
        .subscribe((status, [error]) {
          debugPrint('🔌 Realtime messages subscription: $status ${error ?? ''}');
        });
  }

  // Send Message
  Future<void> sendMessage(
    int conversationId,
    String content, {
    String contentType = 'text',
  }) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      // senderId: FK-safe client.id for messages.sender constraint
      // senderSlotId: actual slot ID used in conversation (business ID in BUS mode)
      int senderId = 0;
      int senderSlotId = 0;
      bool isSenderClient = true;

      final isBusinessMode = ref.read(userModeProvider);

      if (isBusinessMode) {
        // Get IDs from accountsProvider — no extra queries needed
        final cId = ref.read(clientIdProvider);
        final bId = ref.read(businessIdProvider);
        if (cId == null || bId == null) {
          debugPrint('Error: No client/business ID for sending (Business Mode)');
          return;
        }
        senderId = cId; // FK-safe: use client ID for messages.sender
        senderSlotId = bId; // Business ID for conversation slot matching

        isSenderClient = false;
      } else {
        // Fetch Client ID
        final cliRes = await _supabase
            .from('client')
            .select('id')
            .eq('user_id', user.id)
            .maybeSingle();
        if (cliRes == null) {
          debugPrint('Error: Sender has no client profile (Client Mode)');
          return;
        }
        senderId = cliRes['id'];
        senderSlotId = senderId; // Same in CLI mode
        isSenderClient = true;
      }

      // --- OPTIMISTIC UI: Add message to local state immediately ---
      tempId = -DateTime.now().millisecondsSinceEpoch;
      final optimisticMsg = ChatMessage(
        id: tempId,
        conversationId: conversationId,
        content: content,
        contentType: contentType,
        sender: senderId,
        receiver: 0, // Will be resolved
        senderClient: isSenderClient,
        createdAt: DateTime.now(),
        status: 'sending',
      );

      // We need a way to inject this into the specific stream.
      // Since messages come from a stream in ChatPage, we update the conversation list's last message first.
      _updateLocalConversationLastMessage(conversationId, optimisticMsg);

      // Check conversation to know receiver. Usamos maybeSingle() en
      // lugar de single() para no tirar PGRST116 cuando la conversacion
      // todavia no esta disponible (caso comun: usuario abrio la app
      // desde un push que apunta a una conv recien creada en otro
      // device, y RLS / sync local todavia no la trajo).
      Map<String, dynamic>? convRes = await _supabase
          .from('conversations')
          .select('client1, client2, business1, business2, is_group')
          .eq('id', conversationId)
          .maybeSingle();

      if (convRes == null) {
        // Backoff + retry corto: a veces la fila aparece tras 200-500ms
        // (Realtime publish lag, RLS warm-up). Un solo retry es
        // suficiente para >95% de los casos sin alargar la UX.
        await Future.delayed(const Duration(milliseconds: 400));
        convRes = await _supabase
            .from('conversations')
            .select('client1, client2, business1, business2, is_group')
            .eq('id', conversationId)
            .maybeSingle();
      }

      if (convRes == null) {
        // La conversacion realmente no existe / no es accesible.
        // Limpiamos el optimistic message y damos error legible.
        _removeOptimisticMessage(conversationId, tempId);
        debugPrint(
          '❌ sendMessage: conversation $conversationId not found '
          '(RLS, deleted, or wrong id)',
        );
        throw StateError(
          'La conversación no está disponible. Volvé a entrar al chat.',
        );
      }

      // ── Group chat: bypass receiver resolution ──────────────
      // For groups, `receiver` is a sentinel (sender's own client id) and
      // the actual recipient list lives in `group_members`. Realtime delivers
      // to members via the global subscription (no receiver filter, RLS-scoped).
      if (convRes['is_group'] == true) {
        _addOptimisticMessage(
          conversationId, tempId, content, contentType,
          senderId, senderId, isSenderClient,
        );
        _markOptimisticAsSent(conversationId, tempId);

        final res = await _supabase.from('messages').insert({
          'conversation_id': conversationId,
          'content': content,
          'content_type': contentType,
          'sender': senderId,
          'receiver': senderId, // sentinel — real recipients come from group_members
          'sender_client': isSenderClient,
          'sender_bot': false,
        }).select('id, conversation_id, content, content_type, sender, receiver, sender_client, sender_bot, created_at, status').single();

        final confirmedMsg = ChatMessage.fromJson(res);
        _updateLocalMessage(conversationId, tempId, confirmedMsg);
        ref.invalidateSelf();
        return;
      }

      final client1 = convRes['client1'];
      final client2 = convRes['client2'];
      final business1 = convRes['business1'];
      final business2 = convRes['business2'];

      Future<int?> resolveBusinessOwnerClientId(int businessId) async {
        try {
          final res = await _supabase
              .from('business')
              .select('owner_client_id')
              .eq('id', businessId)
              .maybeSingle();
          return (res?['owner_client_id'] as num?)?.toInt();
        } catch (_) {
          return null;
        }
      }

      // Identify ME and PARTNER using senderSlotId (business ID in BUS mode)
      bool amIClient1 = client1 == senderSlotId && isSenderClient;
      bool amIClient2 = client2 == senderSlotId && isSenderClient;
      bool amIBusiness1 = business1 == senderSlotId && !isSenderClient;
      bool amIBusiness2 = business2 == senderSlotId && !isSenderClient;

      // rawReceiverId: slot value (may be a business ID)
      // receiverIsBusiness: true when rawReceiverId came from a business slot
      int rawReceiverId = 0;
      bool receiverIsBusiness = false;

      if (amIClient1) {
        if (client2 != null) {
          rawReceiverId = client2;
          receiverIsBusiness = false;
        } else if (business1 != null) {
          rawReceiverId = business1;
          receiverIsBusiness = true;
        } else if (business2 != null) {
          rawReceiverId = business2;
          receiverIsBusiness = true;
        }
      } else if (amIClient2) {
        if (client1 != null) {
          rawReceiverId = client1;
          receiverIsBusiness = false;
        } else if (business1 != null) {
          rawReceiverId = business1;
          receiverIsBusiness = true;
        } else if (business2 != null) {
          rawReceiverId = business2;
          receiverIsBusiness = true;
        }
      } else if (amIBusiness1) {
        if (business2 != null) {
          rawReceiverId = business2;
          receiverIsBusiness = true;
        } else if (client1 != null) {
          rawReceiverId = client1;
          receiverIsBusiness = false;
        } else if (client2 != null) {
          rawReceiverId = client2;
          receiverIsBusiness = false;
        }
      } else if (amIBusiness2) {
        if (business1 != null) {
          rawReceiverId = business1;
          receiverIsBusiness = true;
        } else if (client1 != null) {
          rawReceiverId = client1;
          receiverIsBusiness = false;
        } else if (client2 != null) {
          rawReceiverId = client2;
          receiverIsBusiness = false;
        }
      } else {
        debugPrint(
          "Error: Sender slot $senderSlotId (Client: $isSenderClient) not found in conversation slots.",
        );
        return;
      }

      if (rawReceiverId == 0) {
        debugPrint("Error: No receiver found for conversation $conversationId");
        return;
      }

      // messages.receiver FK → client.id, so resolve business receiver to owner's client_id
      int receiverId = rawReceiverId;
      if (receiverIsBusiness) {
        final bizRes = await _supabase
            .from('business')
            .select('owner_client_id')
            .eq('id', rawReceiverId)
            .maybeSingle();
        if (bizRes == null || bizRes['owner_client_id'] == null) {
          debugPrint(
            'Error: Cannot resolve business $rawReceiverId to owner_client_id',
          );
          return;
        }
        receiverId = (bizRes['owner_client_id'] as num).toInt();
        debugPrint(
          'Resolved business receiver $rawReceiverId → client $receiverId',
        );
      }

      /*
      await _supabase.from('messages').insert({
        'conversation_id': conversationId,
        'content': content,
        'content_type': contentType,
        'sender': senderId,
        'receiver': receiverId,
        'sender_client': isSenderClient,
        'sender_bot': false,
      });
      */

      // --- OPTIMISTIC UI LOGIC ---
      tempId = -DateTime.now().millisecondsSinceEpoch;
      _addOptimisticMessage(
        conversationId,
        tempId,
        content,
        contentType,
        senderId,
        receiverId,
        isSenderClient,
      );
      // Mark as 'sent' immediately (single checkmark appears instantly)
      _markOptimisticAsSent(conversationId, tempId);
      // ---------------------------

      // Direct Supabase Insert — latencia cero.
      // El Trigger PostgreSQL ('trg_enqueue_message') encola para el Worker de Python.
      int dbSenderId = senderId;
      int dbReceiverId = receiverId;

      if (business1 == rawReceiverId || business2 == rawReceiverId) {
        dbReceiverId = await resolveBusinessOwnerClientId(rawReceiverId) ?? receiverId;
      }

      final res = await _supabase.from('messages').insert({
        'conversation_id': conversationId,
        'content': content,
        'content_type': contentType,
        'sender': dbSenderId,
        'receiver': dbReceiverId,
        'sender_client': isSenderClient,
        'sender_bot': false,
      }).select('id, conversation_id, content, content_type, sender, receiver, sender_client, sender_bot, created_at, status').single();

      // Update optimistic message with real ID from DB
      final confirmedMsg = ChatMessage.fromJson(res);
      _updateLocalMessage(conversationId, tempId, confirmedMsg);

      // Refresh conversation list
      ref.invalidateSelf();
    } catch (e) {
      debugPrint("Error sending message: $e");
      _markOptimisticAsError(conversationId, tempId); 
      rethrow;
    }
  }

  // --- OPTIMISTIC UI HELPERS ---

  void _addOptimisticMessage(
    int conversationId,
    int tempId,
    String content,
    String contentType,
    int senderId,
    int receiverId,
    bool isSenderClient,
  ) {
    final optimisticMsg = ChatMessage(
      id: tempId,
      conversationId: conversationId,
      content: content,
      contentType: contentType,
      sender: senderId,
      receiver: receiverId,
      senderClient: isSenderClient,
      createdAt: DateTime.now(),
      status: 'sending', // Temporary status for UI
    );

    _updateLocalMessages(conversationId, (messages) => [optimisticMsg, ...messages]);
    _updateLocalConversationLastMessage(conversationId, optimisticMsg);
  }

  void _updateLocalMessage(int conversationId, int tempId, ChatMessage confirmedMsg) {
    _updateLocalMessages(conversationId, (messages) {
      return messages.map((m) => m.id == tempId ? confirmedMsg : m).toList();
    });
    _updateLocalConversationLastMessage(conversationId, confirmedMsg);
  }

  void _markOptimisticAsSent(int conversationId, int tempId) {
    _updateLocalMessages(conversationId, (messages) {
      return messages.map((m) => m.id == tempId ? m.copyWith(status: 'sent') : m).toList();
    });
  }

  void _markOptimisticAsError(int conversationId, int tempId) {
    _updateLocalMessages(conversationId, (messages) {
      return messages.map((m) => m.id == tempId ? m.copyWith(status: 'error') : m).toList();
    });
  }

  /// Borra el mensaje optimista del cache + del stream cuando el send
  /// no llegó al backend (ej. la conversación no existe / no es
  /// accesible). Sin esto, el bubble queda colgado en estado "sending"
  /// y el usuario no entiende por qué nunca confirmó.
  void _removeOptimisticMessage(int conversationId, int tempId) {
    _updateLocalMessages(conversationId, (messages) {
      return messages.where((m) => m.id != tempId).toList();
    });
  }

  void _updateLocalMessages(int conversationId, List<ChatMessage> Function(List<ChatMessage>) updater) {
    if (!_localMessagesCache.containsKey(conversationId)) {
      _localMessagesCache[conversationId] = [];
    }
    _localMessagesCache[conversationId] = updater(_localMessagesCache[conversationId]!);
    
    // Notify the controller if it exists
    if (_messagesControllers.containsKey(conversationId)) {
      _messagesControllers[conversationId]!.add(_localMessagesCache[conversationId]!);
    }
  }

  void _updateLocalConversationLastMessage(int conversationId, ChatMessage message) {
    final currentState = state.value;
    if (currentState == null) {
      ref.invalidateSelf();
      return;
    }

    final found = currentState.any((conv) => conv.id == conversationId);
    if (!found) {
      // Conversation not in local state (new chat) — full refetch
      debugPrint('Realtime: Conversation $conversationId not in cache → refetching');
      ref.invalidateSelf();
      return;
    }

    final myClientId = _cachedMyClientId ?? 0;
    final isIncoming = message.sender != myClientId;

    final updatedState = currentState.map((conv) {
      if (conv.id == conversationId) {
        return conv.copyWith(
          lastMessage: {
            'content': message.content,
            'content_type': message.contentType,
            'created_at': message.createdAt.toIso8601String(),
            'sender': message.sender,
            'status': message.status,
          },
          unreadCount: isIncoming ? conv.unreadCount + 1 : conv.unreadCount,
        );
      }
      return conv;
    }).toList();

    // Sort by last activity to keep active chats at top
    updatedState.sort((a, b) => b.lastActivityTime.compareTo(a.lastActivityTime));
    state = AsyncValue.data(updatedState);
  }


  // -----------------------------


  // Telemetry: Mark messages as Read in Batch (ULTRA-FAST)
  // Strategy: 1) Update local UI cache instantly 2) Direct Supabase update 3) Fire API in background
  Future<void> markAsReadBatch(int conversationId) async {
    try {
      final myClientId = await _getMyClientId();
      if (myClientId == null) return;

      // 0. Reset unread badge instantly + persist the local "last read"
      // checkpoint so the badge stays at 0 across app restarts.
      final currentState = state.value;
      if (currentState != null) {
        state = AsyncValue.data(currentState.map((conv) {
          if (conv.id == conversationId) return conv.copyWith(unreadCount: 0);
          return conv;
        }).toList());
      }
      unawaited(LastReadStore.markRead(conversationId));

      // 1. INSTANT LOCAL UI UPDATE — palomitas azules appear immediately
      _updateLocalMessages(conversationId, (messages) {
        return messages.map((m) {
          if (m.receiver == myClientId && m.status != 'read') {
            return m.copyWith(status: 'read');
          }
          return m;
        }).toList();
      });

      // 2. DIRECT SUPABASE UPDATE — fastest network path (no API middleman)
      await _supabase
          .from('messages')
          .update({'status': 'read'})
          .eq('conversation_id', conversationId)
          .eq('receiver', myClientId)
          .neq('status', 'read');

      debugPrint('✅ Telemetry: Messages marked as read for $conversationId');

      // 3. FIRE & FORGET: Notify API in the background (for Push notifications, analytics, etc.)
      ref.read(apiClientProvider).post(
        '/messages/read-batch',
        body: {'conversation_id': conversationId, 'client_id': myClientId},
      ).catchError((e) => debugPrint('API read-batch bg: $e'));
    } catch (e) {
      debugPrint('Error marking messages as read: $e');
    }
  }

  // Telemetry: Mark messages as Delivered in Batch (ULTRA-FAST)
  Future<void> markAsDeliveredBatch(int conversationId) async {
    try {
      final myClientId = await _getMyClientId();
      if (myClientId == null) return;

      // 1. INSTANT LOCAL UI UPDATE — double gray checks appear immediately
      _updateLocalMessages(conversationId, (messages) {
        return messages.map((m) {
          if (m.receiver == myClientId && m.status == 'sent') {
            return m.copyWith(status: 'delivered');
          }
          return m;
        }).toList();
      });

      // 2. DIRECT SUPABASE UPDATE — fastest path
      await _supabase
          .from('messages')
          .update({'status': 'delivered'})
          .eq('conversation_id', conversationId)
          .eq('receiver', myClientId)
          .eq('status', 'sent');

      debugPrint('✅ Telemetry: Messages marked as delivered for $conversationId');

      // 3. FIRE & FORGET: Notify API in the background
      ref.read(apiClientProvider).post(
        '/messages/delivered-batch',
        body: {'conversation_id': conversationId, 'client_id': myClientId},
      ).catchError((e) => debugPrint('API delivered-batch bg: $e'));
    } catch (e) {
      debugPrint('Error marking messages as delivered: $e');
    }
  }

  // Broadcast typing status using ephemeral channels
  void setTyping(int conversationId, bool isTyping) {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    
    // Use an ephemeral channel for typing status to avoid overhead
    // We send it via the same channel name conventions used in UI listeners
    final channel = _supabase.channel('chat:$conversationId');
    
    // We don't need full subscription for broadcast-only if handled carefully,
    // but many platforms require a status check. 
    // For extreme performance, we just call send.
    channel.subscribe((status, [error]) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        channel.sendBroadcastMessage(
          event: 'typing',
          payload: {
            'isTyping': isTyping, 
            'userId': user.id,
          },
        );
      }
    });
  }

  // Upload File to Supabase Storage and return the public URL.
  // Sanitises the file name (spaces/accents break storage keys on some setups)
  // and stamps the upload with an accurate MIME type so the browser/OS opens
  // it correctly when the recipient taps the attachment.
  //
  // [pathPrefix] overrides the default `uploads/{conversationId}` folder so
  // callers outside the regular chat (e.g. the Greg test page) can place
  // files under their own namespace. [metadata] overrides the default
  // `{conversation_id: ...}` storage metadata.
  Future<String?> uploadFile(
    List<int> bytes,
    String fileName,
    int conversationId, {
    String bucket = 'chat_files',
    String? pathPrefix,
    Map<String, String>? metadata,
  }) async {
    try {
      final safeName = _sanitiseStorageName(fileName);
      final prefix = pathPrefix ?? 'uploads/$conversationId';
      final path =
          '$prefix/${DateTime.now().millisecondsSinceEpoch}_$safeName';
      final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);

      await _supabase.storage.from(bucket).uploadBinary(
            path,
            data,
            fileOptions: FileOptions(
              cacheControl: '31536000', // 1 year — asset is immutable by path.
              upsert: false,
              contentType: _mimeForName(fileName),
              metadata:
                  metadata ?? {'conversation_id': conversationId.toString()},
            ),
          );

      return _supabase.storage.from(bucket).getPublicUrl(path);
    } on StorageException catch (e) {
      debugPrint('Upload failed (${e.statusCode}): ${e.message}');
      return null;
    } catch (e) {
      debugPrint('Upload failed: $e');
      return null;
    }
  }

  static String _sanitiseStorageName(String name) {
    return name
        .replaceAll(RegExp(r'[^\w.\-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
  }

  static String _mimeForName(String name) {
    final ext = name.split('.').last.toLowerCase();
    const mimes = <String, String>{
      // Images
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'gif': 'image/gif',
      'webp': 'image/webp',
      'heic': 'image/heic',
      // Video
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'webm': 'video/webm',
      // Audio
      'mp3': 'audio/mpeg',
      'm4a': 'audio/mp4',
      'ogg': 'audio/ogg',
      'wav': 'audio/wav',
      'opus': 'audio/opus',
      // Documents
      'pdf': 'application/pdf',
      'doc': 'application/msword',
      'docx':
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls': 'application/vnd.ms-excel',
      'xlsx':
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt': 'application/vnd.ms-powerpoint',
      'pptx':
          'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'txt': 'text/plain',
      'zip': 'application/zip',
      'csv': 'text/csv',
    };
    return mimes[ext] ?? 'application/octet-stream';
  }

  // Fetch messages for a specific conversation with Optimistic UI support.
  //
  // Comportamiento:
  //  - Cada conversación tiene un StreamController persistente cacheado en
  //    `_messagesControllers`. Re-entrar al chat reusa el mismo controller
  //    (no hay loading visible al volver).
  //  - El cache `_localMessagesCache[conversationId]` se emite inmediatamente
  //    al crear el stream — así, aún si Supabase tarda, el UI ya tiene los
  //    mensajes pintados.
  //  - La Supabase subscription se mantiene viva durante toda la sesión
  //    de la app. Eso permite que mensajes nuevos del backend lleguen aún
  //    estando fuera del chat (badge unread se actualiza en tiempo real).
  //  - El cleanup global se hace en `dispose()` del notifier — al logout
  //    o cuando se invalida el provider.
  Stream<List<ChatMessage>> getMessagesStream(int conversationId) {
    // Re-uso del controller existente: si ya existe, devolvemos su stream.
    // El listener nuevo recibirá los próximos eventos del Supabase stream
    // automáticamente. ADEMÁS, si tenemos cache, emitimos un evento sintético
    // en el siguiente microtask para que el StreamBuilder pinte sin esperar.
    if (_messagesControllers.containsKey(conversationId)) {
      final existing = _messagesControllers[conversationId]!;
      final cached = _localMessagesCache[conversationId];
      if (cached != null && cached.isNotEmpty && !existing.isClosed) {
        // Re-emit el cache para que el nuevo listener (StreamBuilder de la
        // ChatPage que se acaba de montar) reciba los mensajes cacheados
        // sin loading. Microtask para no saturar el frame de mount.
        scheduleMicrotask(() {
          if (!existing.isClosed) existing.add(List.unmodifiable(cached));
        });
      }
      return existing.stream;
    }

    final controller = StreamController<List<ChatMessage>>.broadcast();
    _messagesControllers[conversationId] = controller;

    // Si tenemos cache de una sesión anterior del mismo chat, lo
    // emitimos al toque para evitar loading en el primer mount.
    final cached = _localMessagesCache[conversationId];
    if (cached != null && cached.isNotEmpty) {
      scheduleMicrotask(() {
        if (!controller.isClosed) controller.add(List.unmodifiable(cached));
      });
    }

    // Combine Supabase stream con updates optimistas locales.
    final supabaseStream = _supabase
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: false)
        .map((maps) => maps.map((e) => ChatMessage.fromJson(e)).toList());

    final sub = supabaseStream.listen((remoteMessages) {
      debugPrint(
        '📨 Messages stream for $conversationId: ${remoteMessages.length} messages',
      );
      final localMsgs = _localMessagesCache[conversationId] ?? [];

      // Filter out optimistic messages que ya están confirmadas.
      // Conservamos: (1) mensajes con id real (los maneja remoteMessages),
      // (2) mensajes id negativo (optimista) NO presentes en remoteMessages.
      final stillOptimistic = localMsgs
          .where(
            (m) =>
                m.id < 0 &&
                !remoteMessages.any(
                  (rm) => rm.content == m.content && rm.sender == m.sender,
                ),
          )
          .toList();

      final combined = [...stillOptimistic, ...remoteMessages];
      combined.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      _localMessagesCache[conversationId] = combined;
      if (!controller.isClosed) {
        controller.add(combined);
      }
    }, onError: (error) {
      debugPrint('❌ Messages stream error for $conversationId: $error');
    });

    _messagesSubs[conversationId] = sub;

    // NO cerramos el controller cuando el último listener se va.
    // Eso lo hacemos en `_disposeAllMessageStreams` cuando se invalida
    // el provider (logout, ref.invalidate(chatProvider)). Mantenerlo
    // vivo permite que: (a) mensajes nuevos llegan aún estando fuera
    // del chat, y (b) reentrar al chat es instantáneo.

    return controller.stream;
  }

  /// Cierra TODOS los message streams. Llamar en logout / dispose del
  /// notifier. Vacía el cache también para no leakear mensajes del
  /// usuario anterior si el siguiente login es de otro cliente.
  void _disposeAllMessageStreams() {
    for (final sub in _messagesSubs.values) {
      sub.cancel();
    }
    _messagesSubs.clear();
    for (final ctrl in _messagesControllers.values) {
      ctrl.close();
    }
    _messagesControllers.clear();
    _localMessagesCache.clear();
  }

  // Create Conversation (Intelligent)
  /// Gets or creates a conversation between two parties. Tries the backend
  /// endpoint first; if it errors (the current `deve` build references a
  /// `conversations.client1_business` column that doesn't exist in the DB),
  /// falls back to a direct Supabase query+insert against the real columns.
  Future<int?> getOrCreateConversation({
    required int client1,
    required int client2,
    int? business1,
    int? business2,
  }) async {
    // 1) Backend path — kept so we pick up fanout side-effects if/when the
    // deployed version is fixed. Any failure drops through to the fallback.
    try {
      final fields = <String, dynamic>{
        'client1': client1,
        'client2': client2,
        'client1_business': business1 != null ? 'true' : 'false',
        'client2_business': business2 != null ? 'true' : 'false',
        if (business1 != null) 'business1': business1,
        if (business2 != null) 'business2': business2,
      };
      debugPrint('ChatProvider: POST /messages/conversation fields=$fields');
      final res = await ref
          .read(apiClientProvider)
          .postForm('/messages/conversation', fields: fields);
      if (res != null && res['success'] == true && res['data'] != null) {
        final id = (res['data'] is Map)
            ? (res['data']['id'] as num?)?.toInt()
            : null;
        if (id != null) {
          debugPrint('ChatProvider: getOrCreateConversation (backend) → $id');
          return id;
        }
      }
      debugPrint('ChatProvider: backend returned no id, trying direct: $res');
    } catch (e) {
      debugPrint('ChatProvider: backend failed, trying direct: $e');
    }

    // 2) Direct Supabase fallback.
    try {
      return await _getOrCreateConversationDirect(
        client1: client1,
        client2: client2,
        business1: business1,
        business2: business2,
      );
    } catch (e) {
      debugPrint('ChatProvider: direct fallback failed: $e');
      return null;
    }
  }

  /// Direct Supabase path against the real `conversations` schema
  /// (`client1, client2, business1, business2`). Used as a fallback when
  /// the backend is broken.
  Future<int?> _getOrCreateConversationDirect({
    required int client1,
    required int client2,
    int? business1,
    int? business2,
  }) async {
    Future<int?> findDirection({
      required int c1,
      required int c2,
      int? b1,
      int? b2,
    }) async {
      dynamic q = _supabase
          .from('conversations')
          .select('id')
          .eq('client1', c1)
          .eq('client2', c2);
      q = b1 != null ? q.eq('business1', b1) : q.isFilter('business1', null);
      q = b2 != null ? q.eq('business2', b2) : q.isFilter('business2', null);
      final res = await q.maybeSingle();
      if (res == null) return null;
      return (res['id'] as num?)?.toInt();
    }

    // Forward
    final forward = await findDirection(
      c1: client1,
      c2: client2,
      b1: business1,
      b2: business2,
    );
    if (forward != null) {
      debugPrint('ChatProvider: direct found (forward) → $forward');
      return forward;
    }

    // Reverse — businesses swap with their client.
    final reverse = await findDirection(
      c1: client2,
      c2: client1,
      b1: business2,
      b2: business1,
    );
    if (reverse != null) {
      debugPrint('ChatProvider: direct found (reverse) → $reverse');
      return reverse;
    }

    // Insert new row.
    final inserted = await _supabase
        .from('conversations')
        .insert({
          'client1': client1,
          'client2': client2,
          'business1': business1,
          'business2': business2,
        })
        .select('id')
        .single();
    final id = (inserted['id'] as num?)?.toInt();
    debugPrint('ChatProvider: direct inserted → $id');
    return id;
  }

  /// Legacy alias — callers that pass clientId + businessId.
  Future<int?> createConversation({
    required int clientId,
    required int businessId,
  }) async {
    final accounts = ref.read(accountsProvider).valueOrNull;
    final myClientId = accounts?.clientId;
    if (myClientId == null) return null;
    final myBusinessId = accounts?.businessId;

    return getOrCreateConversation(
      client1: myClientId,
      client2: clientId,
      business1: myBusinessId,
      business2: businessId,
    );
  }

  /// Create a group conversation: inserts into `conversations` with
  /// `is_group=true` and adds the creator + invited clients to
  /// `group_members`. Returns the new conversation id, or null on failure.
  Future<int?> createGroupConversation({
    required String groupName,
    required List<int> memberClientIds,
  }) async {
    try {
      final myClientId = await _getMyClientId();
      if (myClientId == null) {
        debugPrint('createGroupConversation: missing my client_id');
        return null;
      }

      final inserted = await _supabase
          .from('conversations')
          .insert({
            'is_group': true,
            'group_name': groupName,
            'client1': myClientId,
          })
          .select('id')
          .single();
      final convId = (inserted['id'] as num?)?.toInt();
      if (convId == null) {
        debugPrint('createGroupConversation: insert returned no id');
        return null;
      }

      final memberIds = <int>{myClientId, ...memberClientIds}.toList();
      final rows = memberIds
          .map((cid) => {
                'conversation_id': convId,
                'client_id': cid,
                'is_admin': cid == myClientId,
              })
          .toList();
      await _supabase.from('group_members').insert(rows);

      debugPrint('createGroupConversation: created $convId with ${memberIds.length} members');
      await fetchConversations();
      return convId;
    } catch (e) {
      debugPrint('createGroupConversation error: $e');
      return null;
    }
  }

  // Toggle Greg AI per conversation
  Future<void> setGregActive(int conversationId, bool active) async {
    try {
      await _supabase
          .from('conversations')
          .update({'bot_active': active})
          .eq('id', conversationId);
      final current = state.asData?.value ?? [];
      state = AsyncValue.data(
        current
            .map(
              (c) => c.id == conversationId ? c.copyWith(botActive: active) : c,
            )
            .toList(),
      );
      debugPrint(
        'Greg ${active ? "activado" : "desactivado"} en conversación $conversationId',
      );
    } catch (e) {
      debugPrint('Error al actualizar bot_active: $e');
    }
  }

  // Create a group conversation
  // Helper: get current user's client_id (always, regardless of mode)
  Future<int?> _getMyClientId() async {
    if (_cachedMyClientId != null) return _cachedMyClientId;
    _cachedMyClientId = ref.read(clientIdProvider);
    if (_cachedMyClientId != null) return _cachedMyClientId;
    // Last resort: Supabase query
    final user = _supabase.auth.currentUser;
    if (user == null) return null;
    final res = await _supabase
        .from('client')
        .select('id')
        .eq('user_id', user.id)
        .maybeSingle();
    _cachedMyClientId = res?['id'] as int?;
    return _cachedMyClientId;
  }

  // Search Users — filters: 'all', 'clients', 'team'
  Future<List<Map<String, dynamic>>> searchUsers(
    String query, {
    String filter = 'all',
  }) async {
    if (query.isEmpty) return [];

    try {
      final results = <Map<String, dynamic>>[];
      final myClientId = await _getMyClientId();
      final myBusinessId = await _getMyBusinessIdForChat();

      if (filter == 'all' || filter == 'clients') {
        // My Clients: clients who have bookings/conversations with my business
        if (myBusinessId != null) {
          // Clients from bookings
          final bookingRows = await _supabase
              .from('bookings')
              .select('client_id, client:client_id(id, first_name, last_name, photo_id, profile_url)')
              .eq('business_id', myBusinessId)
              .not('client_id', 'is', null)
              .limit(20);

          final seenClientIds = <int>{};
          for (var row in bookingRows) {
            final c = row['client'] as Map<String, dynamic>?;
            if (c == null) continue;
            final cId = c['id'] as int;
            if (seenClientIds.contains(cId)) continue;
            if (myClientId != null && cId == myClientId) continue;
            final name = '${c['first_name']} ${c['last_name'] ?? ''}'.trim();
            if (!name.toLowerCase().contains(query.toLowerCase())) continue;
            seenClientIds.add(cId);
            results.add({
              'id': cId,
              'name': name,
              'image': _resolveClientImage(c),
              'is_business': false,
              'tag': 'cliente',
            });
          }

          // Leads (clients from leads table via requests)
          final leadRows = await _supabase
              .from('leads')
              .select('id, status, requests(client_id, client:client_id(id, first_name, last_name, photo_id, profile_url))')
              .eq('business_id', myBusinessId)
              .limit(20);

          for (var lead in leadRows) {
            final req = lead['requests'] as Map<String, dynamic>?;
            if (req == null) continue;
            final c = req['client'] as Map<String, dynamic>?;
            if (c == null) continue;
            final cId = c['id'] as int;
            if (seenClientIds.contains(cId)) continue;
            if (myClientId != null && cId == myClientId) continue;
            final name = '${c['first_name']} ${c['last_name'] ?? ''}'.trim();
            if (!name.toLowerCase().contains(query.toLowerCase())) continue;
            seenClientIds.add(cId);
            results.add({
              'id': cId,
              'name': name,
              'image': _resolveClientImage(c),
              'is_business': false,
              'tag': 'lead',
            });
          }
        }
      }

      if (filter == 'all' || filter == 'team') {
        // My Team: employees of my business
        if (myBusinessId != null) {
          final employees = await _supabase
              .from('employees')
              .select('id, name, image, role, client_id')
              .eq('business_id', myBusinessId)
              .order('name');

          for (var emp in employees) {
            final empName = (emp['name'] as String?) ?? '';
            if (!empName.toLowerCase().contains(query.toLowerCase())) continue;
            final clientId = emp['client_id'];
            if (myClientId != null && clientId == myClientId) continue;

            String? img = emp['image'] as String?;
            if (img != null && img.isNotEmpty && !img.startsWith('http')) {
              String path = img;
              if (!path.contains('/')) path = '${emp['id']}/$path';
              img = _supabase.storage.from('employees').getPublicUrl(path);
            }

            results.add({
              'id': clientId ?? emp['id'],
              'name': empName,
              'image': img,
              'is_business': false,
              'tag': emp['role'] ?? 'equipo',
            });
          }
        }
      }

      return results;
    } catch (e) {
      debugPrint('Error searching users: $e');
      return [];
    }
  }

  // Get Suggested Users — personalized: my clients, leads, and team
  Future<List<Map<String, dynamic>>> getSuggestedUsers({
    String filter = 'all',
  }) async {
    try {
      final results = <Map<String, dynamic>>[];
      final myClientId = await _getMyClientId();
      final myBusinessId = await _getMyBusinessIdForChat();

      // Client-mode fallback: when there's no active business we still want
      // the call-invite picker to show *something* beyond the existing chat
      // list. We pull from three sources so the address book is full enough
      // to be useful — Connek doesn't have a free-form contacts table, so
      // these are the relationships a client actually has:
      //   1. Bookings — every business they've reserved with.
      //   2. Bookmarks — businesses they've saved as favourites (often
      //      ones they've never booked yet, e.g. "I'll call them later").
      //   3. Service requests — businesses that responded with a quote to
      //      a request the user posted; the client probably wants to talk
      //      to those even if they haven't booked yet.
      // Each source de-dupes via `seenOwners`, so a business that appears
      // in more than one only shows once.
      if (myBusinessId == null) {
        if (myClientId == null) return results;
        final seenOwners = <int>{};

        void appendBusiness(Map<String, dynamic>? biz) {
          if (biz == null) return;
          final owner = biz['owner'] as Map<String, dynamic>?;
          final ownerId = (owner?['id'] as num?)?.toInt() ??
              (biz['owner_client_id'] as num?)?.toInt();
          if (ownerId == null || ownerId <= 0) return;
          if (ownerId == myClientId) return;
          if (!seenOwners.add(ownerId)) return;
          final ownerName = owner != null
              ? '${owner['first_name'] ?? ''} ${owner['last_name'] ?? ''}'.trim()
              : '';
          results.add({
            'id': ownerId,
            'name': ownerName.isNotEmpty
                ? ownerName
                : (biz['name'] as String? ?? 'Empresario'),
            'image': owner != null
                ? _resolveClientImage(owner)
                : biz['profile_image'] as String?,
            'is_business': true,
            'tag': 'empresario',
          });
        }

        // 1. Bookings.
        try {
          final mine = await _supabase
              .from('bookings')
              .select(
                'business_id, business:business_id('
                'id, name, profile_image, owner_client_id, '
                'owner:owner_client_id(id, first_name, last_name, photo_id, profile_url)'
                ')',
              )
              .eq('client_id', myClientId)
              .order('id', ascending: false)
              .limit(500);
          for (final row in mine) {
            appendBusiness(row['business'] as Map<String, dynamic>?);
          }
        } catch (e) {
          debugPrint('Error loading bookings for invite picker: $e');
        }

        // 2. Bookmarks (saved businesses).
        try {
          final saved = await _supabase
              .from('bookmark')
              .select(
                'business:business_id('
                'id, name, profile_image, owner_client_id, '
                'owner:owner_client_id(id, first_name, last_name, photo_id, profile_url)'
                ')',
              )
              .eq('client_id', myClientId)
              .order('id', ascending: false)
              .limit(500);
          for (final row in saved) {
            appendBusiness(row['business'] as Map<String, dynamic>?);
          }
        } catch (e) {
          debugPrint('Error loading bookmarks for invite picker: $e');
        }

        // 3. Service requests + quotes the client received.
        try {
          final quotes = await _supabase
              .from('quotes')
              .select(
                'business_id, business:business_id('
                'id, name, profile_image, owner_client_id, '
                'owner:owner_client_id(id, first_name, last_name, photo_id, profile_url)'
                ')',
              )
              .eq('client_id', myClientId)
              .order('id', ascending: false)
              .limit(500);
          for (final row in quotes) {
            appendBusiness(row['business'] as Map<String, dynamic>?);
          }
        } catch (e) {
          // `quotes` table layout varies between dev/prod schemas; if it
          // 404s here just skip the source instead of breaking the picker.
          debugPrint('Error loading quotes for invite picker: $e');
        }

        return results;
      }

      if (filter == 'all' || filter == 'clients') {
        final seenClientIds = <int>{};

        // My Clients manually added via /business/business-clients/create
        // (newest first so a just-added contact shows at the top).
        // Limit lifted from 100 → 1000 (Supabase's default cap) so the
        // call-invite picker shows the full address book on accounts with
        // hundreds of clients. Beyond 1000 we'd need real pagination /
        // server-side search; rare enough that it can wait for that ask.
        final bcRows = await _supabase
            .from('business_clients')
            .select('id, client:client_id(id, first_name, last_name, photo_id, profile_url)')
            .eq('business_id', myBusinessId)
            .order('id', ascending: false)
            .limit(1000);
        for (final row in bcRows) {
          final c = row['client'] as Map<String, dynamic>?;
          if (c == null) continue;
          final cId = (c['id'] as num?)?.toInt();
          if (cId == null) continue;
          if (myClientId != null && cId == myClientId) continue;
          if (!seenClientIds.add(cId)) continue;
          final name = '${c['first_name'] ?? ''} ${c['last_name'] ?? ''}'.trim();
          results.add({
            'id': cId,
            'name': name.isEmpty ? 'Cliente' : name,
            'image': _resolveClientImage(c),
            'is_business': false,
            'tag': 'cliente',
          });
        }

        // My Clients from bookings — same 100→1000 bump as above.
        final bookingRows = await _supabase
            .from('bookings')
            .select('client_id, client:client_id(id, first_name, last_name, photo_id, profile_url)')
            .eq('business_id', myBusinessId)
            .not('client_id', 'is', null)
            .limit(1000);
        for (var row in bookingRows) {
          final c = row['client'] as Map<String, dynamic>?;
          if (c == null) continue;
          final cId = c['id'] as int;
          if (seenClientIds.contains(cId)) continue;
          if (myClientId != null && cId == myClientId) continue;
          seenClientIds.add(cId);
          results.add({
            'id': cId,
            'name': '${c['first_name']} ${c['last_name'] ?? ''}'.trim(),
            'image': _resolveClientImage(c),
            'is_business': false,
            'tag': 'cliente',
          });
        }

        // My Leads — same 100→1000 bump as above.
        final leadRows = await _supabase
            .from('leads')
            .select('id, status, requests(client_id, client:client_id(id, first_name, last_name, photo_id, profile_url))')
            .eq('business_id', myBusinessId)
            .limit(1000);

        for (var lead in leadRows) {
          final req = lead['requests'] as Map<String, dynamic>?;
          if (req == null) continue;
          final c = req['client'] as Map<String, dynamic>?;
          if (c == null) continue;
          final cId = c['id'] as int;
          if (seenClientIds.contains(cId)) continue;
          if (myClientId != null && cId == myClientId) continue;
          seenClientIds.add(cId);
          results.add({
            'id': cId,
            'name': '${c['first_name']} ${c['last_name'] ?? ''}'.trim(),
            'image': _resolveClientImage(c),
            'is_business': false,
            'tag': 'lead',
          });
        }
      }

      if (filter == 'all' || filter == 'team') {
        // My Team
        final employees = await _supabase
            .from('employees')
            .select('id, name, image, role, client_id')
            .eq('business_id', myBusinessId)
            .order('name');

        for (var emp in employees) {
          final clientId = emp['client_id'];
          if (myClientId != null && clientId == myClientId) continue;

          String? img = emp['image'] as String?;
          if (img != null && img.isNotEmpty && !img.startsWith('http')) {
            String path = img;
            if (!path.contains('/')) path = '${emp['id']}/$path';
            img = _supabase.storage.from('employees').getPublicUrl(path);
          }

          results.add({
            'id': clientId ?? emp['id'],
            'name': (emp['name'] as String?) ?? '',
            'image': img,
            'is_business': false,
            'tag': emp['role'] ?? 'equipo',
          });
        }
      }

      return results;
    } catch (e) {
      debugPrint('Error fetching suggested users: $e');
      return [];
    }
  }

  // Helper: resolve client image URL
  String? _resolveClientImage(Map<String, dynamic> c) {
    String? img = c['photo_id'] ?? c['profile_url'];
    if (img != null && img.isNotEmpty && !img.startsWith('http')) {
      String path = img;
      if (!path.contains('/')) {
        path = '${c['id']}/$path';
      } else if (path.startsWith('/')) {
        path = path.substring(1);
      }
      img = _supabase.storage.from('client').getPublicUrl(path);
    }
    return img;
  }

  // Helper: get my business ID (cached)
  Future<int?> _getMyBusinessIdForChat() async {
    return ref.read(businessIdProvider);
  }

}
