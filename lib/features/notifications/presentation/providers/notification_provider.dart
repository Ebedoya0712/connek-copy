import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/push/local_notifications.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import '../../data/models/notification_model.dart';
import '../../../../features/auth/providers/auth_provider.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LocalSyntheticState — persiste read/deleted para notificaciones sintéticas
// (msg_, lead_, booking_, biz_booking_) que no viven en la tabla notifications.
// Sin esto, marcar como leído/borrar se pierde al reiniciar (QA Errors #1, #2, #5).
// ─────────────────────────────────────────────────────────────────────────────

class _LocalSyntheticState {
  static const _kReadKey = 'notif_synth_read_ids';
  static const _kDeletedKey = 'notif_synth_deleted_ids';

  Set<String> read = {};
  Set<String> deleted = {};
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      read = (p.getStringList(_kReadKey) ?? const <String>[]).toSet();
      deleted = (p.getStringList(_kDeletedKey) ?? const <String>[]).toSet();
    } catch (_) {
      read = {};
      deleted = {};
    }
    _loaded = true;
  }

  Future<void> markRead(String id) async {
    await ensureLoaded();
    if (read.add(id)) {
      try {
        final p = await SharedPreferences.getInstance();
        await p.setStringList(_kReadKey, read.toList());
      } catch (_) {}
    }
  }

  Future<void> markDeleted(String id) async {
    await ensureLoaded();
    if (deleted.add(id)) {
      try {
        final p = await SharedPreferences.getInstance();
        await p.setStringList(_kDeletedKey, deleted.toList());
      } catch (_) {}
    }
  }

  Future<void> clear() async {
    read.clear();
    deleted.clear();
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_kReadKey);
      await p.remove(_kDeletedKey);
    } catch (_) {}
  }
}

// Main notification provider
final notificationProvider =
    AsyncNotifierProvider<NotificationNotifier, List<NotificationModel>>(
      NotificationNotifier.new,
    );

// Unread count provider — mirrors the UI filter in NotificationPage so the
// "X sin leer" header matches the rows the user actually sees. Hides chat
// mirrors and `reminder` spam (those used to flood the feed with 50+
// "Tienes mensajes pendientes" rows).
final unreadNotificationCountProvider = Provider<int>((ref) {
  final notifications = ref.watch(notificationProvider).value ?? [];
  return notifications.where((n) {
    if (n.isRead) return false;
    if (n.status == NotificationStatus.deleted) return false;
    if (n.type == NotificationType.chat ||
        n.type == NotificationType.message) {
      return false;
    }
    final cat = (n.rawCategory ?? '').toLowerCase();
    if (cat == 'reminder' ||
        cat == 'message' ||
        cat == 'messages' ||
        cat == 'messaging' ||
        cat == 'chat') {
      return false;
    }
    return true;
  }).length;
});

// Filter by type provider — soft-deleted hidden by default
final notificationsByTypeProvider =
    Provider.family<List<NotificationModel>, NotificationType?>((ref, type) {
      final notifications = ref.watch(notificationProvider).value ?? [];
      final visible = notifications
          .where((n) => n.status != NotificationStatus.deleted)
          .toList();
      if (type == null) return visible;
      return visible.where((n) => n.type == type).toList();
    });

// Filter by status provider
final notificationsByStatusProvider =
    Provider.family<List<NotificationModel>, NotificationStatus?>((ref, status) {
      final notifications = ref.watch(notificationProvider).value ?? [];
      if (status == null) {
        return notifications
            .where((n) => n.status != NotificationStatus.deleted)
            .toList();
      }
      return notifications.where((n) => n.status == status).toList();
    });

class NotificationNotifier extends AsyncNotifier<List<NotificationModel>> {
  SupabaseClient get _supabase => Supabase.instance.client;
  final _notificationService = NotificationService();
  final _localState = _LocalSyntheticState();
  RealtimeChannel? _subscription;
  int? _clientId;
  String? _userId;
  bool _lifecycleHooked = false;

  /// Track which notifications we already pushed to native to avoid duplicates
  static final Set<String> _shownNativeIds = {};
  bool _periodicRunning = false;

  void _hookLifecycle() {
    if (_lifecycleHooked) return;
    _lifecycleHooked = true;
    // Refrescar lista + reconectar Realtime cuando la app vuelve a foreground
    SystemChannels.lifecycle.setMessageHandler((msg) async {
      if (msg == AppLifecycleState.resumed.toString()) {
        if (_userId != null) {
          // Reconectar channel si se desconectó
          if (_subscription == null || (_subscription?.socket.isConnected ?? false) == false) {
            _setupRealtimeListener(_userId!, _clientId);
          }
          // Refrescar lista para que el badge/count muestre lo actualizado
          try { ref.invalidateSelf(); } catch (_) {}
        }
      }
      return null;
    });
  }

  bool _isMissingColumnError(Object error, String column) {
    final msg = error.toString().toLowerCase();
    return msg.contains('42703') || msg.contains(column.toLowerCase());
  }

  @override
  Future<List<NotificationModel>> build() async {
    final authState = ref.watch(authStateProvider);
    if (authState.value?.session == null) {
      _subscription?.unsubscribe();
      _clientId = null;
      _userId = null;
      return [];
    }

    final userId = authState.value!.session!.user.id;
    _userId = userId;
    await _notificationService.initialize();
    await _localState.ensureLoaded();

    _clientId = await _resolveClientId(userId);
    _setupRealtimeListener(userId, _clientId);
    _hookLifecycle();

    // Auto-refresh every 60 seconds to keep native notifications up to date
    _startPeriodicRefresh();

    final List<NotificationModel> notifications = [];
    debugPrint(
      '🔔 Building notifications... userId=$userId clientId=$_clientId',
    );

    // ── 1. DB notifications (user + client) ────────────────────────────────
    // Filtramos mensajería: las notifs de chat/message viven en la sección
    // de mensajes, no se duplican aquí.
    try {
      final dbNotifs = await _fetchDbNotifs(userId, _clientId);
      for (final n in dbNotifs) {
        if (n.type == NotificationType.chat ||
            n.type == NotificationType.message) {
          continue;
        }
        _addUnique(notifications, n);
      }
      debugPrint('🔔 [1] DB notifs: ${dbNotifs.length}');
    } catch (e) {
      debugPrint('🔔 [1] DB notifs ERROR: $e');
    }

    // ── 2. Leads / business activity ───────────────────────────────────────
    final businessData = ref.watch(businessProvider).value;
    if (businessData != null) {
      int leadCount = 0;
      for (final lead in businessData.recentLeads) {
        if (!lead.seen) {
          leadCount++;
          _addUnique(
            notifications,
            NotificationModel(
              id: 'lead_${lead.id}',
              type: NotificationType.lead,
              rawCategory: 'lead',
              businessBool: true,
              metadata: {'lead_id': lead.id},
              priority: NotificationPriority.high,
              title:
                  'Nuevo lead: ${lead.clientFirstName} ${lead.clientLastName}',
              body: lead.requestDescription,
              createdAt: lead.createdAt,
              isRead: false,
              data: {'leadId': lead.id},
              // Va a la lista de leads — no hay ruta directa por ID.
              actionUrl: '/business/leads',
            ),
          );
        }
      }
      debugPrint('🔔 [2] Unseen leads: $leadCount');
    }

    // ── 3. Mensajes — DESHABILITADO ────────────────────────────────────────
    // Las notificaciones de mensajería viven exclusivamente en la sección
    // de chats. No se duplican aquí.

    // ── 4. Client booking notifications ────────────────────────────────────
    if (_clientId != null) {
      try {
        final bookingNotifs = await _fetchClientBookingNotifs(_clientId!);
        for (final n in bookingNotifs) {
          _addUnique(notifications, n);
        }
        debugPrint('🔔 [4] Client booking notifs: ${bookingNotifs.length}');
      } catch (e) {
        debugPrint('🔔 [4] Client booking ERROR: $e');
      }
    }

    // ── 5. Business booking notifications ──────────────────────────────────
    final businessIds = await _resolveBusinessIds(userId, businessData);
    for (final businessId in businessIds) {
      try {
        final bizNotifs = await _fetchBizBookingNotifs(businessId);
        for (final n in bizNotifs) {
          _addUnique(notifications, n);
        }
        debugPrint(
          '🔔 [5] Biz $businessId booking notifs: ${bizNotifs.length}',
        );
      } catch (e) {
        debugPrint('🔔 [5] Biz $businessId booking ERROR: $e');
      }
    }

    debugPrint(
      '🔔 TOTAL notifications: ${notifications.length} (${notifications.where((n) => !n.isRead).length} unread)',
    );

    // ── Sort: high priority first, then newest ─────────────────────────────
    notifications.sort((a, b) {
      final priorityComp = a.priority.index.compareTo(b.priority.index);
      if (priorityComp != 0) return priorityComp;
      return b.createdAt.compareTo(a.createdAt);
    });

    // Cancelar notifs nativas de items ya leídos (evita que queden colgadas
    // en la bandeja del sistema después de leerlas en la app).
    _cleanupReadNativeNotifications(notifications);

    return notifications;
  }

  /// Cancela las notificaciones nativas cuyos items fueron marcados como leídos.
  /// NO muestra notificaciones nuevas — eso lo maneja FCM (app cerrada) o
  /// ConnekLiveService (app abierta, via Supabase Realtime).
  void _cleanupReadNativeNotifications(List<NotificationModel> notifications) {
    if (kIsWeb) return;
    final readIds = notifications.where((n) => n.isRead).map((n) => n.id).toSet();
    for (final id in _shownNativeIds.toList()) {
      if (readIds.contains(id)) {
        _notificationService.cancel(id.hashCode);
        _shownNativeIds.remove(id);
      }
    }
  }

  void _startPeriodicRefresh() {
    if (_periodicRunning) return;
    _periodicRunning = true;
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 60));
      if (_userId == null) {
        _periodicRunning = false;
        return false;
      }
      try {
        ref.invalidateSelf();
      } catch (_) {}
      return _userId != null;
    });
  }

  /// Map NotificationType to channel category string
  static String _typeToCategory(NotificationType type) {
    switch (type) {
      case NotificationType.lead:
        return 'lead';
      case NotificationType.booking:
        return 'booking';
      case NotificationType.chat:
      case NotificationType.message:
        return 'chat';
      case NotificationType.payment:
        return 'payment';
      case NotificationType.system:
      case NotificationType.alert:
        return 'system';
      default:
        return 'default';
    }
  }

  /// Push ALL unread notifications grouped by category (WhatsApp style).
  void _showNativeNotifications(List<NotificationModel> notifications) {
    if (kIsWeb) return;

    final unread = notifications.where((n) => !n.isRead).toList();
    final readIds = notifications
        .where((n) => n.isRead)
        .map((n) => n.id)
        .toSet();
    int pushed = 0;

    // Remove native notifications for items that have been read
    for (final id in _shownNativeIds.toList()) {
      if (readIds.contains(id)) {
        _notificationService.cancel(id.hashCode);
        _shownNativeIds.remove(id);
      }
    }

    // Group unread by category
    final grouped = <String, List<NotificationModel>>{};
    for (final n in unread) {
      final cat = _typeToCategory(n.type);
      grouped.putIfAbsent(cat, () => []).add(n);
    }

    // Push individual notifications + group summaries per category
    for (final entry in grouped.entries) {
      final category = entry.key;
      final items = entry.value;

      // Push each individual notification
      for (final n in items) {
        if (_shownNativeIds.contains(n.id)) continue;
        _shownNativeIds.add(n.id);

        // ── Resolver entityId según categoría ─────────────────────
        // Esto agrupa notificaciones del mismo recurso en un solo
        // "stack" en la bandeja del SO (chat, booking, lead, etc.).
        // Sin esto, cada evento aparece como entrada plana y satura
        // el status bar.
        int? entityId;
        final meta = n.metadata;
        if (meta != null) {
          int? metaInt(String key) {
            final v = meta[key];
            if (v is num) return v.toInt();
            if (v != null) return int.tryParse(v.toString());
            return null;
          }
          switch (category) {
            case 'chat':
            case 'message':
              entityId = metaInt('conversation_id') ??
                  metaInt('conversationId') ??
                  metaInt('chat_id');
            case 'booking':
              entityId = metaInt('booking_id') ?? metaInt('bookingId');
            case 'lead':
              entityId = metaInt('lead_id') ?? metaInt('booking_id');
            case 'invoice':
            case 'payment':
              entityId = metaInt('invoice_id') ?? metaInt('quote_id');
            case 'call':
            case 'scheduled_call':
              entityId = metaInt('call_id');
            case 'task':
            case 'task_assigned':
            case 'task_status_changed':
            case 'task_evidence':
            case 'task_comment':
              entityId = metaInt('task_id');
            case 'review':
              entityId = metaInt('review_id') ?? metaInt('booking_id');
          }
        }

        _notificationService.showNotification(
          id: entityId ?? n.id.hashCode,
          title: n.title,
          body: n.body,
          payload: n.actionUrl,
          category: category,
          entityId: entityId,
        );
        pushed++;
      }

      // Show group summary if 2+ notifications in this category
      if (items.length >= 2) {
        _notificationService.showGroupSummary(
          category: category,
          count: items.length,
          lines: items.take(7).map((n) => n.title).toList(),
        );
      }
    }

    if (pushed > 0) {
      debugPrint(
        '🔔 Pushed $pushed native notifs in ${grouped.length} groups (${unread.length} total unread)',
      );
    }
  }

  Future<int?> _resolveClientId(String userId) async {
    try {
      final clientResponse = await _supabase
          .from('client')
          .select('id')
          .eq('user_id', userId)
          .limit(1)
          .maybeSingle();
      if (clientResponse == null) return null;
      return _asInt(clientResponse['id']);
    } catch (e) {
      debugPrint('Error resolving client id: $e');
      return null;
    }
  }

  Future<List<NotificationModel>> _fetchDbNotifs(
    String userId,
    int? clientId,
  ) async {
    final List<NotificationModel> result = [];

    if (clientId != null) {
      try {
        final byClient = await _supabase
            .from('notifications')
            .select()
            .eq('client_id', clientId)
            .order('created_at', ascending: false)
            .limit(50);

        for (final row in (byClient as List)) {
          _addUnique(
            result,
            NotificationModel.fromJson(Map<String, dynamic>.from(row)),
          );
        }
      } catch (e) {
        debugPrint('Error fetching notifications by client_id: $e');
      }
    }

    try {
      final byUser = await _supabase
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50);

      for (final row in (byUser as List)) {
        _addUnique(
          result,
          NotificationModel.fromJson(Map<String, dynamic>.from(row)),
        );
      }
    } catch (e) {
      if (!_isMissingColumnError(e, 'user_id')) {
        debugPrint('Error fetching notifications by user_id: $e');
      }
    }

    return result;
  }

  Future<(Map<int, Map<String, dynamic>>, String?)> _fetchClientBasicInfo(
    List<int> ids,
  ) async {
    if (ids.isEmpty) return (<int, Map<String, dynamic>>{}, null);

    final candidates = <String?>[
      'photo_id',
      'profile_url',
      null,
    ];
    Object? lastError;

    for (final avatarCol in candidates) {
      final selectCols = avatarCol == null
          ? 'id, first_name, last_name'
          : 'id, first_name, last_name, $avatarCol';
      try {
        final rows = await _supabase
            .from('client')
            .select(selectCols)
            .inFilter('id', ids);

        final info = <int, Map<String, dynamic>>{};
        for (final row in (rows as List)) {
          info[row['id'] as int] = Map<String, dynamic>.from(row);
        }
        return (info, avatarCol);
      } catch (e) {
        lastError = e;
        if (avatarCol == null || !_isMissingColumnError(e, avatarCol)) {
          debugPrint('Error fetching client info ($selectCols): $e');
          break;
        }
      }
    }

    if (lastError != null) {
      debugPrint('Error fetching client info with fallbacks: $lastError');
    }
    return (<int, Map<String, dynamic>>{}, null);
  }

  Future<List<int>> _resolveBusinessIds(
    String userId,
    dynamic businessData,
  ) async {
    final Set<int> businessIds = {};

    final fromProvider = _asInt(businessData?.businessProfile?['id']);
    if (fromProvider != null) {
      businessIds.add(fromProvider);
    }

    try {
      final rows = await _supabase
          .from('business')
          .select('id')
          .eq('owner_user', userId)
          .limit(5);
      for (final row in (rows as List)) {
        final businessId = _asInt(row['id']);
        if (businessId != null) {
          businessIds.add(businessId);
        }
      }
    } catch (e) {
      debugPrint('Error resolving business ids: $e');
    }

    return businessIds.toList();
  }

  int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  void _addUnique(
    List<NotificationModel> items,
    NotificationModel notification,
  ) {
    // Filter out locally-deleted synthetic notifications.
    if (_localState.deleted.contains(notification.id)) return;
    // Apply locally-marked-read state for synthetic notifications.
    final n = _localState.read.contains(notification.id)
        ? notification.copyWith(isRead: true)
        : notification;
    if (!items.any((e) => e.id == n.id)) {
      items.add(n);
    }
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  /// Recent messages received by this client (one per conversation)
  Future<List<NotificationModel>> _fetchMessageNotifs(int clientId) async {
    try {
      final msgs = await _supabase
          .from('messages')
          .select(
            'id, content, content_type, sender, sender_client, created_at, conversation_id',
          )
          .eq('receiver', clientId)
          .gte(
            'created_at',
            DateTime.now().subtract(const Duration(days: 7)).toIso8601String(),
          )
          .order('created_at', ascending: false)
          .limit(30);

      // One notification per conversation — keep latest message
      final Map<int, Map<String, dynamic>> byConv = {};
      for (final msg in (msgs as List)) {
        final convId = msg['conversation_id'] as int?;
        if (convId == null) continue;
        if (!byConv.containsKey(convId)) byConv[convId] = msg;
      }

      if (byConv.isEmpty) return [];

      // Batch-fetch sender info
      final senderIds = byConv.values
          .map((m) => m['sender'] as int?)
          .whereType<int>()
          .toSet()
          .toList();

      final Map<int, Map<String, dynamic>> senderInfo = {};
      if (senderIds.isNotEmpty) {
        final (info, _) = await _fetchClientBasicInfo(senderIds);
        senderInfo.addAll(info);
      }

      final (_, avatarColumn) = await _fetchClientBasicInfo(senderIds);

      final List<NotificationModel> result = [];
      for (final entry in byConv.entries) {
        final convId = entry.key;
        final msg = entry.value;
        final senderId = msg['sender'] as int?;
        final info = senderId != null ? senderInfo[senderId] : null;
        final avatarValue = (avatarColumn != null && info != null)
            ? info[avatarColumn]
            : null;
        final fn = info?['first_name']?.toString() ?? '';
        final ln = info?['last_name']?.toString() ?? '';
        final senderName = '$fn $ln'.trim();

        String content = msg['content']?.toString() ?? '';
        final cType = msg['content_type']?.toString() ?? 'text';
        if (cType == 'image') {
          content = 'Envió una imagen 📷';
        } else if (cType == 'booking') {
          content = 'Compartió una reserva 📅';
        } else if (cType == 'service') {
          content = 'Compartió un servicio';
        } else if (cType == 'invoice') {
          content = 'Envió una factura 🧾';
        } else if (cType != 'text') {
          content = 'Nuevo mensaje adjunto';
        }
        if (content.length > 90) content = '${content.substring(0, 90)}…';

        final msgDate =
            DateTime.tryParse(msg['created_at']?.toString() ?? '') ??
            DateTime.now();

        result.add(
          NotificationModel(
            id: 'msg_${msg['id']}',
            type: NotificationType.message,
            rawCategory: 'message',
            metadata: {
              'conversation_id': convId,
              'sender_id': senderId,
            },
            priority: NotificationPriority.medium,
            title: senderName.isEmpty ? 'Nuevo mensaje' : senderName,
            body: content.isEmpty ? 'Tienes un nuevo mensaje' : content,
            createdAt: msgDate,
            isRead: false,
            // Lleva directo a la conversación específica.
            actionUrl: '/chats/$convId',
            data: {
              'conversationId': convId,
              'senderId': senderId,
              'avatarUrl': avatarValue?.toString(),
            },
          ),
        );
      }

      return result;
    } catch (e) {
      debugPrint('Error fetching message notifications: $e');
      return [];
    }
  }

  /// Recent bookings where this user is the client
  Future<List<NotificationModel>> _fetchClientBookingNotifs(
    int clientId,
  ) async {
    try {
      final bookings = await _supabase
          .from('bookings')
          .select('id, status, created_at, business_id')
          .eq('client_id', clientId)
          .gte(
            'created_at',
            DateTime.now().subtract(const Duration(days: 30)).toIso8601String(),
          )
          .order('created_at', ascending: false)
          .limit(10);

      if ((bookings as List).isEmpty) return [];

      // Batch-fetch business names
      final bizIds = bookings
          .map((b) => b['business_id'] as int?)
          .whereType<int>()
          .toSet()
          .toList();

      final Map<int, Map<String, dynamic>> bizInfo = {};
      if (bizIds.isNotEmpty) {
        final businesses = await _supabase
            .from('business')
            .select('id, name, profile_image')
            .inFilter('id', bizIds);
        for (final b in (businesses as List)) {
          bizInfo[b['id'] as int] = b;
        }
      }

      final List<NotificationModel> result = [];
      for (final booking in bookings) {
        final bookingId = booking['id'];
        final status = booking['status']?.toString() ?? 'pending';
        final bizId = booking['business_id'] as int?;
        final biz = bizId != null ? bizInfo[bizId] : null;
        final bizName = biz?['name']?.toString() ?? 'Negocio';
        final bizImage = biz?['profile_image']?.toString();
        final bookingDate =
            DateTime.tryParse(booking['created_at']?.toString() ?? '') ??
            DateTime.now();

        final (title, body) = _bookingText(status, bizName, isClient: true);

        result.add(
          NotificationModel(
            id: 'booking_$bookingId',
            type: NotificationType.booking,
            rawCategory: 'booking',
            metadata: {
              'booking_id': bookingId,
              'status': status,
            },
            priority: status == 'confirmed' || status == 'cancelled'
                ? NotificationPriority.high
                : NotificationPriority.medium,
            title: title,
            body: body,
            createdAt: bookingDate,
            isRead: status == 'completed' || status == 'cancelled',
            // Lleva a la lista con el sheet del booking abierto via
            // ConnekSheet (deep-linkable: ?id=X).
            actionUrl: '/client/booking?id=$bookingId',
            data: {
              'bookingId': bookingId,
              'status': status,
              'avatarUrl': bizImage,
            },
          ),
        );
      }

      return result;
    } catch (e) {
      debugPrint('Error fetching client booking notifications: $e');
      return [];
    }
  }

  /// Recent bookings for this business (new reservations from clients)
  Future<List<NotificationModel>> _fetchBizBookingNotifs(int businessId) async {
    try {
      final bookings = await _supabase
          .from('bookings')
          .select('id, status, created_at, client_id')
          .eq('business_id', businessId)
          .gte(
            'created_at',
            DateTime.now().subtract(const Duration(days: 7)).toIso8601String(),
          )
          .order('created_at', ascending: false)
          .limit(10);

      if ((bookings as List).isEmpty) return [];

      // Batch-fetch client names
      final clientIds = bookings
          .map((b) => b['client_id'] as int?)
          .whereType<int>()
          .toSet()
          .toList();

      final Map<int, Map<String, dynamic>> clientInfo = {};
      if (clientIds.isNotEmpty) {
        final (info, _) = await _fetchClientBasicInfo(clientIds);
        clientInfo.addAll(info);
      }

      final (_, avatarColumn) = await _fetchClientBasicInfo(clientIds);

      final List<NotificationModel> result = [];
      for (final booking in bookings) {
        final bookingId = booking['id'];
        final status = booking['status']?.toString() ?? 'pending';
        final cId = booking['client_id'] as int?;
        final info = cId != null ? clientInfo[cId] : null;
        final avatarValue = (avatarColumn != null && info != null)
            ? info[avatarColumn]
            : null;
        final fn = info?['first_name']?.toString() ?? '';
        final ln = info?['last_name']?.toString() ?? '';
        final clientName = '$fn $ln'.trim();
        final clientImage = avatarValue?.toString();
        final bookingDate =
            DateTime.tryParse(booking['created_at']?.toString() ?? '') ??
            DateTime.now();

        final (title, body) = _bookingText(
          status,
          clientName.isEmpty ? 'Un cliente' : clientName,
          isClient: false,
        );

        result.add(
          NotificationModel(
            id: 'biz_booking_$bookingId',
            type: NotificationType.booking,
            rawCategory: 'booking',
            businessBool: true,
            metadata: {
              'booking_id': bookingId,
              'status': status,
            },
            priority: status == 'pending'
                ? NotificationPriority.high
                : NotificationPriority.medium,
            title: title,
            body: body,
            createdAt: bookingDate,
            isRead: status != 'pending',
            // Lleva directo al booking específico (no a la lista).
            actionUrl: '/business/bookings/$bookingId',
            data: {
              'bookingId': bookingId,
              'status': status,
              'avatarUrl': clientImage,
              'isBusiness': true,
            },
          ),
        );
      }

      return result;
    } catch (e) {
      debugPrint('Error fetching biz booking notifications: $e');
      return [];
    }
  }

  /// Returns (title, body) text for a booking notification
  (String, String) _bookingText(
    String status,
    String name, {
    required bool isClient,
  }) {
    if (isClient) {
      switch (status) {
        case 'confirmed':
          return (
            'Reserva confirmada ✅',
            'Tu reserva con $name fue confirmada',
          );
        case 'cancelled':
          return ('Reserva cancelada', 'Tu reserva con $name fue cancelada');
        case 'completed':
          return ('Servicio completado 🎉', 'Tu visita a $name ha finalizado');
        case 'inProgress':
          return ('En progreso', 'Tu servicio con $name está en curso');
        default:
          return ('Nueva reserva 📅', 'Reserva pendiente con $name');
      }
    } else {
      switch (status) {
        case 'pending':
          return ('Nueva solicitud 🔔', '$name solicitó una reserva');
        case 'confirmed':
          return ('Reserva confirmada', 'Confirmaste la reserva de $name');
        case 'completed':
          return ('Servicio completado', 'Completaste el servicio con $name');
        case 'cancelled':
          return ('Reserva cancelada', 'Cancelaste la reserva de $name');
        default:
          return ('Actualización', 'Reserva de $name: $status');
      }
    }
  }

  // ── Realtime ───────────────────────────────────────────────────────────────

  void _setupRealtimeListener(String userId, [int? clientId]) async {
    _subscription?.unsubscribe();

    int? finalClientId = clientId;
    if (finalClientId == null) {
      final res = await _supabase
          .from('client')
          .select('id')
          .eq('user_id', userId)
          .maybeSingle();
      if (res != null) finalClientId = res['id'];
    }

    if (finalClientId != null) {
      final channel = _supabase
          .channel('public:notifications:client_id=eq.$finalClientId')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'client_id',
              value: finalClientId,
            ),
            callback: (payload) {
              _notificationService.handleRealtimeEvent(payload);
              final newNotification = NotificationModel.fromJson(
                payload.newRecord,
              );
              final oldState = state.value ?? [];
              state = AsyncValue.data([newNotification, ...oldState]);
            },
          )
          // UPDATE → status changes (verified/reviewed/attended/deleted) sync
          // across every device of the same client_id in real time.
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'client_id',
              value: finalClientId,
            ),
            callback: (payload) {
              _applyRowUpdate(payload.newRecord);
            },
          )
          // DELETE → admin/GDPR purge. Drop the row from local state.
          .onPostgresChanges(
            event: PostgresChangeEvent.delete,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'client_id',
              value: finalClientId,
            ),
            callback: (payload) {
              final id = payload.oldRecord['id']?.toString();
              if (id == null) return;
              final oldState = state.value ?? [];
              state = AsyncValue.data(
                oldState.where((n) => n.id != id).toList(),
              );
            },
          );
      _subscription = channel.subscribe();
      return;
    }

    try {
      _subscription = _supabase
          .channel('public:notifications:user_id=eq.$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (payload) {
              _notificationService.handleRealtimeEvent(payload);
              final newNotification = NotificationModel.fromJson(
                payload.newRecord,
              );
              final oldState = state.value ?? [];
              state = AsyncValue.data([newNotification, ...oldState]);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (payload) {
              _applyRowUpdate(payload.newRecord);
            },
          )
          .subscribe();
    } catch (e) {
      if (!_isMissingColumnError(e, 'user_id')) {
        debugPrint('Error subscribing user notifications: $e');
      }
    }
  }

  /// Reconcile a single row update from Realtime or from a silent push.
  /// If the row's id is already in state, copyWith the new fields; otherwise
  /// ignore (we only care about updates to rows we've already loaded).
  void _applyRowUpdate(Map<String, dynamic> row) {
    final id = row['id']?.toString();
    if (id == null) return;
    final updated = NotificationModel.fromJson(Map<String, dynamic>.from(row));
    final oldState = state.value ?? [];
    final idx = oldState.indexWhere((n) => n.id == id);
    if (idx == -1) return;
    final next = [...oldState];
    next[idx] = updated;
    state = AsyncValue.data(next);

    // If the row was just soft-deleted, also clear the native banner.
    if (updated.status == NotificationStatus.deleted) {
      _notificationService.cancel(id.hashCode);
      _shownNativeIds.remove(id);
    }
  }

  /// Apply a status change that arrived via a silent push payload (FCM
  /// `notification_status_changed`). Fetches the canonical row from Supabase
  /// to avoid trusting the wire payload for fields the UI depends on.
  Future<void> applyStatusFromPush(int notificationId, String status) async {
    try {
      final row = await _supabase
          .from('notifications')
          .select()
          .eq('id', notificationId)
          .maybeSingle();
      if (row != null) {
        _applyRowUpdate(Map<String, dynamic>.from(row));
      }
    } catch (e) {
      debugPrint('Error applying status from push: $e');
    }
  }

  /// Pull a freshly-pushed notification into the in-app list immediately,
  /// without waiting for the Supabase Realtime INSERT to land. Triggered
  /// from push_service when an FCM payload arrives with a notification_id.
  ///
  /// Idempotent: if the row is already in state we update it in place; if
  /// not, we insert at the top. Chat/message types still get filtered out
  /// the same way build() does, since those live in the chat list.
  Future<void> ingestPushedNotification(int notificationId) async {
    try {
      final row = await _supabase
          .from('notifications')
          .select()
          .eq('id', notificationId)
          .maybeSingle();
      if (row == null) return;

      final notif = NotificationModel.fromJson(Map<String, dynamic>.from(row));

      // Mirror the filter from build(): chat/message belong in the chat list.
      if (notif.type == NotificationType.chat ||
          notif.type == NotificationType.message) {
        return;
      }

      final oldState = state.value ?? [];
      final idx = oldState.indexWhere((n) => n.id == notif.id);
      if (idx == -1) {
        // New row: insert at top, sort consistent with build().
        final next = [notif, ...oldState];
        next.sort((a, b) {
          final p = a.priority.index.compareTo(b.priority.index);
          if (p != 0) return p;
          return b.createdAt.compareTo(a.createdAt);
        });
        state = AsyncValue.data(next);
      } else {
        // Row already there (Realtime got there first): just update.
        final next = [...oldState];
        next[idx] = notif;
        state = AsyncValue.data(next);
      }
    } catch (e) {
      debugPrint('Error ingesting pushed notification: $e');
    }
  }

  // ── Mutations ──────────────────────────────────────────────────────────────

  Future<void> markAsRead(String id) async {
    final current = state.value;
    if (current == null) return;
    // Snapshot para poder revertir si el backend rechaza la mutacion.
    final snapshot = List<NotificationModel>.from(current);
    state = AsyncValue.data(
      current.map((n) => n.id == id ? n.copyWith(isRead: true) : n).toList(),
    );
    if (_isSyntheticId(id)) {
      // Synthetic notifs don't live in `notifications` table; persist read
      // state locally so it survives app restart and provider rebuilds.
      try {
        await _localState.markRead(id);
      } catch (e) {
        state = AsyncValue.data(snapshot);
        debugPrint('Error persisting synthetic read: $e');
        rethrow;
      }
      return;
    }
    try {
      await _supabase
          .from('notifications')
          .update({'is_read': true})
          .eq('id', id);
    } catch (e) {
      // Rollback del state local. Antes el catch silenciaba el error y la
      // UI quedaba "fantasma" como leida hasta el siguiente refresh, ahi
      // se revertia y el usuario veia su accion deshecha sola.
      state = AsyncValue.data(snapshot);
      debugPrint('Error marking read: $e');
      rethrow;
    }
  }

  Future<void> markAllAsRead() async {
    final current = state.value;
    if (current == null) return;
    final snapshot = List<NotificationModel>.from(current);
    // Persist read state for every synthetic notif so it survives restart.
    for (final n in current) {
      if (_isSyntheticId(n.id) && !n.isRead) {
        await _localState.markRead(n.id);
      }
    }
    state = AsyncValue.data(
      current.map((n) => n.copyWith(isRead: true)).toList(),
    );
    try {
      if (_clientId != null) {
        await _supabase
            .from('notifications')
            .update({'is_read': true})
            .eq('client_id', _clientId!);
      } else if (_userId != null) {
        try {
          await _supabase
              .from('notifications')
              .update({'is_read': true})
              .eq('user_id', _userId!);
        } catch (e) {
          if (!_isMissingColumnError(e, 'user_id')) rethrow;
        }
      }
    } catch (e) {
      // Rollback de las DB-backed (sinteticas se quedan marcadas porque
      // su persistencia local ya escribio en SharedPreferences arriba).
      state = AsyncValue.data(
        snapshot.map((n) => _isSyntheticId(n.id)
                ? n.copyWith(isRead: true)
                : n)
            .toList(),
      );
      debugPrint('Error marking all read: $e');
      rethrow;
    }
  }

  Future<void> deleteNotification(String id) async {
    // Soft-delete: mark status='deleted' so it disappears from the team's
    // UI everywhere (Realtime), but the row stays for audit. Synthetic ids
    // (leads/msgs/bookings) don't live in the notifications table — para
    // esos persistimos el delete localmente para que sobreviva al restart.
    final current = state.value;
    if (current == null) return;
    final snapshot = List<NotificationModel>.from(current);
    state = AsyncValue.data(current.where((n) => n.id != id).toList());
    if (_isSyntheticId(id)) {
      try {
        await _localState.markDeleted(id);
      } catch (e) {
        state = AsyncValue.data(snapshot);
        debugPrint('Error persisting synthetic delete: $e');
        rethrow;
      }
      return;
    }
    try {
      await updateStatus(id, NotificationStatus.deleted, optimistic: false);
    } catch (e) {
      // Rollback — el backend rechazo el soft-delete (RLS, 401, etc.).
      state = AsyncValue.data(snapshot);
      debugPrint('Error deleting: $e');
      rethrow;
    }
  }

  /// Move a notification through its workflow state.
  /// pending → verified | reviewed | attended | deleted (or back to pending).
  /// Updates local state optimistically, then persists to backend via the
  /// PATCH /notifications/{id}/status endpoint. Realtime + silent push
  /// propagate the change to every other device of this client_id.
  Future<void> updateStatus(
    String id,
    NotificationStatus status, {
    bool optimistic = true,
  }) async {
    final current = state.value;
    final snapshot = current == null
        ? const <NotificationModel>[]
        : List<NotificationModel>.from(current);
    if (optimistic && current != null) {
      state = AsyncValue.data(
        current.map((n) {
          if (n.id != id) return n;
          return n.copyWith(
            status: status,
            isRead: status != NotificationStatus.pending,
          );
        }).toList(),
      );
    }
    if (_isSyntheticId(id)) return;
    try {
      // Direct table update — RLS allows the team to mutate their own rows.
      // The backend PATCH endpoint does the same plus broadcasts a silent
      // push; that endpoint is preferred when the caller has an HTTP client
      // already wired. For now we update directly to keep the provider
      // standalone.
      await _supabase
          .from('notifications')
          .update({
            'status': status.wireValue,
            'is_read': status != NotificationStatus.pending,
            'status_changed_at': DateTime.now().toUtc().toIso8601String(),
            if (_userId != null) 'status_changed_by': _userId,
          })
          .eq('id', id);
    } catch (e) {
      // Rollback al snapshot anterior cuando el backend rechaza la
      // mutacion. Antes el catch silenciaba el error y la UI quedaba
      // desincronizada con el server hasta el siguiente Realtime push.
      if (optimistic) {
        state = AsyncValue.data(snapshot);
      }
      debugPrint('Error updating status: $e');
      rethrow;
    }
  }

  Future<void> markVerified(String id) =>
      updateStatus(id, NotificationStatus.verified);

  Future<void> markReviewed(String id) =>
      updateStatus(id, NotificationStatus.reviewed);

  Future<void> markAttended(String id) =>
      updateStatus(id, NotificationStatus.attended);

  bool _isSyntheticId(String id) =>
      id.startsWith('lead_') ||
      id.startsWith('msg_') ||
      id.startsWith('booking_') ||
      id.startsWith('biz_booking_');

  Future<void> clearAll() async {
    final current = state.value ?? const <NotificationModel>[];
    final snapshot = List<NotificationModel>.from(current);
    // Persist delete for every synthetic notif so they don't reappear on rebuild.
    for (final n in current) {
      if (_isSyntheticId(n.id)) {
        await _localState.markDeleted(n.id);
      }
    }
    state = const AsyncValue.data([]);
    try {
      if (_clientId != null) {
        await _supabase
            .from('notifications')
            .delete()
            .eq('client_id', _clientId!);
      } else if (_userId != null) {
        try {
          await _supabase
              .from('notifications')
              .delete()
              .eq('user_id', _userId!);
        } catch (e) {
          if (!_isMissingColumnError(e, 'user_id')) rethrow;
        }
      }
    } catch (e) {
      // Rollback — si el backend no pudo borrar (RLS, red), revertimos
      // para no dejar al usuario con bandeja "fantasma vacia" mientras
      // el server sigue teniendo las notifs. Pero conservamos los soft-
      // deletes locales de sinteticas (esas si quedaron persistidas).
      state = AsyncValue.data(
        snapshot.where((n) => !_isSyntheticId(n.id)).toList(),
      );
      debugPrint('Error clearing: $e');
      rethrow;
    }
  }

  int get unreadCount => state.value?.where((n) => !n.isRead).length ?? 0;

  List<NotificationModel> filterByType(NotificationType type) =>
      state.value?.where((n) => n.type == type).toList() ?? [];

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => build());
  }
}
