import 'dart:typed_data';

Stream<Uint8List> getMicStream({int sampleRate = 16000}) {
  throw UnsupportedError('Cannot get mic stream without dart:html or package:record');
}

Future<void> stopMicStream() async {
  throw UnsupportedError('Cannot stop mic stream without dart:html or package:record');
}

Future<bool> hasMicPermission() async {
  return false;
}
