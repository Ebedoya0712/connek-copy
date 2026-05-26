import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/routes/app_router.dart' show rootNavigatorKey;
import 'package:connek_frontend/routes/deep_link_resolver.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;

  Future<void> initialize() async {
    if (_isInitialized) return;

    // Android Initialization
    const androidSettings = AndroidInitializationSettings(
      '@drawable/ic_notification',
    );

    // iOS Initialization
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    // Request permissions + pre-create channels for Android 13+
    if (!kIsWeb && Platform.isAndroid) {
      final androidImplementation = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidImplementation?.requestNotificationsPermission();

      // Pre-crear todos los canales para que FCM pueda entregar notifs aunque
      // la app nunca las haya mostrado localmente. Sin esto, Android descarta
      // pushes con channel_id desconocido.
      for (final entry in _channels.entries) {
        final (channelId, channelName, channelDesc) = entry.value;
        final withSound = _soundChannels.contains(entry.key);
        await androidImplementation?.createNotificationChannel(
          AndroidNotificationChannel(
            channelId, channelName,
            description: channelDesc,
            importance: withSound ? Importance.max : Importance.high,
            playSound: withSound,
            enableVibration: true,
            showBadge: true,
          ),
        );
      }
    }

    _isInitialized = true;
    debugPrint('🔔 NotificationService initialized');
  }

  void _onNotificationTap(NotificationResponse response) {
    debugPrint('🔔 Notification Tapped: ${response.payload}');
    final raw = response.payload;
    if (raw == null || raw.isEmpty) return;

    Map<String, dynamic> payload;
    try {
      payload = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return;
    }

    final route = DeepLinkResolver.routeForPayload(payload);
    if (route == null) return;

    final ctx = rootNavigatorKey.currentContext;
    // go() — not push(). A push notification tap should land the user ON the
    // resolved route, not stack it on top of the current shell. push() to a
    // root-navigator route from a shell context renders white on iOS and
    // loses the deep-link context (user ends on /buy/summary instead of the
    // booking they tapped).
    if (ctx != null) ctx.go(route);
  }

  // Channel IDs per category for grouped notifications (WhatsApp style)
  static const _channels = {
    'lead':       ('connek_leads',     'Leads',              'Nuevos leads y solicitudes'),
    'booking':    ('connek_bookings',  'Reservas',           'Reservas y citas'),
    'chat':       ('connek_messages',  'Mensajes',           'Mensajes de chat'),
    'payment':    ('connek_payments',  'Pagos',              'Pagos y facturas'),
    'system':     ('connek_system',    'Sistema',            'Alertas del sistema'),
    // Llamadas entrantes — debe existir y ser HIGH importance para que
    // flutter_callkit_incoming pueda mostrar la pantalla fullscreen aunque
    // el device esté bloqueado (Android 8+ exige channel_id válido).
    'call':       ('connek_calls',     'Llamadas',           'Llamadas entrantes'),
    // Nuevos tipos
    'recent':     ('connek_recent',    'Recientes',          'Actividad reciente: likes, tareas, posts'),
    'reminder':   ('connek_reminder',  'Recordatorios',      'Recordatorios inteligentes'),
    'default':    ('connek_general',   'Connek',             'Notificaciones generales'),
  };

  // Canales con sonido habilitado
  static const _soundChannels = {'chat', 'reminder', 'call'};

  /// Get channel config for a category
  static (String id, String name, String desc) _channelFor(String? category) {
    if (category != null && _channels.containsKey(category)) {
      return _channels[category]!;
    }
    return _channels['default']!;
  }

  /// Devuelve el groupId / threadIdentifier estable según categoría y
  /// entidad. Esto es lo que el SO usa para acumular notificaciones en
  /// un solo "stack" en la bandeja (igual que WhatsApp agrupa por
  /// contacto, Gmail agrupa por hilo, etc.).
  ///
  /// Reglas:
  ///   - Si hay `entityId`: agrupa por entidad concreta. Ejemplos:
  ///       chat_42         → mensajes de la conversación 42
  ///       booking_17      → eventos de la reserva 17
  ///       lead_8          → updates del lead 8
  ///       invoice_91      → cambios en la factura 91
  ///       call_3          → eventos de la llamada 3
  ///   - Si NO hay entityId: agrupa por categoría completa. Ejemplos:
  ///       connek_chat     → todos los chats juntos
  ///       connek_payment  → todos los pagos juntos
  ///   Esto es lo que evita saturar el status bar: el usuario ve
  ///   máximo una entrada por categoría/entidad, no una por evento.
  static String _groupIdFor(String? category, int? entityId) {
    final cat = (category ?? 'default').toLowerCase();
    if (entityId == null) return 'connek_$cat';
    // Map de categoría → prefijo de entidad. Si la categoría no está
    // en el map, usamos 'connek_{cat}_{id}' como genérico.
    switch (cat) {
      case 'chat':
      case 'message':
        return 'chat_$entityId';
      case 'booking':
        return 'booking_$entityId';
      case 'lead':
        return 'lead_$entityId';
      case 'invoice':
      case 'payment':
        return 'invoice_$entityId';
      case 'call':
      case 'scheduled_call':
        return 'call_$entityId';
      case 'task':
      case 'task_assigned':
      case 'task_status_changed':
      case 'task_evidence':
      case 'task_comment':
        return 'task_$entityId';
      case 'review':
        return 'review_$entityId';
      default:
        return 'connek_${cat}_$entityId';
    }
  }

  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
    String? category,
    /// ID de la entidad concreta (conversation_id, booking_id, lead_id,
    /// invoice_id, call_id, task_id…). Cuando viene, las notificaciones
    /// del mismo recurso se acumulan en un solo "stack" en la bandeja
    /// del SO (estilo WhatsApp). Si no se pasa, agrupa por categoría
    /// para evitar saturar el status bar con mensajes individuales.
    int? entityId,
    /// Alias backward-compatible: callers viejos pueden seguir pasando
    /// `conversationId` y se trata como `entityId` cuando la categoría
    /// es chat/message.
    int? conversationId,
  }) async {
    final (channelId, channelName, channelDesc) = _channelFor(category);

    final withSound = _soundChannels.contains(category);

    // Resolver entity id: prioridad explícita > alias conversationId.
    final effectiveEntityId = entityId ?? conversationId;
    final groupId = _groupIdFor(category, effectiveEntityId);

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDesc,
      importance: withSound ? Importance.max : Importance.defaultImportance,
      priority: withSound ? Priority.high : Priority.defaultPriority,
      icon: '@drawable/ic_notification',
      largeIcon: const DrawableResourceAndroidBitmap('@mipmap/launcher_icon'),
      groupKey: groupId,
      setAsGroupSummary: false,
      autoCancel: true,
      playSound: withSound,
      enableVibration: category != 'call',
      // tag: Android reemplaza/agrupa por este valor en la bandeja.
      // Mismo tag = mismo slot. Combinado con `id` estable por entidad
      // (en los callers), garantiza que el status bar no se sature
      // con eventos individuales.
      tag: groupId,
      styleInformation: BigTextStyleInformation(body),
    );

    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: withSound,
      threadIdentifier: groupId,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    // Skip native notifications on Web if it's a call to avoid browser "ding" sounds
    // overlapping with our custom ringtone.
    if (kIsWeb && category == 'call') {
      debugPrint('🔔 [Notification] Skipping native alert on Web for call to avoid double sound.');
      return;
    }

    // ── ID estable por entidad ──────────────────────────────────────
    // Si hay entityId, lo usamos como notification id. Esto hace que
    // updates posteriores del mismo recurso REEMPLACEN la entrada en
    // la bandeja en lugar de añadir otra (ej: 5 cambios de status del
    // booking 17 = una sola entrada que se actualiza, no 5 entradas).
    // Si el caller pasó un id propio y NO hay entityId, respetamos su id.
    final effectiveId = effectiveEntityId ?? id;
    await _localNotifications.show(effectiveId, title, body, details, payload: payload);
  }

  /// Show a group summary notification (Android inbox style, like WhatsApp)
  Future<void> showGroupSummary({
    required String category,
    required int count,
    required List<String> lines,
  }) async {
    final (channelId, channelName, channelDesc) = _channelFor(category);
    // El group summary agrega TODAS las notificaciones de la categoría
    // (sin entidad específica), así que usamos el group id genérico
    // por categoría — el mismo que usan las notificaciones individuales
    // cuando no hay entityId.
    final groupId = _groupIdFor(category, null);

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDesc,
      importance: Importance.max,
      priority: Priority.high,
      groupKey: groupId,
      setAsGroupSummary: true,
      autoCancel: true,
      styleInformation: InboxStyleInformation(
        lines.take(7).toList(),
        contentTitle: '$count $channelName',
        summaryText: '$count notificaciones',
      ),
    );

    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: false,
      threadIdentifier: groupId,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    // Use a stable ID per category for the summary
    final summaryId = 'summary_$category'.hashCode;
    await _localNotifications.show(summaryId, '$count $channelName', '${lines.first}${lines.length > 1 ? ' y ${lines.length - 1} más' : ''}', details);
  }

  /// Cancel a specific native notification by ID
  Future<void> cancel(int id) async {
    await _localNotifications.cancel(id);
  }

  /// Cancel all native notifications
  Future<void> cancelAll() async {
    await _localNotifications.cancelAll();
  }

  // Parse Supabase Realtime Payload and show notification
  void handleRealtimeEvent(PostgresChangePayload payload) {
    try {
      if (payload.eventType == PostgresChangeEvent.insert) {
        final r = payload.newRecord;

        // Try multiple field combinations
        final title = r['title']?.toString() ??
            r['notification_type']?.toString() ??
            'Connek';
        final body = r['body']?.toString() ??
            r['message']?.toString() ??
            r['content']?.toString() ??
            r['description']?.toString() ??
            'Nueva notificación';

        showNotification(
          id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
          title: title,
          body: body,
          payload: jsonEncode(r),
        );
      }
    } catch (e) {
      debugPrint('❌ Error handling notification event: $e');
    }
  }

  /// Show a chat message notification
  Future<void> showChatNotification({
    required String senderName,
    required String message,
    int? conversationId,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'connek_messages',
      'Mensajes',
      channelDescription: 'Notificaciones de mensajes de chat',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@drawable/ic_notification',
      largeIcon: DrawableResourceAndroidBitmap('@mipmap/launcher_icon'),
      category: AndroidNotificationCategory.message,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: false,
    );
    const details = NotificationDetails(android: androidDetails, iOS: iosDetails);

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      senderName,
      message,
      details,
      payload: conversationId != null ? '{"type":"chat","conversation_id":$conversationId}' : null,
    );
  }
}
