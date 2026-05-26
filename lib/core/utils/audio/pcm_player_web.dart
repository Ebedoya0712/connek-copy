import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('openConnekPcm')
external JSPromise _openConnekPcm(int sampleRate);

@JS('feedConnekPcm')
external void _feedConnekPcm(JSUint8Array pcm16Data);

@JS('flushConnekPcm')
external void _flushConnekPcm();

@JS('closeConnekPcm')
external void _closeConnekPcm();

@JS('isConnekBluetoothConnected')
external JSPromise<JSBoolean> _isConnekBluetoothConnected();

class PcmPlayer {
  bool _open = false;

  bool get isOpen => _open;

  Future<void> openStream({int sampleRate = 16000}) async {
    try {
      await _openConnekPcm(sampleRate).toDart;
      _open = true;
    } catch (e) {
      print('❌ [PcmPlayer Web] openStream error: $e');
      _open = false;
      rethrow;
    }
  }

  Future<void> feed(Uint8List data) async {
    if (!_open) return;
    try {
      _feedConnekPcm(data.toJS);
    } catch (e) {
      print('❌ [PcmPlayer Web] feedPcm error: $e');
      rethrow;
    }
  }

  Future<void> flushQueue() async {
    if (!_open) return;
    try {
      _flushConnekPcm();
    } catch (e) {
      print('❌ [PcmPlayer Web] flushQueue error: $e');
      rethrow;
    }
  }

  Future<void> closeStream() async {
    if (!_open) return;
    _open = false;
    try {
      _closeConnekPcm();
    } catch (e) {
      print('❌ [PcmPlayer Web] closeStream error: $e');
      rethrow;
    }
  }

  Future<bool> isBluetoothConnected() async {
    try {
      final res = await _isConnekBluetoothConnected().toDart;
      return res.toDart;
    } catch (e) {
      return false;
    }
  }
}
