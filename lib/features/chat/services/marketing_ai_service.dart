import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../../../core/network/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service for Marketing Advisor AI Bot using backend API
/// Simulates ChatGPT-style streaming effect
class MarketingAIService {
  final ApiClient _apiService;

  MarketingAIService(this._apiService);

  /// Send a message to Marketing Advisor and get AI response with streaming effect
  /// Returns a stream of partial responses to simulate typing
  Stream<String> sendMessageStream(
    String message,
    int businessId, {
    List<Map<String, String>>? conversationHistory,
  }) async* {
    try {
      debugPrint('🤖 Marketing AI: Sending message to backend...');

      // Send request to backend
      final messages = [
        ...?conversationHistory,
        {'role': 'user', 'content': message},
      ];

      final response = await _apiService.post(
        '/api/v1/marketing/chat',
        body: {'business_id': businessId, 'messages': messages},
      );

      debugPrint('RAW RESPONSE: $response');

      if (response != null &&
          response is Map &&
          response.containsKey('response')) {
        final fullResponse = response['response'] as String;
        debugPrint('✅ Marketing AI: Response received from backend');

        // 1. Stream text response
        final words = fullResponse.split(' ');
        String accumulated = '';

        for (int i = 0; i < words.length; i++) {
          accumulated += (i == 0 ? '' : ' ') + words[i];
          yield accumulated;
          final wordLength = words[i].length;
          final delay = wordLength < 4 ? 10 : (wordLength < 8 ? 20 : 30);
          await Future.delayed(Duration(milliseconds: delay));
        }

        // 2. Handle Video Job
        if (response.containsKey('video_job') &&
            response['video_job'] != null) {
          final jobInfo = response['video_job'];
          final jobId = jobInfo['job_id'];

          yield '$accumulated\n\n🎥 Iniciando generación de video...';

          final videoUrl = await _pollVideoStatus(jobId.toString());

          if (videoUrl != null) {
            yield '$accumulated\n\n✨ ¡Video Listo!\n[[VIDEO_RESULT:$videoUrl]]';
          } else {
            yield '$accumulated\n\n❌ Error al generar el video o tiempo de espera agotado.';
          }
        }
      } else {
        final errorMsg = response is Map
            ? (response['error'] ?? response['message'] ?? 'Error desconocido')
            : 'Error al procesar la solicitud';

        debugPrint('❌ Marketing AI Error: $errorMsg');
        yield 'Lo siento, tuve un problema: $errorMsg';
      }
    } catch (e) {
      debugPrint('❌ Marketing AI Exception: $e');
      debugPrint('⚠️ Activando Modo Demo por fallo de API');

      if (message.toLowerCase().contains('video')) {
        yield "Modo Demo: Generando video de prueba...";
        await Future.delayed(const Duration(seconds: 2));
        yield "Modo Demo: Generando video de prueba...\n\nAquí tienes un ejemplo:\n[[VIDEO_RESULT:https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4]]";
      } else {
        yield "Modo Demo: No puedo conectar con el cerebro creativo en este momento. Intenta más tarde.";
      }
    }
  }

  Future<String?> _pollVideoStatus(String jobId) async {
    int attempts = 0;
    // Poll for up to 5 minutes (60 * 5s)
    final baseUrl = _apiService.baseUrl;

    while (attempts < 60) {
      await Future.delayed(const Duration(seconds: 5));
      try {
        final res = await _apiService.get('/api/v1/marketing/status/$jobId');
        if (res != null) {
          final status = res['status'];
          if (status == 'completed') {
            final relUrl = res['url'];
            if (relUrl.toString().startsWith('http')) {
              return relUrl;
            }
            return '$baseUrl$relUrl';
          } else if (status == 'failed') {
            return null;
          }
        }
      } catch (e) {
        debugPrint('Polling error: $e');
      }
      attempts++;
    }
    return null;
  }

  /// Send a message and get complete response (non-streaming)
  Future<String> sendMessage(
    String message,
    int businessId, {
    List<Map<String, String>>? conversationHistory,
  }) async {
    try {
      debugPrint('🤖 Marketing AI: Sending message to backend...');

      // Build messages array: history + new message
      final messages = [
        ...?conversationHistory,
        {'role': 'user', 'content': message},
      ];

      final response = await _apiService.post(
        '/api/v1/marketing/chat',
        body: {'business_id': businessId, 'messages': messages},
      );

      debugPrint('RAW RESPONSE: $response');

      // The backend returns {"response": "..."} directly
      if (response != null &&
          response is Map &&
          response.containsKey('response')) {
        final reply = response['response'] as String;
        debugPrint('✅ Marketing AI: Response received');
        return reply.trim();
      } else {
        final errorMsg = response is Map
            ? (response['error'] ?? response['message'] ?? 'Error desconocido')
            : 'Error al procesar la solicitud';

        debugPrint('❌ Marketing AI Error: $errorMsg');
        return 'Lo siento, tuve un problema: $errorMsg';
      }
    } catch (e) {
      debugPrint('❌ Marketing AI Exception: $e');
      return 'Lo siento, no pude conectarme en este momento. Verifica tu conexión a internet.';
    }
  }

  /// Transcribe audio file using backend
  Future<String?> transcribeAudio(String audioPath, int businessId) async {
    try {
      debugPrint('🎤 Marketing AI: Transcribing audio via backend...');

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
        debugPrint(
          '❌ Marketing transcription error: ${response['error'] ?? response}',
        );
        return null;
      }

      debugPrint('❌ Unexpected transcription response: $response');
      return null;
    } catch (e) {
      debugPrint('❌ Audio transcription error: $e');
      return null;
    }
  }

  /// Check if user has access to Marketing AI
  static Future<bool> checkUserHasAccess(int businessId) async {
    try {
      final res = await Supabase.instance.client
          .from('greg')
          .select('subscription_active')
          .eq('business_id', businessId)
          .maybeSingle();

      if (res == null) return false;
      return res['subscription_active'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Get Marketing Advisor's profile info for chat display
  static Map<String, dynamic> getMarketingProfile() {
    return {
      'id': -2, // Special ID for Marketing Bot
      'name': 'Tyrion',
      'image': 'assets/images/Greg_Card_M.png',
      'is_business': false,
      'is_ai_bot': true,
      'description': '🤖 Tu Asistente de Estrategia y Marketing',
      'subtitle': 'Potenciado por IA (Gemini) - Experto en Marketing',
      'capabilities': [
        '💬 Estrategias de mercado',
        '🎯 Ideas de contenido',
        '📊 Análisis de competencia',
        '✨ Copywriting',
        '📅 Planificación de campañas',
        '💡 Consejos de ventas',
      ],
    };
  }

  /// Get suggested prompts for users
  static List<Map<String, dynamic>> getSuggestedPrompts() {
    return [
      {
        'text': '¿Cómo puedo atraer más clientes?',
        'icon': 'campaign',
        'category': 'marketing',
      },
      {
        'text': 'Dame ideas para posts de Instagram',
        'icon': 'post_add',
        'category': 'content',
      },
      {
        'text': '¿Cómo mejorar mis ventas?',
        'icon': 'trending_up',
        'category': 'sales',
      },
      {
        'text': 'Escribe un email promocional',
        'icon': 'email',
        'category': 'copywriting',
      },
      {
        'text': 'Analiza mi competencia',
        'icon': 'analytics',
        'category': 'analysis',
      },
      {
        'text': 'Estrategias de retención',
        'icon': 'people',
        'category': 'retention',
      },
    ];
  }
}
