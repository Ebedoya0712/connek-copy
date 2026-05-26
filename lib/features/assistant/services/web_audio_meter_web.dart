import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Web-only implementation of [WebAudioMeter]. Uses Web Audio API's
/// AnalyserNode to compute RMS amplitude on every animation frame.
class WebAudioMeterImpl {
  web.MediaStream? _stream;
  web.AudioContext? _ctx;
  web.AnalyserNode? _analyser;
  Uint8List? _buffer;
  Timer? _ticker;
  void Function(double level)? _onLevel;

  Future<bool> start(
      {required void Function(double level) onLevel}) async {
    try {
      _onLevel = onLevel;
      final constraints = web.MediaStreamConstraints(audio: true.toJS);
      _stream = await web.window.navigator.mediaDevices
          .getUserMedia(constraints)
          .toDart;

      _ctx = web.AudioContext();
      final source = _ctx!.createMediaStreamSource(_stream!);

      final analyser = _ctx!.createAnalyser();
      analyser.fftSize = 512;
      analyser.smoothingTimeConstant = 0.4;
      _analyser = analyser;

      source.connect(analyser);

      final bufferLength = analyser.frequencyBinCount;
      _buffer = Uint8List(bufferLength);

      // Sample at ~30 fps. We use a Timer rather than requestAnimationFrame
      // because Flutter web tabs that lose focus would otherwise pause the
      // meter — for a voice assistant we'd rather keep sampling.
      _ticker = Timer.periodic(const Duration(milliseconds: 33), (_) {
        _sample();
      });

      return true;
    } catch (e) {
      debugPrint('WebAudioMeter start failed: $e');
      await stop();
      return false;
    }
  }

  void _sample() {
    final analyser = _analyser;
    final buffer = _buffer;
    final cb = _onLevel;
    if (analyser == null || buffer == null || cb == null) return;

    // Pull current time-domain samples (0..255, 128 = silence).
    analyser.getByteTimeDomainData(buffer.toJS);

    // Compute RMS of the centred signal.
    var sumSq = 0.0;
    for (var i = 0; i < buffer.length; i++) {
      final centred = (buffer[i] - 128) / 128.0; // -1..1
      sumSq += centred * centred;
    }
    final rms = (sumSq / buffer.length).clamp(0.0, 1.0);
    final amplitude = math_sqrt(rms);

    // Boost a bit so a normal speaking voice maps to ~0.4..0.8.
    final boosted = (amplitude * 3.5).clamp(0.0, 1.0);
    cb(boosted);
  }

  Future<void> stop() async {
    _ticker?.cancel();
    _ticker = null;
    try {
      _stream?.getTracks().toDart.forEach((t) => t.stop());
    } catch (_) {}
    _stream = null;
    try {
      await _ctx?.close().toDart;
    } catch (_) {}
    _ctx = null;
    _analyser = null;
    _buffer = null;
    _onLevel = null;
  }
}

double math_sqrt(double v) {
  // Avoid pulling dart:math in just for sqrt — Newton's method is plenty.
  if (v <= 0) return 0;
  var x = v;
  for (var i = 0; i < 6; i++) {
    x = 0.5 * (x + v / x);
  }
  return x;
}
