import 'package:flutter/services.dart';

class PcmPlayer {
  static const _channel = MethodChannel('connek/pcm_player');
  bool _open = false;

  bool get isOpen => _open;

  Future<void> openStream({int sampleRate = 16000}) async {
    try {
      await _channel.invokeMethod<void>('openStream', {'sampleRate': sampleRate});
      _open = true;
    } on PlatformException catch (e) {
      print('❌ [PcmPlayer] openStream PlatformException: ${e.message}');
      _open = false;
      rethrow;
    } on MissingPluginException catch (e) {
      print('❌ [PcmPlayer] openStream MissingPluginException: ${e.message}');
      _open = false;
      rethrow;
    }
  }

  Future<void> feed(Uint8List data) async {
    if (!_open) return;
    try {
      await _channel.invokeMethod<void>('feedPcm', data);
    } on PlatformException catch (e) {
      print('❌ [PcmPlayer] feedPcm failed: ${e.message}');
      rethrow;
    }
  }

  Future<void> flushQueue() async {
    if (!_open) return;
    try {
      await _channel.invokeMethod<void>('flushQueue');
    } on MissingPluginException {
      rethrow;
    } on PlatformException {
      rethrow;
    } catch (e) {
      rethrow;
    }
  }

  Future<void> closeStream() async {
    if (!_open) return;
    _open = false;
    try {
      await _channel.invokeMethod<void>('closeStream');
    } on PlatformException {
      rethrow;
    }
  }

  Future<bool> isBluetoothConnected() async {
    try {
      return await _channel.invokeMethod<bool>('isBluetoothConnected') ?? false;
    } on PlatformException {
      return false;
    }
  }
}
