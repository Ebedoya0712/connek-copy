import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Triggers the browser permission prompt by calling getUserMedia({audio: true}).
/// We immediately stop the returned stream — we only need the permission grant;
/// the actual recognition is handled by speech_to_text afterwards.
Future<bool> requestMicPermission() async {
  try {
    final constraints = web.MediaStreamConstraints(audio: true.toJS);
    final stream = await web.window.navigator.mediaDevices
        .getUserMedia(constraints)
        .toDart;
    // Stop tracks right away — we just wanted the permission.
    final tracks = stream.getTracks().toDart;
    for (final t in tracks) {
      t.stop();
    }
    return true;
  } catch (e) {
    debugPrint('Mic permission denied or unavailable: $e');
    return false;
  }
}
