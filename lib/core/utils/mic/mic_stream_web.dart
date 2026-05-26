import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('requestConnekMicPermission')
external JSPromise<JSBoolean> _requestConnekMicPermission();

@JS('startConnekMic')
external JSPromise _startConnekMic(int sampleRate);

@JS('stopConnekMic')
external void _stopConnekMic();

Future<void> stopMicStream() async {
  _stopConnekMic();
}

@JS('window.onConnekAudioData')
external set _onConnekAudioData(JSFunction callback);

StreamController<Uint8List>? _controller;

Future<bool> hasMicPermission() async {
  try {
    final result = await _requestConnekMicPermission().toDart;
    return result.toDart;
  } catch (e) {
    return false;
  }
}

Stream<Uint8List> getMicStream({int sampleRate = 16000}) {
  _controller?.close();
  _controller = StreamController<Uint8List>(
    onCancel: () {
      stopMicStream();
    },
  );

  _onConnekAudioData = ((JSUint8Array data) {
    if (_controller != null && !_controller!.isClosed) {
      _controller!.add(data.toDart);
    }
  }).toJS;

  _startConnekMic(sampleRate).toDart.then((value) {}).catchError((e) {
    _controller?.addError(Exception(e.toString()));
  });

  return _controller!.stream;
}
