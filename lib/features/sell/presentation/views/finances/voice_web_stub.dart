/// Stub for non-web platforms — Web Speech API is not available.

bool get isWebSpeechAvailable => false;

void startWebSpeech({
  required String lang,
  required void Function(String text, bool isFinal) onResult,
  required void Function() onEnd,
  required void Function(String error) onError,
}) {
  onError('Web Speech API not available on this platform');
}

void stopWebSpeech() {}
