import 'package:flutter/foundation.dart';

import 'web_audio_meter_stub.dart'
    if (dart.library.js_interop) 'web_audio_meter_web.dart' as impl;

/// Real-time microphone amplitude meter for the web. Returns a stream of
/// 0..1 RMS values. On non-web platforms it returns an empty stream — the
/// caller should fall back to the speech_to_text plugin's onSoundLevel.
class WebAudioMeter {
  final impl.WebAudioMeterImpl _impl = impl.WebAudioMeterImpl();

  bool get isSupported => kIsWeb;

  /// Start metering. Returns true if the audio stream was acquired.
  Future<bool> start({required void Function(double level) onLevel}) {
    if (!kIsWeb) return Future.value(false);
    return _impl.start(onLevel: onLevel);
  }

  Future<void> stop() async {
    if (!kIsWeb) return;
    await _impl.stop();
  }
}
