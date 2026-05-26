import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../core/models/luci_model.dart';
import '../../../core/network/api_client.dart';

class LuciService {
  final ApiClient _api;
  LuciService(this._api);

  // ── Agent ──────────────────────────────────────────────────────────────── //

  Future<LuciAgent?> getAgent(int businessId) async {
    debugPrint('➡️ [LuciService] getAgent for businessId: $businessId');
    try {
      final res = await _api.get('/luci/agents/$businessId');
      debugPrint('⬅️ [LuciService] getAgent response: $res');
      if (res == null || res['success'] != true || res['data'] == null) {
        debugPrint('⚠️ [LuciService] getAgent: invalid response or not found');
        return null;
      }
      return LuciAgent.fromJson(res['data'] as Map<String, dynamic>);
    } catch (e) {
      debugPrint('❌ [LuciService] getAgent error: $e');
      return null;
    }
  }

  Future<LuciAgent?> createOrUpdateAgent(Map<String, dynamic> payload) async {
    debugPrint('➡️ [LuciService] createOrUpdateAgent payload: $payload');
    try {
      final res = await _api.post('/luci/agents', body: payload);
      debugPrint('⬅️ [LuciService] createOrUpdateAgent response: $res');
      if (res == null || res['success'] != true || res['data'] == null) return null;
      return LuciAgent.fromJson(res['data'] as Map<String, dynamic>);
    } catch (e) {
      debugPrint('❌ [LuciService] createOrUpdateAgent error: $e');
      return null;
    }
  }

  Future<LuciAgent?> updateAgent(int agentId, Map<String, dynamic> payload) async {
    debugPrint('➡️ [LuciService] updateAgent agentId: $agentId, payload: $payload');
    try {
      final res = await _api.put('/luci/agents/$agentId', body: payload);
      debugPrint('⬅️ [LuciService] updateAgent response: $res');
      if (res == null || res['success'] != true || res['data'] == null) return null;
      return LuciAgent.fromJson(res['data'] as Map<String, dynamic>);
    } catch (e) {
      debugPrint('❌ [LuciService] updateAgent error: $e');
      return null;
    }
  }

  Future<bool> syncToElevenLabs(int agentId) async {
    debugPrint('➡️ [LuciService] syncToElevenLabs for agentId: $agentId');
    try {
      final res = await _api.post('/luci/agents/$agentId/sync');
      debugPrint('⬅️ [LuciService] syncToElevenLabs response: $res');
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('❌ [LuciService] syncToElevenLabs error: $e');
      return false;
    }
  }

  // ── Voices ─────────────────────────────────────────────────────────────── //

  Future<List<LuciVoice>> getVoices() async {
    try {
      final res = await _api.get('/luci/voices');
      if (res == null || res['success'] != true) return [];
      final data = res['data'] as List<dynamic>? ?? [];
      return data.map((e) => LuciVoice.fromJson(e as Map<String, dynamic>)).toList();
    } catch (e) {
      debugPrint('LuciService.getVoices error: $e');
      return [];
    }
  }

  /// Returns the audio bytes for a voice preview.
  Future<String?> previewVoiceUrl(String voiceId) async {
    // We call the endpoint and get the signed URL for audio streaming.
    // Since the endpoint returns audio/mpeg directly, we build the full URL
    // and return it for audioplayers to play.
    try {
      final baseUrl = _api.baseUrl;
      return '$baseUrl/luci/voices/preview?voice_id=$voiceId';
    } catch (e) {
      return null;
    }
  }

  // ── Sessions ───────────────────────────────────────────────────────────── //

  Future<Map<String, dynamic>?> startSession({
    required int luciAgentId,
    required int businessId,
    int? clientId,
    String initiatedBy = 'business_test',
  }) async {
    final payload = {
      'luci_agent_id': luciAgentId,
      'business_id': businessId,
      if (clientId != null) 'client_id': clientId,
      'initiated_by': initiatedBy,
    };
    debugPrint('➡️ [LuciService] startSession payload: $payload');
    try {
      final res = await _api.post('/luci/sessions', body: payload);
      debugPrint('⬅️ [LuciService] startSession response: $res');
      if (res == null || res['success'] != true) return null;
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('❌ [LuciService] startSession error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> endSession({
    required int sessionId,
    required List<Map<String, dynamic>> transcript,
    required Map<String, dynamic> extractedData,
    required Map<String, dynamic> questionsStatus,
    required int durationSeconds,
    String? elevenlabsSessionId,
    bool createLead = false,
  }) async {
    final payload = {
      'session_id': sessionId,
      'transcript': transcript,
      'extracted_data': extractedData,
      'questions_status': questionsStatus,
      'duration_seconds': durationSeconds,
      if (elevenlabsSessionId != null) 'elevenlabs_session_id': elevenlabsSessionId,
      'create_lead': createLead,
    };
    debugPrint('➡️ [LuciService] endSession payload: $payload');
    try {
      final res = await _api.post('/luci/sessions/$sessionId/end', body: payload);
      debugPrint('⬅️ [LuciService] endSession response: $res');
      if (res == null || res['success'] != true) return null;
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('❌ [LuciService] endSession error: $e');
      return null;
    }
  }

  Future<List<LuciSession>> getBusinessSessions(int businessId, {int limit = 50}) async {
    try {
      final res = await _api.get('/luci/business/$businessId/sessions?limit=$limit');
      if (res == null || res['success'] != true) return [];
      final data = res['data'] as List<dynamic>? ?? [];
      return data.map((e) => LuciSession.fromJson(e as Map<String, dynamic>)).toList();
    } catch (e) {
      debugPrint('LuciService.getBusinessSessions error: $e');
      return [];
    }
  }

  Future<LuciSession?> getSession(int sessionId) async {
    try {
      final res = await _api.get('/luci/sessions/$sessionId');
      if (res == null || res['success'] != true || res['data'] == null) return null;
      return LuciSession.fromJson(res['data'] as Map<String, dynamic>);
    } catch (e) {
      debugPrint('LuciService.getSession error: $e');
      return null;
    }
  }

  // ── Knowledge Base ──────────────────────────────────────────────────────── //

  Future<Map<String, dynamic>?> uploadAgentKnowledge({
    required int agentId,
    required String filePath,
    required String fileName,
  }) async {
    debugPrint('➡️ [LuciService] uploadAgentKnowledge: $fileName');
    try {
      final file = await http.MultipartFile.fromPath('file', filePath, filename: fileName);
      final res = await _api.postForm(
        '/luci/agents/$agentId/knowledge',
        files: [file],
      );
      if (res == null || res['success'] != true) return null;
      return res['data'] as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('❌ [LuciService] uploadAgentKnowledge error: $e');
      return null;
    }
  }

  Future<bool> deleteAgentKnowledge(int agentId, String itemId) async {
    debugPrint('➡️ [LuciService] deleteAgentKnowledge: item $itemId');
    try {
      final res = await _api.delete('/luci/agents/$agentId/knowledge/$itemId');
      return res != null && res['success'] == true;
    } catch (e) {
      debugPrint('❌ [LuciService] deleteAgentKnowledge error: $e');
      return false;
    }
  }
}
