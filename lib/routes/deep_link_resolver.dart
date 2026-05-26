import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:connek_frontend/features/notifications/data/models/notification_model.dart';

/// Centralized deep-link resolver for notifications.
///
/// Converts a notification (in-app `NotificationModel` or a raw FCM data
/// payload `Map<String, dynamic>`) into the app route that takes the user
/// directly to the originating resource (specific booking, invoice, chat,
/// lead, review, etc.) instead of dumping them on a list.
///
/// Usage:
/// ```dart
/// // in-app tap
/// DeepLinkResolver.open(context, notification);
///
/// // push handler
/// DeepLinkResolver.openFromPayload(context, message.data);
/// ```
class DeepLinkResolver {
  DeepLinkResolver._();

  /// Route for an in-app notification.
  static String? routeFor(NotificationModel n) {
    final metadata = n.metadata ?? const {};
    final explicit = _normalizeActionUrl(n.actionUrl);
    final upgraded = _upgradeGenericActionUrl(
      explicit,
      category: n.rawCategory,
      metadata: metadata,
      businessMode: n.businessBool,
    );
    if (upgraded != null) return upgraded;
    return _resolve(
      category: n.rawCategory,
      metadata: metadata,
      businessMode: n.businessBool,
    );
  }

  /// Route for a raw FCM payload (`RemoteMessage.data`).
  static String? routeForPayload(Map<String, dynamic> payload) {
    final category = payload['category']?.toString();
    final businessMode = _parseBool(payload['business_bool']);
    final explicit = _normalizeActionUrl(payload['action_url']?.toString());
    final upgraded = _upgradeGenericActionUrl(
      explicit,
      category: category,
      metadata: payload,
      businessMode: businessMode,
    );
    if (upgraded != null) return upgraded;
    return _resolve(
      category: category,
      metadata: payload,
      businessMode: businessMode,
    );
  }

  /// Returns a more specific deep-link when `action_url` points at a generic
  /// list and the payload carries enough metadata to land on the resource
  /// itself.
  ///
  /// Why: backend rows have historically stored '/business/bookings' (the
  /// list) in `action_url` even when `metadata.booking_id` is present. The
  /// caller used to honor `action_url` verbatim, dropping the user on the
  /// list/buy-tab summary instead of the booking modal. We rewrite those
  /// generic URLs in-place, while leaving any non-generic explicit URL
  /// untouched (it's still the most specific thing the backend computed).
  static String? _upgradeGenericActionUrl(
    String? explicit, {
    required String? category,
    required Map<String, dynamic> metadata,
    required bool businessMode,
  }) {
    if (explicit == null) return null;
    final cat = (category ?? '').toLowerCase();
    int? idOf(String key) {
      final v = metadata[key];
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }
    if (cat == 'booking' || cat == 'lead') {
      final bookingId = idOf('booking_id') ?? idOf('bookingId');
      if (bookingId != null) {
        if (explicit == '/business/bookings' ||
            explicit == '/client/booking' ||
            explicit == '/client/bookings') {
          return businessMode
              ? '/business/bookings/$bookingId'
              : '/client/booking/$bookingId';
        }
      }
    }
    // Chat: si actionUrl es /chats (lista) pero tenemos conv_id en
    // metadata, upgradeamos a /chats/<id> para llevar al chat directo.
    if (cat == 'chat' ||
        cat == 'message' ||
        cat == 'messages' ||
        cat == 'msg' ||
        cat == 'new_message' ||
        cat == 'chat_message') {
      final convId = idOf('conversation_id') ??
          idOf('conversationId') ??
          idOf('chat_id') ??
          idOf('chatId') ??
          idOf('conv_id') ??
          idOf('convId');
      if (convId != null &&
          (explicit == '/chats' || explicit == '/chat')) {
        return '/chats/$convId';
      }
    }
    return explicit;
  }

  static String? _normalizeActionUrl(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    // Only accept in-app routes; ignore http(s)/mailto/tel/etc. so we don't
    // try to push a non-route into GoRouter.
    if (!trimmed.startsWith('/')) return null;
    return trimmed;
  }

  /// Navigate to the resolved route. Safe no-op if no route matches.
  ///
  /// Uses go() instead of push() because most deep-links target shell
  /// routes (chats, bookings list, leads). Pushing a shell route on top of
  /// a root-navigator route (e.g. BookingDetailsPage) ends up rendering a
  /// white screen on iOS — go() resets the location and lets the shell
  /// rebuild around the new destination.
  static bool open(BuildContext context, NotificationModel n) {
    final route = routeFor(n);
    if (route == null) return false;
    context.go(route);
    return true;
  }

  static bool openFromPayload(BuildContext context, Map<String, dynamic> payload) {
    final route = routeForPayload(payload);
    if (route == null) return false;
    context.go(route);
    return true;
  }

  // ── Core resolver ─────────────────────────────────────────────────────────

  static String? _resolve({
    required String? category,
    required Map<String, dynamic> metadata,
    required bool businessMode,
  }) {
    int? idOf(String key) {
      final v = metadata[key];
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    // ── Inferir categoría cuando llega vacía ───────────────────────────
    // En iOS (APNs) hay casos donde `category` no llega al payload del
    // root porque queda solo dentro de `aps.category` (que Flutter no
    // expone via RemoteMessage.data). Sin categoría, el switch nunca
    // matchea y el push de chat termina en /chats en vez de /chats/{id}.
    //
    // Defensa: si no hay categoría pero el payload trae
    // conversation_id / chat_id, asumimos que es un chat. Lo mismo para
    // booking_id, invoice_id, lead_id, call_id, task_id.
    String cat = (category ?? '').toLowerCase().trim();
    if (cat.isEmpty || cat == 'null' || cat == 'default') {
      if (idOf('conversation_id') != null ||
          idOf('conversationId') != null ||
          idOf('chat_id') != null ||
          idOf('chatId') != null ||
          idOf('conv_id') != null ||
          idOf('convId') != null ||
          idOf('message_id') != null ||
          idOf('messageId') != null) {
        cat = 'chat';
        debugPrint('🔔 DeepLinkResolver: categoría inferida → chat');
      } else if (idOf('booking_id') != null || idOf('bookingId') != null) {
        cat = 'booking';
        debugPrint('🔔 DeepLinkResolver: categoría inferida → booking');
      } else if (idOf('invoice_id') != null || idOf('quote_id') != null) {
        cat = 'invoice';
        debugPrint('🔔 DeepLinkResolver: categoría inferida → invoice');
      } else if (idOf('lead_id') != null) {
        cat = 'lead';
        debugPrint('🔔 DeepLinkResolver: categoría inferida → lead');
      } else if (idOf('call_id') != null) {
        cat = 'scheduled_call';
        debugPrint('🔔 DeepLinkResolver: categoría inferida → call');
      } else if (idOf('task_id') != null) {
        cat = 'task';
        debugPrint('🔔 DeepLinkResolver: categoría inferida → task');
      }
    }

    switch (cat) {
      // ── Chat / direct messages ────────────────────────────────────────────
      case 'chat':
      case 'chats':
      case 'message':
      case 'messages':
      case 'msg':
      case 'new_message':
      case 'chat_message':
      case 'message_received':
      case 'new_chat_message':
        // Probamos múltiples nombres de key porque a lo largo del
        // tiempo el backend ha enviado `conversation_id`,
        // `conversationId`, `chat_id` y a veces solo `id` cuando el
        // payload viene de la cola legacy. Si encontramos cualquiera
        // armamos la ruta directa al chat; si no, fallback a la lista.
        final convId = idOf('conversation_id') ??
            idOf('conversationId') ??
            idOf('chat_id') ??
            idOf('chatId') ??
            idOf('conv_id') ??
            idOf('convId') ??
            idOf('conversation') ??
            idOf('chat') ??
            idOf('id');
        if (convId != null) {
          // Si la push de chat tambien trae booking_id (mensaje que
          // contiene una booking card compartida), agregamos el
          // query param para que la ChatPage la resalte con glow.
          final bid = idOf('booking_id') ?? idOf('bookingId');
          if (bid != null) {
            debugPrint(
              '🔔 DeepLinkResolver: chat con booking → '
              '/chats/$convId?highlightBooking=$bid',
            );
            return '/chats/$convId?highlightBooking=$bid';
          }
          debugPrint('🔔 DeepLinkResolver: chat → /chats/$convId');
          return '/chats/$convId';
        }
        debugPrint(
          '🔔 DeepLinkResolver: chat sin conversation_id, '
          'metadata=$metadata. Fallback a /chats.',
        );
        return '/chats';

      // ── Bookings ──────────────────────────────────────────────────────────
      case 'booking':
        final bookingId = idOf('booking_id') ?? idOf('bookingId');
        // Si la push tambien trae conversation_id (caso comun cuando
        // la booking se compartio en un chat), preferimos llevar al
        // usuario al chat con la booking resaltada (glow pulsante 2s)
        // en lugar de la pantalla de detalle. Asi el contexto de la
        // conversacion no se pierde.
        final convForBooking = idOf('conversation_id') ??
            idOf('conversationId') ??
            idOf('chat_id');
        if (convForBooking != null && bookingId != null) {
          return '/chats/$convForBooking?highlightBooking=$bookingId';
        }
        if (bookingId != null) {
          return businessMode
              ? '/business/bookings/$bookingId'
              : '/client/booking/$bookingId';
        }
        return businessMode ? '/business/bookings' : '/client/booking';

      // ── Leads (business only) ─────────────────────────────────────────────
      case 'lead':
        // Backend also sends "lead" for NEW bookings historically (legacy).
        // If there's a booking_id, treat it as a booking instead.
        final bookingId = idOf('booking_id');
        if (bookingId != null) {
          return businessMode
              ? '/business/bookings/$bookingId'
              : '/client/booking/$bookingId';
        }
        return '/business/leads';

      // ── Invoices ──────────────────────────────────────────────────────────
      case 'invoice':
      case 'payment':
        final invoiceId = idOf('invoice_id') ?? idOf('quote_id');
        if (invoiceId != null) {
          return '/client/invoices/pdf/$invoiceId';
        }
        return businessMode ? '/business/sales' : '/client/invoices';

      // ── Reviews ───────────────────────────────────────────────────────────
      case 'review':
        // Post-service review request → open the booking so client can rate inline.
        final bookingId = idOf('booking_id');
        if (!businessMode && bookingId != null) {
          return '/client/booking/$bookingId';
        }
        return businessMode ? '/business/profile' : '/client/bookings';

      // ── Staff invites (handled by existing inline buttons — no nav) ───────
      case 'staff_invite':
      case 'staff_invite_owner':
        return null;

      // ── Scheduled calls ───────────────────────────────────────────────────
      case 'scheduled_call':
        final callId = idOf('call_id');
        return callId != null ? '/call/$callId' : null;

      // ── Social (reactions, follows, etc.) ─────────────────────────────────
      case 'social':
        return businessMode ? '/business/profile' : '/profile';

      // ── Tasks (staff management — assigned, status change, evidence, comment)
      case 'task':
      case 'task_assigned':
      case 'task_status_changed':
      case 'task_evidence':
      case 'task_comment':
        // Empleado: lleva al portal de empleado (ahí están sus tareas).
        // Business owner: no hay ruta directa, lo manda al dashboard de
        // empleados desde donde puede gestionar tareas.
        if (businessMode) return '/business/employees';
        return '/employee';

      // ── Attendance (check-in / check-out de empleados) ────────────────────
      case 'attendance':
      case 'attendance_checked_in':
      case 'attendance_checked_out':
        return businessMode ? '/business/employees' : '/employee';

      // ── Service requests / quotes ─────────────────────────────────────────
      // Business side: the push usually carries a lead_id (the row in `leads`)
      // and we don't want to dump them on a generic list — `/business/leads`
      // is the inbox where the new request lives at the top.
      // Client side: requests are listed in `/client/requests`. If a quote
      // arrived (response to the request) we still land them there — the
      // quote shows up inline against the originating request.
      case 'request':
      case 'quote':
      case 'request_response':
        if (businessMode) return '/business/leads';
        return '/client/requests';

      // ── Incoming call (data-only push handled elsewhere; in-app row tap
      // should still reopen the call screen so the user can rejoin) ─────────
      case 'call':
      case 'incoming_call':
      case 'missed_call':
        final callId = metadata['call_id']?.toString();
        if (callId != null && callId.isNotEmpty) return '/call/$callId';
        return '/chats';

      // ── System / reminder / unknown → no deep-link ────────────────────────
      case 'system':
      case 'reminder':
      default:
        return null;
    }
  }

  static bool _parseBool(dynamic v) {
    if (v is bool) return v;
    if (v == null) return false;
    final s = v.toString().toLowerCase();
    return s == 'true' || s == '1';
  }
}
