import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../../core/models/accounts_model.dart';
import 'active_call_provider.dart';

class IncomingCall {
  final String callId;
  final String callerName;
  final String? callerImage;
  final bool isVideo;
  final int? conversationId;
  final int? callerId;

  IncomingCall({
    required this.callId,
    required this.callerName,
    this.callerImage,
    this.isVideo = true,
    this.conversationId,
    this.callerId,
  });

  factory IncomingCall.fromPayload(Map<String, dynamic> payload) {
    final caller = payload['caller'] as Map<String, dynamic>? ?? {};
    final isVideo = caller['isVideo'] ?? caller['is_video'];

    return IncomingCall(
      callId: payload['call_id'] as String? ?? '',
      callerName: caller['first_name'] ?? caller['name'] ?? 'Usuario',
      callerImage: caller['profile_url'] ?? caller['profile_image'],
      isVideo: isVideo == true || isVideo?.toString() == 'true',
      conversationId: (payload['conversation_id'] as num?)?.toInt(),
      callerId: (caller['id'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is IncomingCall &&
          runtimeType == other.runtimeType &&
          callId == other.callId;

  @override
  int get hashCode => callId.hashCode;
}

final callSignalingProvider =
    NotifierProvider<CallSignalingNotifier, IncomingCall?>(
  CallSignalingNotifier.new,
);

class CallSignalingNotifier extends Notifier<IncomingCall?> {
  final List<RealtimeChannel> _channels = [];

  @override
  IncomingCall? build() {
    final clientId = ref.watch(clientIdProvider);
    final businesses = ref.watch(userBusinessesProvider);
    
    // Dispose previous channels
    ref.onDispose(() {
      final supabase = Supabase.instance.client;
      for (final ch in _channels) {
        supabase.removeChannel(ch);
      }
      _channels.clear();
    });

    if (clientId != null) {
      _initListeners(clientId, businesses);
    }

    return null;
  }

  void _initListeners(int clientId, List<BusinessDataMini> businesses) {
    final supabase = Supabase.instance.client;
    
    // Clear old channels
    for (final ch in _channels) {
      supabase.removeChannel(ch);
    }
    _channels.clear();
    
    // 1. Listen to personal channel
    final personalCh = supabase.channel('user:$clientId');
    _joinChannel(personalCh, 'Person:$clientId');
    _channels.add(personalCh);
    
    // 2. Listen to business channels
    for (final biz in businesses) {
      final bizCh = supabase.channel('business:${biz.id}');
      _joinChannel(bizCh, 'Business:${biz.id}');
      _channels.add(bizCh);
    }
  }

  void _joinChannel(RealtimeChannel ch, String label) {
    ch.onBroadcast(
        event: 'incoming_call',
        callback: (payload) {
          final incoming = IncomingCall.fromPayload(payload);
          if (incoming.callId.isEmpty) {
            debugPrint('📞 [Signaling] ($label) ignorando incoming sin call_id');
            return;
          }

          // ── DEDUP 1: mismo callId que el state actual ──────────
          // El caller manda el broadcast DOS veces (cubre races
          // de subscribe), Y el backend Heroku lo manda otra vez
          // por su cuenta. Sin este check el overlay parpadeaba 3
          // veces para una sola llamada.
          final current = state;
          if (current != null && current.callId == incoming.callId) {
            debugPrint('📞 [Signaling] ($label) duplicado del callId '
                '${incoming.callId} — ignorando');
            return;
          }

          // ── DEDUP 2: ya estoy en otra llamada ─────────────────
          // Si tengo una llamada CONECTADA, el nuevo caller está
          // tratando de meterse encima. Le mandamos hangup
          // inmediato y NO mostramos el overlay encima de la
          // llamada actual.
          final active = ref.read(activeCallProvider);
          if (active != null && active.isConnected) {
            debugPrint('📞 [Signaling] ($label) llamada activa '
                '(${active.callId}) — rechazando ${incoming.callId}');
            _sendBusyHangup(ch, incoming.callId);
            return;
          }

          // ── DEDUP 3: hay otra llamada SONANDO sin atender ─────
          // Nuevo incoming llega antes de que aceptes/rechaces el
          // anterior. Mantenemos el primero (más antiguo) y
          // rechazamos el nuevo. Sin esto el state se sobreescribía
          // y el primer caller quedaba esperando para siempre.
          if (current != null) {
            debugPrint('📞 [Signaling] ($label) ya hay incoming '
                '${current.callId} ringing — rechazando '
                '${incoming.callId}');
            _sendBusyHangup(ch, incoming.callId);
            return;
          }

          debugPrint('📞 [Signaling] ($label) Incoming Call: $payload');
          state = incoming;
        },
      )
      .onBroadcast(
        event: 'hangup',
        callback: (payload) {
          // Solo limpiamos si el hangup es para la llamada que
          // estamos mostrando. Sin esto, un hangup viejo de una
          // llamada distinta cerraba el overlay de la llamada
          // actual.
          final hangupCallId = payload['call_id']?.toString() ?? '';
          final current = state;
          if (current != null &&
              hangupCallId.isNotEmpty &&
              current.callId != hangupCallId) {
            debugPrint('📞 [Signaling] ($label) hangup de otra llamada '
                '($hangupCallId) — ignorando');
            return;
          }
          debugPrint('📞 [Signaling] ($label) Hangup: $payload');
          state = null;
        },
      )
      .subscribe((status, [error]) {
        debugPrint('📡 [Signaling] ($label) Status: $status');
      });
  }

  /// Manda un hangup al caller para que vea "ocupado" en lugar de
  /// quedarse en "Llamando..." indefinidamente.
  void _sendBusyHangup(RealtimeChannel ch, String callId) {
    try {
      ch.sendBroadcastMessage(
        event: 'hangup',
        payload: {'call_id': callId, 'reason': 'busy'},
      );
    } catch (e) {
      debugPrint('📞 [Signaling] busy hangup failed: $e');
    }
  }

  void clear() => state = null;
  
  void rejectCall(String callId) {
    // Notify on the first channel (usually personal) or we could broadcast to all active
    if (_channels.isNotEmpty) {
      _channels.first.sendBroadcastMessage(
        event: 'hangup',
        payload: {'call_id': callId},
      );
    }
    state = null;
  }
}
