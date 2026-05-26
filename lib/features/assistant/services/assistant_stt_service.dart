import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

/// Unified speech-to-text service for native + web platforms.
class AssistantSttService {
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _initialized = false;
  bool _listening = false;

  bool get isListening => _listening;

  /// Initialize STT engine. Call once before first use.
  Future<bool> initialize() async {
    if (_initialized) return true;
    try {
      _initialized = await _speech.initialize(
        onError: (e) => debugPrint('STT error: ${e.errorMsg}'),
        debugLogging: false,
      );
      return _initialized;
    } catch (e) {
      debugPrint('STT init failed: $e');
      return false;
    }
  }

  /// Start listening. [onPartial] fires for interim text, [onFinal] for
  /// completed text. [onSoundLevel] receives the current input amplitude
  /// (typically -2..+10 dB on native; clamped 0..1 by the plugin on some
  /// platforms — callers should normalise as needed).
  Future<void> startListening({
    required String locale,
    required void Function(String text) onPartial,
    required void Function(String text) onFinal,
    void Function(String error)? onError,
    void Function(double level)? onSoundLevel,
  }) async {
    if (_listening) return;
    if (!_initialized) {
      final ok = await initialize();
      if (!ok) {
        onError?.call('Speech recognition not available');
        return;
      }
    }

    _listening = true;

    if (kIsWeb) {
      await _startWebListening(
        locale: locale,
        onPartial: onPartial,
        onFinal: onFinal,
        onError: onError,
        onSoundLevel: onSoundLevel,
      );
    } else {
      await _startNativeListening(
        locale: locale,
        onPartial: onPartial,
        onFinal: onFinal,
        onError: onError,
        onSoundLevel: onSoundLevel,
      );
    }
  }

  Future<void> _startNativeListening({
    required String locale,
    required void Function(String) onPartial,
    required void Function(String) onFinal,
    void Function(String)? onError,
    void Function(double level)? onSoundLevel,
  }) async {
    try {
      await _speech.listen(
        localeId: locale,
        listenMode: stt.ListenMode.dictation,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 4),
        cancelOnError: false,
        partialResults: true,
        onSoundLevelChange: onSoundLevel,
        onResult: (result) {
          if (result.finalResult) {
            _listening = false;
            onFinal(result.recognizedWords);
          } else {
            onPartial(result.recognizedWords);
          }
        },
      );
    } catch (e) {
      _listening = false;
      onError?.call(e.toString());
    }
  }

  Future<void> _startWebListening({
    required String locale,
    required void Function(String) onPartial,
    required void Function(String) onFinal,
    void Function(String)? onError,
    void Function(double level)? onSoundLevel,
  }) async {
    // Web uses the same speech_to_text plugin which wraps Web Speech API.
    // Web Speech API doesn't expose sound levels — onSoundLevel never fires.
    await _startNativeListening(
      locale: locale,
      onPartial: onPartial,
      onFinal: onFinal,
      onError: onError,
      onSoundLevel: onSoundLevel,
    );
  }

  /// Stop listening.
  Future<void> stopListening() async {
    if (!_listening) return;
    _listening = false;
    try {
      await _speech.stop();
    } catch (_) {}
  }

  void dispose() {
    stopListening();
  }
}
