import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:flutter_sound/flutter_sound.dart';

// ── shared state ──────────────────────────────────────────────────────────────
StreamSubscription<Uint8List>? _micSub;
StreamController<Uint8List>? _controller;

// Android/Desktop: uses 'record' package
AudioRecorder? _recorder;

// iOS: uses flutter_sound (sets .playAndRecord session — allows simultaneous
//      speaker output while recording, which the 'record' package breaks on iOS)
FlutterSoundRecorder? _fsRecorder;

// ── helpers ───────────────────────────────────────────────────────────────────

bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;
bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

// ── public API ────────────────────────────────────────────────────────────────

Future<bool> hasMicPermission() async {
  if (_isIOS) {
    // flutter_sound opens the recorder (and requests permission) — throws if denied
    final r = _fsRecorder ?? (_fsRecorder = FlutterSoundRecorder());
    try {
      await r.openRecorder();
      return true;
    } catch (_) {
      return false;
    }
  }
  // Android + macOS + Windows + Linux
  final r = _recorder ?? (_recorder = AudioRecorder());
  return r.hasPermission();
}

Stream<Uint8List> getMicStream({int sampleRate = 16000}) {
  _micSub?.cancel();
  _micSub = null;
  _controller?.close();
  _controller = StreamController<Uint8List>(onCancel: stopMicStream);
  final ctrl = _controller!;

  _checkPermissionThenStart(sampleRate, ctrl);
  return ctrl.stream;
}

Future<void> _checkPermissionThenStart(
    int sampleRate, StreamController<Uint8List> ctrl) async {
  try {
    if (_isIOS) {
      await _startIos(sampleRate, ctrl);
    } else if (_isAndroid) {
      await _startAndroid(sampleRate, ctrl);
    } else {
      // macOS, Windows, Linux
      await _startDesktop(sampleRate, ctrl);
    }
  } catch (e) {
    debugPrint('❌ [MicStream] Unexpected error: $e');
    if (!ctrl.isClosed) {
      ctrl.addError(
        Exception(
          'No se pudo acceder al micrófono. Verifica los permisos e intenta de nuevo.',
        ),
      );
    }
  }
}

// ── iOS via flutter_sound ─────────────────────────────────────────────────────
// flutter_sound sets AVAudioSession to .playAndRecord automatically,
// allowing ElevenLabs speaker output and mic input simultaneously.

Future<void> _startIos(
    int sampleRate, StreamController<Uint8List> ctrl) async {
  try { await _fsRecorder?.closeRecorder(); } catch (_) {}
  _fsRecorder = FlutterSoundRecorder();

  await _fsRecorder!.openRecorder();
  debugPrint('🎙️ [MicStream] iOS flutter_sound recorder opened.');

  final streamCtrl = StreamController<Uint8List>();

  await _fsRecorder!.startRecorder(
    toStream: streamCtrl.sink,
    codec: Codec.pcm16,
    sampleRate: sampleRate,
    numChannels: 1,
  );
  debugPrint('🎙️ [MicStream] iOS recording started at ${sampleRate}Hz.');

  _micSub = streamCtrl.stream
      .listen(
    (chunk) {
      if (chunk.isNotEmpty && !ctrl.isClosed) ctrl.add(chunk);
    },
    onError: (e) {
      debugPrint('❌ [MicStream] iOS stream error: $e');
      if (!ctrl.isClosed) {
        ctrl.addError(
          Exception('No se pudo acceder al micrófono. Verifica los permisos e intenta de nuevo.'),
        );
      }
    },
    onDone: () {
      debugPrint('⚠️ [MicStream] iOS stream done.');
      if (!ctrl.isClosed) ctrl.close();
    },
  );
}

// ── Android via record package ────────────────────────────────────────────────
// Tries audio sources in priority order; recreates recorder on each failure.

Future<void> _startAndroid(
    int sampleRate, StreamController<Uint8List> ctrl) async {
  final sources = [
    AndroidAudioSource.voiceCommunication,
    AndroidAudioSource.defaultSource,
    AndroidAudioSource.mic,
  ];

  for (final source in sources) {
    if (ctrl.isClosed) return;
    try {
      _recorder?.dispose();
      _recorder = AudioRecorder();
      final stream = await _recorder!.startStream(RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
        androidConfig: AndroidRecordConfig(audioSource: source),
      ));
      debugPrint('🎙️ [MicStream] Android started with source: $source');
      _attachStream(stream, ctrl);
      return;
    } catch (e) {
      debugPrint('⚠️ [MicStream] $source failed: $e — trying next...');
    }
  }

  // Last resort: no androidConfig
  if (!ctrl.isClosed) {
    try {
      _recorder?.dispose();
      _recorder = AudioRecorder();
      final stream = await _recorder!.startStream(RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
      ));
      debugPrint('🎙️ [MicStream] Android started with OS-default config.');
      _attachStream(stream, ctrl);
      return;
    } catch (e) {
      debugPrint('❌ [MicStream] Android all sources failed: $e');
    }
  }

  if (!ctrl.isClosed) {
    ctrl.addError(
      Exception(
        'No se pudo acceder al micrófono. Verifica los permisos e intenta de nuevo.',
      ),
    );
  }
}

// ── Desktop (macOS / Windows / Linux) via record package ─────────────────────

Future<void> _startDesktop(
    int sampleRate, StreamController<Uint8List> ctrl) async {
  if (ctrl.isClosed) return;
  try {
    _recorder?.dispose();
    _recorder = AudioRecorder();

    final hasPerm = await _recorder!.hasPermission();
    if (!hasPerm) {
      if (!ctrl.isClosed) {
        ctrl.addError(Exception('Permiso de micrófono denegado.'));
      }
      return;
    }

    final stream = await _recorder!.startStream(RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: sampleRate,
      numChannels: 1,
    ));
    debugPrint('🎙️ [MicStream] Desktop recording started at ${sampleRate}Hz.');
    _attachStream(stream, ctrl);
  } catch (e) {
    debugPrint('❌ [MicStream] Desktop failed: $e');
    if (!ctrl.isClosed) {
      ctrl.addError(
        Exception(
          'No se pudo acceder al micrófono. Verifica los permisos e intenta de nuevo.',
        ),
      );
    }
  }
}

// ── shared stream attach ──────────────────────────────────────────────────────

void _attachStream(
    Stream<Uint8List> stream, StreamController<Uint8List> ctrl) {
  _micSub = stream.listen(
    (data) { if (!ctrl.isClosed) ctrl.add(data); },
    onError: (e) {
      debugPrint('❌ [MicStream] Stream error: $e');
      if (!ctrl.isClosed) {
        ctrl.addError(
          Exception(
            'No se pudo acceder al micrófono. Verifica los permisos e intenta de nuevo.',
          ),
        );
      }
    },
    onDone: () {
      debugPrint('⚠️ [MicStream] Stream done.');
      if (!ctrl.isClosed) ctrl.close();
    },
  );
}

// ── stop ──────────────────────────────────────────────────────────────────────

Future<void> stopMicStream() async {
  await _micSub?.cancel();
  _micSub = null;

  if (_isIOS) {
    try { await _fsRecorder?.stopRecorder(); } catch (_) {}
    try { await _fsRecorder?.closeRecorder(); } catch (_) {}
    _fsRecorder = null;
  } else {
    try { await _recorder?.stop(); } catch (_) {}
  }

  await _controller?.close();
  _controller = null;
}
