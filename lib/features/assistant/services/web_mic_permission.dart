import 'package:flutter/foundation.dart';

import 'web_mic_permission_stub.dart'
    if (dart.library.js_interop) 'web_mic_permission_web.dart' as impl;

/// Requests browser microphone permission via getUserMedia. On non-web
/// platforms this is a no-op that returns true (callers should rely on
/// native permission flows there).
Future<bool> requestWebMicPermission() async {
  if (!kIsWeb) return true;
  return impl.requestMicPermission();
}
