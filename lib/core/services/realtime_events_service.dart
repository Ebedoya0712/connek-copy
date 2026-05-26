import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/network/websocket_client.dart';

/// Bus de eventos en tiempo real sobre Max-V-Sockets.
///
/// El backend (connek-ai) emite mensajes con `type` específico cuando ocurre
/// algo: post creado, like, comentario, etc. Este servicio los normaliza y los
/// expone como streams tipados para que cualquier provider los pueda consumir
/// sin tener que parsear el JSON crudo.
///
/// IMPORTANTE: Los eventos de chat NO pasan por aquí — el chat usa Supabase
/// Realtime directamente.
///
/// Convención de mensajes desde el backend:
/// ```json
/// {
///   "type": "post_created" | "post_updated" | "post_deleted" | "post_liked" | "post_commented",
///   "data": { ...payload completo... }
/// }
/// ```
class RealtimeEventsService {
  final MaxVSocketsClient _client;
  StreamSubscription<Map<String, dynamic>>? _sub;

  // Streams tipados — broadcast para que múltiples providers escuchen
  final _postEvents = StreamController<RealtimePostEvent>.broadcast();
  final _genericEvents = StreamController<RealtimeGenericEvent>.broadcast();

  Stream<RealtimePostEvent> get postEvents => _postEvents.stream;
  Stream<RealtimeGenericEvent> get genericEvents => _genericEvents.stream;

  RealtimeEventsService(this._client) {
    _sub = _client.messageStream.listen(_onMessage, onError: (e) {
      debugPrint('🎯 RealtimeEvents: stream error: $e');
    });
  }

  void _onMessage(Map<String, dynamic> msg) {
    final type = msg['type']?.toString();
    if (type == null) return;

    // Skip chat events entirely — chat uses Supabase Realtime
    if (type.startsWith('chat_')) return;

    final data = msg['data'];
    final dataMap = data is Map<String, dynamic>
        ? data
        : (data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{});

    debugPrint('🎯 RealtimeEvents: received $type');

    // Posts
    if (type.startsWith('post_')) {
      final kind = _parsePostKind(type);
      if (kind != null) {
        _postEvents.add(RealtimePostEvent(kind: kind, data: dataMap));
      }
      return;
    }

    // Otros eventos: notification, ops, etc.
    _genericEvents.add(RealtimeGenericEvent(type: type, data: dataMap));
  }

  PostEventKind? _parsePostKind(String type) {
    switch (type) {
      case 'post_created':
        return PostEventKind.created;
      case 'post_updated':
        return PostEventKind.updated;
      case 'post_deleted':
        return PostEventKind.deleted;
      case 'post_liked':
        return PostEventKind.liked;
      case 'post_commented':
        return PostEventKind.commented;
      default:
        return null;
    }
  }

  void dispose() {
    _sub?.cancel();
    _postEvents.close();
    _genericEvents.close();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Eventos tipados
// ─────────────────────────────────────────────────────────────────────────────

enum PostEventKind { created, updated, deleted, liked, commented }

class RealtimePostEvent {
  final PostEventKind kind;
  final Map<String, dynamic> data;

  const RealtimePostEvent({required this.kind, required this.data});

  int? get postId => (data['id'] as num?)?.toInt();
  int? get businessId => (data['business_id'] as num?)?.toInt();
}

class RealtimeGenericEvent {
  final String type;
  final Map<String, dynamic> data;
  const RealtimeGenericEvent({required this.type, required this.data});
}

// ─────────────────────────────────────────────────────────────────────────────
// Provider
// ─────────────────────────────────────────────────────────────────────────────

final realtimeEventsProvider = Provider<RealtimeEventsService>((ref) {
  final client = ref.watch(maxVSocketsProvider);
  final service = RealtimeEventsService(client);
  ref.onDispose(service.dispose);
  return service;
});
