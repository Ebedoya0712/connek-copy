// ignore_for_file: avoid_web_libraries_in_flutter
/// Web Speech API implementation using dart:js_interop_unsafe
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

bool get isWebSpeechAvailable {
  try {
    return globalContext.has('SpeechRecognition') || globalContext.has('webkitSpeechRecognition');
  } catch (_) {
    return false;
  }
}

JSObject? _recognition;

void startWebSpeech({
  required String lang,
  required void Function(String text, bool isFinal) onResult,
  required void Function() onEnd,
  required void Function(String error) onError,
}) {
  try {
    stopWebSpeech();

    // Pick constructor
    JSFunction? ctor;
    if (globalContext.has('SpeechRecognition')) {
      ctor = globalContext['SpeechRecognition'] as JSFunction;
    } else if (globalContext.has('webkitSpeechRecognition')) {
      ctor = globalContext['webkitSpeechRecognition'] as JSFunction;
    }
    if (ctor == null) { onError('Not supported'); return; }

    final r = ctor.callAsConstructor<JSObject>();
    _recognition = r;

    r['lang'] = lang.toJS;
    r['continuous'] = true.toJS;
    r['interimResults'] = true.toJS;

    r['onresult'] = ((JSObject event) {
      try {
        final results = event['results'] as JSObject;
        final length = (results['length'] as JSNumber).toDartInt;
        final buf = StringBuffer();
        bool anyFinal = false;

        for (int i = 0; i < length; i++) {
          final result = results.callMethodVarArgs('item'.toJS, [i.toJS]) as JSObject;
          final isFin = (result['isFinal'] as JSBoolean).toDart;
          final altCount = (result['length'] as JSNumber).toDartInt;
          if (altCount > 0) {
            final alt = result.callMethodVarArgs('item'.toJS, [0.toJS]) as JSObject;
            buf.write((alt['transcript'] as JSString).toDart);
            if (isFin) anyFinal = true;
          }
        }

        final text = buf.toString();
        if (text.isNotEmpty) onResult(text, anyFinal);
      } catch (e) {
        onError('Result parse error: $e');
      }
    }).toJS;

    r['onerror'] = ((JSObject event) {
      try {
        final err = (event['error'] as JSString).toDart;
        if (err != 'no-speech' && err != 'aborted') onError(err);
      } catch (_) {}
    }).toJS;

    r['onend'] = ((JSObject _) { onEnd(); }).toJS;

    r.callMethodVarArgs('start'.toJS, []);
  } catch (e) {
    onError('Web Speech error: $e');
  }
}

void stopWebSpeech() {
  try {
    _recognition?.callMethodVarArgs('stop'.toJS, []);
  } catch (_) {}
  _recognition = null;
}
