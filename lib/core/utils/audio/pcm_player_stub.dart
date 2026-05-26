import 'dart:typed_data';

class PcmPlayer {
  bool get isOpen => false;

  Future<void> openStream({int sampleRate = 16000}) async {
    throw UnsupportedError('PcmPlayer is not supported on this platform.');
  }

  Future<void> feed(Uint8List data) async {
    throw UnsupportedError('PcmPlayer is not supported on this platform.');
  }

  Future<void> flushQueue() async {
    throw UnsupportedError('PcmPlayer is not supported on this platform.');
  }

  Future<void> closeStream() async {
    throw UnsupportedError('PcmPlayer is not supported on this platform.');
  }

  Future<bool> isBluetoothConnected() async {
    return false;
  }
}
