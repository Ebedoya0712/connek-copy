import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/network/api_client.dart';
import 'package:http/http.dart' as http;

/// Real Greg AI Service connecting to backend messaging system
/// Uses /messages/send and polling to simulate streaming
class GregAIService {
  final ApiClient _apiService;
  SupabaseClient get _supabase => Supabase.instance.client;

  GregAIService(this._apiService);
  int? _cachedConversationId;

  /// Send a message to Greg (Real Bot) via messaging system
  /// Returns a stream of the response (fake streaming)
  Stream<String> sendMessageStream(
    String message,
    int senderId,
    int receiverId, {
    int? businessId,
    List<Map<String, String>>? conversationHistory,
  }) async* {
    try {
      debugPrint('🤖 Greg Real: Sending message via Messaging System...');
      debugPrint('Sender: $senderId, Receiver: $receiverId, Business: $businessId');

      // 1. Identify Conversation ID if not cached
      // Note: We use Supabase directly because Backend fallback logic might fail if ID is 0
      if (_cachedConversationId == null) {
        _cachedConversationId = await _getOrCreateConversation(
          senderId,
          receiverId,
        );
        debugPrint(
          '🆔 Greg Real: Resolved Initial Conversation ID: $_cachedConversationId',
        );
      }

      final sentTime = DateTime.now();

      // 2. Send Message with Valid ID
      final body = {
        'conversation_id':
            _cachedConversationId ??
            0, // Should be valid now, but 0 as fallback
        'sender': senderId,
        'receiver': receiverId,
        'content': message,
        'content_type': 'text',
        'is_test': false,
      };

      final response = await _apiService.post('/messages/send', body: body);

      // Check success
      if (response != null && response['success'] == true) {
        debugPrint('✅ Greg Real: Message delivered.');

        if (_cachedConversationId == null || _cachedConversationId == 0) {
          yield 'Error: No se pudo establecer la conversación con el servidor.';
          return;
        }

        // 3. Poll for Response
        // Poll for 30 seconds max
        final botResponse = await _pollForResponse(
          _cachedConversationId!,
          sentTime,
        );

        if (botResponse != null) {
          // 4. Fake Stream the response
          final words = botResponse.split(' ');
          String accumulated = '';
          for (int i = 0; i < words.length; i++) {
            accumulated += (i == 0 ? '' : ' ') + words[i];
            yield accumulated;
            final delay = words[i].length < 4
                ? 10
                : (words[i].length < 8 ? 20 : 30);
            await Future.delayed(Duration(milliseconds: delay));
          }
        } else {
          yield 'Greg está procesando tu solicitud... ';
        }
      } else {
        final error = response != null ? response['error'] : 'Unknown error';
        debugPrint('❌ Greg Real API Error: $error');
        yield 'Error al enviar mensaje al servidor: $error';
      }
    } catch (e) {
      debugPrint('❌ Greg Real Check Error: $e');
      yield 'Error de conexión: $e';
    }
  }

  /// Get OR Create Conversation directly via Supabase
  /// This bypasses potential backend Fallback bugs when conversation_id is 0
  Future<int?> _getOrCreateConversation(int senderId, int receiverId) async {
    try {
      // 1. Try to find existing conversation
      // If Self-Chat (Greg Assistant)
      if (senderId == receiverId) {
        final res = await _supabase
            .from('conversations')
            .select('id')
            .eq('client1', senderId)
            .eq('client2', senderId)
            .limit(1) // Ensure we only get one if duplicates exist
            .maybeSingle();

        if (res != null) {
          return res['id'] as int;
        }
      } else {
        // Generic logic (Future proof)
        // Check for (client1=s AND client2=r) OR (client1=r AND client2=s)
        final res = await _supabase
            .from('conversations')
            .select('id')
            .or(
              'and(client1.eq.$senderId,client2.eq.$receiverId),and(client1.eq.$receiverId,client2.eq.$senderId)',
            )
            .limit(1) // Ensure we only get one
            .maybeSingle();
        if (res != null) {
          return res['id'] as int;
        }
      }

      // 2. If not found, create it
      debugPrint(
        '🤖 Greg: Creating new conversation (Sender $senderId -> Receiver $receiverId)...',
      );
      final newConvo = await _supabase
          .from('conversations')
          .insert({
            'client1': senderId,
            'client2': receiverId,
            'bot_active': true, // Always active for Greg interactions
            'client1_business': false,
            'client2_business': false,
            'created_at': DateTime.now().toIso8601String(),
          })
          .select('id')
          .single();

      return newConvo['id'] as int;
    } catch (e) {
      debugPrint('❌ Greg: Error finding/creating conversation: $e');
      return null;
    }
  }

  /// Poll for a message from the bot after `sentTime`
  Future<String?> _pollForResponse(
    int conversationId,
    DateTime sentTime,
  ) async {
    for (int i = 0; i < 15; i++) {
      // Wait 2 seconds between polls
      await Future.delayed(const Duration(seconds: 2));

      try {
        final response = await _apiService.get(
          '/messages/conversation/$conversationId/messages',
        );
        if (response != null &&
            response['success'] == true &&
            response['data'] != null) {
          final messages = response['data'] as List;
          if (messages.isEmpty) continue;

          // Check last message
          final lastMsg = messages.last;

          // Check if it's from bot
          final isBot = lastMsg['sender_bot'] == true;
          final content = lastMsg['content'] as String;
          final timestampStr = lastMsg['created_at'] as String?;
          DateTime? msgTime;
          if (timestampStr != null) {
            msgTime = DateTime.tryParse(timestampStr);
          }

          // Conditions:
          // 1. Must be from Bot
          // 2. Must be newer than our sent time (approx, allowing for clock skew)
          if (isBot) {
            if (msgTime != null) {
              if (msgTime.isAfter(
                sentTime.subtract(const Duration(seconds: 5)),
              )) {
                return content;
              }
            } else {
              // If no timestamp, return it if it's bot (heuristic)
              return content;
            }
          }
        }
      } catch (e) {
        debugPrint('Polling error: $e');
      }
    }
    return null;
  }

  /// Transcribe audio (Stub)
  Future<String?> transcribeAudio(String audioPath, int businessId) async {
    try {
      debugPrint('🎤 Greg: Transcribing audio via backend...');

      if (kIsWeb) {
        debugPrint('⚠️ Audio transcription not supported on web builds');
        return null;
      }

      final file = File(audioPath);
      if (!await file.exists()) {
        debugPrint('⚠️ Audio file missing at path: $audioPath');
        return null;
      }

      final multipart = await http.MultipartFile.fromPath('file', audioPath);
      final response = await _apiService.postForm(
        '/api/v1/marketing/transcribe',
        fields: {'business_id': businessId},
        files: [multipart],
      );

      if (response is Map) {
        if (response['success'] == true) {
          final text = response['text'];
          if (text is String && text.trim().isNotEmpty) {
            return text.trim();
          }
        }
        debugPrint('❌ Greg transcription error: ${response['error'] ?? response}');
        return null;
      }

      debugPrint('❌ Unexpected transcription response: $response');
      return null;
    } catch (e) {
      debugPrint('❌ Greg transcription error: $e');
      return null;
    }
  }

  static Future<bool> checkUserHasAccess(int businessId) async {
    // Greg is available to any user with a valid business
    return businessId > 0;
  }

  /// Greg Profile (Real)
  static Map<String, dynamic> getGregProfile() {
    return {
      'id': -1,
      'name': 'Greg AI',
      'image': 'assets/images/Greg_Card_M.png',
      'is_business': true,
      'is_ai_bot': true,
      'description': '🤖 Tu Asistente de Negocio Personal',
      'subtitle': 'Gestión, Soporte y Operaciones',
      'capabilities': [
        '📅 Gestión de agenda',
        '💼 Operaciones de negocio',
        '🔧 Soporte técnico',
      ],
    };
  }

  /// Get suggested prompts for users
  static List<Map<String, dynamic>> getSuggestedPrompts() {
    return [
      {
        'text': '¿Cómo va mi negocio hoy?',
        'icon': 'trending_up',
        'category': 'business',
      },
      {
        'text': 'Ayuda con SOPORTE',
        'icon': 'support_agent',
        'category': 'support',
      },
    ];
  }

  /// Returns context-aware quick replies based on Greg's last assistant
  /// message. Heuristics over the message text decide which pill set fits.
  /// Empty list = no pills shown.
  static List<String> generateSuggestionsFor(String? lastAssistantMessage) {
    final text = (lastAssistantMessage ?? '').toLowerCase();
    if (text.trim().isEmpty) return const [];

    // Buyer / customer profile question.
    if (text.contains('tipo de comprador') ||
        text.contains('qué tipo de comprador') ||
        text.contains('perfil de comprador')) {
      return const [
        'Nuevo comprador',
        'Cambio de casa',
        'Inversionista',
        'Multi-rentas',
        'Refinanciamiento',
      ];
    }

    // Asking for contact info — phone + email.
    if ((text.contains('teléfono') || text.contains('telefono')) &&
        (text.contains('correo') || text.contains('email'))) {
      return const [
        'Compartir mis datos',
        'Solo correo',
        'Solo teléfono',
        'Prefiero no dar datos',
      ];
    }
    if (text.contains('teléfono') || text.contains('telefono')) {
      return const ['Compartir teléfono', 'Llámame mejor', 'No por ahora'];
    }
    if (text.contains('correo') || text.contains('email')) {
      return const ['Compartir correo', 'Sin correo', 'Más tarde'];
    }

    // Scheduling / dates.
    if (text.contains('cuándo') ||
        text.contains('fecha') ||
        text.contains('día') ||
        text.contains('horario') ||
        text.contains('disponibilidad')) {
      return const ['Hoy', 'Mañana', 'Esta semana', 'Próxima semana', 'Elegir fecha'];
    }
    if (text.contains('hora') || text.contains('horas')) {
      return const ['Mañana', 'Tarde', 'Noche', 'Cualquiera'];
    }

    // Budget / pricing.
    if (text.contains('presupuesto') ||
        text.contains('rango de precio') ||
        text.contains('cuánto') ||
        text.contains('precio')) {
      return const [
        'Menos de \$200K',
        '\$200K – \$500K',
        '\$500K – \$1M',
        'Más de \$1M',
        'Aún no lo sé',
      ];
    }

    // Location / area.
    if (text.contains('zona') ||
        text.contains('ubicación') ||
        text.contains('ciudad') ||
        text.contains('barrio')) {
      return const ['Cerca de mí', 'Centro', 'Norte', 'Sur', 'Otra zona'];
    }

    // Service / catalog.
    if (text.contains('servicio') || text.contains('producto') || text.contains('catálogo')) {
      return const ['Ver catálogo', 'Más detalles', 'Comparar opciones', 'Hablar con asesor'];
    }

    // Booking / reservation.
    if (text.contains('reserva') || text.contains('cita') || text.contains('agendar') || text.contains('booking')) {
      return const ['Reservar ahora', 'Ver disponibilidad', 'Cancelar', 'Reagendar'];
    }

    // Confirmation patterns.
    if (text.contains('¿confirmas') ||
        text.contains('¿está correcto') ||
        text.contains('¿es correcto') ||
        text.contains('¿estás de acuerdo') ||
        text.contains('confirmar') ||
        text.contains('correcto?')) {
      return const ['Sí, confirmo', 'Cambiar algo', 'Cancelar'];
    }

    // Generic question (ends with ? or contains interrogative).
    final hasQuestionMark = text.contains('?');
    final hasInterrogative = RegExp(
      r'\b(qué|cuál|cuáles|cómo|cuándo|dónde|por qué|quién|prefieres|gustaría|deseas)\b',
    ).hasMatch(text);

    if (hasQuestionMark || hasInterrogative) {
      return const [
        'Sí',
        'No',
        'Cuéntame más',
        'Hablar con humano',
      ];
    }

    // Fallback when Greg made a statement: gentle continuation.
    return const [
      'Cuéntame más',
      'Gracias',
      'Hablar con humano',
    ];
  }
}
