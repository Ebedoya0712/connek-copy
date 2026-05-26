import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../../../core/network/api_client.dart';

/// TTS service — ElevenLabs for premium voice, flutter_tts as fallback.
class AssistantTtsService {
  final ApiClient _api;
  final FlutterTts _localTts = FlutterTts();
  bool _speaking = false;
  bool _localInitialized = false;

  AssistantTtsService(this._api);

  bool get isSpeaking => _speaking;

  Future<void> _ensureLocalInit() async {
    if (_localInitialized) return;
    await _localTts.setLanguage('es-ES');
    await _localTts.setSpeechRate(0.52);
    await _localTts.setPitch(1.0);
    _localTts.setCompletionHandler(() => _speaking = false);
    _localInitialized = true;
  }

  /// Speak using ElevenLabs via backend proxy.
  /// Falls back to local TTS if ElevenLabs fails.
  Future<void> speak(String text, {bool preferElevenLabs = true}) async {
    if (text.isEmpty) return;
    _speaking = true;

    if (preferElevenLabs && !kIsWeb) {
      try {
        final bytes = await _api.getBytes(
          '/assistant/tts?text=${Uri.encodeComponent(text)}',
        );
        if (bytes != null && bytes.length > 100) {
          // TODO: pipe through PcmPlayer when available
          // For now fall through to local TTS
        }
      } catch (e) {
        debugPrint('ElevenLabs TTS failed, falling back: $e');
      }
    }

    // Local fallback
    await _speakLocal(text);
  }

  /// Quick local TTS for short confirmations.
  Future<void> speakLocal(String text) async {
    _speaking = true;
    await _speakLocal(text);
  }

  Future<void> _speakLocal(String text) async {
    await _ensureLocalInit();
    await _localTts.speak(text);
  }

  /// Stop any ongoing speech.
  Future<void> stop() async {
    _speaking = false;
    await _localTts.stop();
  }

  void dispose() {
    stop();
  }
}
