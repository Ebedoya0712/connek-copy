import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/services/web_stub.dart'
    if (dart.library.html) 'dart:html' as html;

final ringtoneProvider = Provider<RingtoneService>((ref) {
  final service = RingtoneService();
  ref.onDispose(() => service.dispose());
  return service;
});

// Global state to prevent "Static Split" bugs 
final AudioPlayer _player = AudioPlayer();
bool _isPlaying = false;
int _currentSessionId = 0;
String? _activeCallId;
Future<void>? _playLock;
DateTime? _lastPlayTime;

class RingtoneService {
  Future<void> playIncoming(String callId) async {
    final now = DateTime.now();

    // 1. Atomic Cooldown: Prevent multiple triggers within 3 seconds
    if (_lastPlayTime != null && 
        now.difference(_lastPlayTime!).inMilliseconds < 3000) {
      debugPrint('🎵 [Ringtone] HARD COOLDOWN Active. Ignoring redundant trigger for $callId.');
      return;
    }
    
    // 2. Cross-Tab Mutex (Web-only)
    if (kIsWeb) {
      try {
        final storage = html.window.localStorage;
        final key = 'connek_active_call_ringtone';
        final val = storage[key];
        
        if (val == callId) {
            debugPrint('🎵 [Ringtone] Another tab is already handling CallID: $callId. Silence.');
            return;
        }
        
        storage[key] = callId;
        await Future.delayed(const Duration(milliseconds: 100)); // Increased buffer
        if (storage[key] != callId) {
            debugPrint('🎵 [Ringtone] Lost the claim to another tab for CallID: $callId. Silence.');
            return;
        }
      } catch (e) {
        debugPrint('⚠️ [Ringtone] LocalStorage error: $e');
      }
    }

    _lastPlayTime = now;

    // 3. Mutual exclusion + Deduplication
    if (_isPlaying && _activeCallId == callId) {
      debugPrint('🎵 [Ringtone] Already playing/starting for CallID: $callId. Discarding duplicate.');
      return;
    }

    if (_playLock != null) {
       debugPrint('🎵 [Ringtone] Concurrency busy. Waiting for previous lock...');
       // Wait for current action to finish instead of discarding
       await _playLock;
    }
    
    final completer = Completer<void>();
    _playLock = completer.future;

    try {
      final sessionId = ++_currentSessionId;
      _isPlaying = true;
      _activeCallId = callId;
      
      debugPrint('🎵 [Ringtone] Starting global play for CallID: $callId (Session $sessionId)');
      
      // FORCED HARDWARE RESET
      await _player.stop();
      // ignore: deprecated_member_use
      await _player.release(); 
      
      await Future.delayed(const Duration(milliseconds: 300)); // Give OS time to release resources

      if (_currentSessionId != sessionId) return;

      await _player.setVolume(1.0); 
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.play(AssetSource('sounds/ringtone.mp3'));
      
      debugPrint('✅ [Ringtone] Audio started successfully for Session $sessionId');
    } catch (e) {
      debugPrint('❌ [Ringtone] Global Play Error: $e');
      _isPlaying = false;
      _activeCallId = null;
    } finally {
      _playLock = null;
      completer.complete();
    }
  }

  /// Ringback for the CALLER — the "tuuu tuuu" you hear while waiting for
  /// the other person to pick up. Uses the same asset as the incoming ring
  /// but plays it slightly softer so it doesn't drown out the UI.
  Future<void> playOutgoing(String callId) async {
    if (_isPlaying && _activeCallId == callId) return;
    if (_playLock != null) {
      await _playLock;
    }
    final completer = Completer<void>();
    _playLock = completer.future;
    try {
      final sessionId = ++_currentSessionId;
      _isPlaying = true;
      _activeCallId = callId;
      debugPrint('🎵 [Ringtone] Outgoing ringback → $callId (Session $sessionId)');

      await _player.stop();
      // ignore: deprecated_member_use
      await _player.release();
      await Future.delayed(const Duration(milliseconds: 100));

      if (_currentSessionId != sessionId) return;

      await _player.setVolume(0.55);
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.play(AssetSource('sounds/ringtone.mp3'));
    } catch (e) {
      debugPrint('❌ [Ringtone] Outgoing play error: $e');
      _isPlaying = false;
      _activeCallId = null;
    } finally {
      _playLock = null;
      completer.complete();
    }
  }

  Future<void> stop() async {
    _currentSessionId++; 
    _isPlaying = false;
    _activeCallId = null;
    debugPrint('🎵 [Ringtone] Resetting global audio hardware...');
    
    try {
      await _player.setVolume(0.0);
      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.release);
      // ignore: deprecated_member_use
      await _player.release();
    } catch (e) {
      debugPrint('⚠️ [Ringtone] Stop error: $e');
    }
  }

  void dispose() {
    stop();
  }
}

