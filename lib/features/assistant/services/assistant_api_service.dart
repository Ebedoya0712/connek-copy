import 'package:flutter/foundation.dart';
import '../../../core/network/websocket_client.dart';
import '../models/assistant_context.dart';
import '../models/assistant_intent.dart';
import '../models/assistant_message.dart';

/// Handles API calls to the assistant backend.
class AssistantApiService {
  final MaxVSocketsClient _sockets;
  AssistantApiService(this._sockets);

  /// Parse user text into a structured intent using WebSockets RPC.
  Future<AssistantIntent> parseIntent({
    required String text,
    required AssistantContext context,
    List<AssistantMessage> history = const [],
  }) async {
    try {
      final payload = {
        'text': text,
        'context': context.toJson(),
        'conversation_history': history.map((m) => m.toJson()).toList(),
      };

      final res = await _sockets.sendRpc('luci_parse_intent', payload);

      if (res['status'] == 'success' && res['data'] != null) {
        return AssistantIntent.fromJson(res['data'] as Map<String, dynamic>);
      }

      // Fallback: treat as general question
      return AssistantIntent(
        intent: 'general_question',
        responseText: 'Hubo un problema de conexión con el Asistente.',
      );
    } catch (e) {
      debugPrint('AssistantApiService.parseIntent error: $e');
      return _localFallbackParse(text);
    }
  }

  /// Simple local fallback when backend is unavailable.
  AssistantIntent _localFallbackParse(String text) {
    final lower = text.toLowerCase().trim();

    // Navigation intents
    if (_matchAny(lower, ['ir a facturas', 'facturas', 'go to invoices', 'invoices'])) {
      return const AssistantIntent(intent: 'go_invoices', responseText: 'Abriendo facturas');
    }
    if (_matchAny(lower, ['ir a clientes', 'clientes', 'go to clients', 'clients'])) {
      return const AssistantIntent(intent: 'go_clients', responseText: 'Abriendo clientes');
    }
    if (_matchAny(lower, ['ir a reservas', 'reservas', 'bookings', 'citas'])) {
      return const AssistantIntent(intent: 'go_bookings', responseText: 'Abriendo reservas');
    }
    if (_matchAny(lower, ['ir a servicios', 'servicios', 'services'])) {
      return const AssistantIntent(intent: 'go_services', responseText: 'Abriendo servicios');
    }
    if (_matchAny(lower, ['ir a oficina', 'oficina', 'office', 'backoffice'])) {
      return const AssistantIntent(intent: 'go_office', responseText: 'Abriendo oficina');
    }
    if (_matchAny(lower, ['ir a chats', 'chats', 'mensajes', 'messages'])) {
      return const AssistantIntent(intent: 'go_chats', responseText: 'Abriendo chats');
    }
    if (_matchAny(lower, ['ir a perfil', 'perfil', 'profile'])) {
      return const AssistantIntent(intent: 'go_profile', responseText: 'Abriendo perfil');
    }
    if (_matchAny(lower, ['ir a inicio', 'inicio', 'home', 'buscar'])) {
      return const AssistantIntent(intent: 'go_home', responseText: 'Volviendo al inicio');
    }
    if (_matchAny(lower, ['notificaciones', 'notifications'])) {
      return const AssistantIntent(intent: 'go_notifications', responseText: 'Abriendo notificaciones');
    }
    if (_matchAny(lower, ['discover', 'explorar', 'descubrir'])) {
      return const AssistantIntent(intent: 'go_discover', responseText: 'Abriendo discover');
    }
    if (_matchAny(lower, ['ajustes', 'configuración', 'settings'])) {
      return const AssistantIntent(intent: 'go_settings', responseText: 'Abriendo ajustes');
    }

    return AssistantIntent(
      intent: 'general_question',
      responseText: 'Escuché: "$text". No estoy seguro de qué hacer con eso.',
    );
  }

  bool _matchAny(String input, List<String> keywords) {
    return keywords.any((k) => input.contains(k));
  }
}
