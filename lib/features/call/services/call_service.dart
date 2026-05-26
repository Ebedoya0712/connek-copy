import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/network/api_client.dart';

class CallService {
  final SupabaseClient _supabase;
  final ApiClient? _apiService;
  RealtimeChannel? _signalingChannel;
  RealtimeChannel? _userChannel;
  // Held so we can re-subscribe from scratch if the channel errors out mid-call.
  String? _connectedCallId;
  int _reconnectAttempts = 0;
  Timer? _reconnectTimer;
  bool _disposed = false;

  // Callbacks
  final Function(dynamic) onOffer;
  final Function(dynamic) onAnswer;
  final Function(dynamic) onIceCandidate;
  final Function(Map<String, dynamic>)? onIncomingCall;
  final Function(dynamic)? onReady;
  final VoidCallback? onHangUp;
  final Function(bool isVideo)? onModeChange;

  // Mesh (multi-party) callbacks. When set, signalling messages that carry a
  // `from` field are forwarded here and the `onOffer/onAnswer/...` callbacks
  // above are only used for legacy 1-on-1 flows.
  int? _myId;
  void Function(int peerId, Map<String, dynamic> data)? onMeshOffer;
  /// Fires on every peer when the presenter stops sharing their screen.
  /// Carries the presenter's `from` id so the receiver can clear that
  /// renderer specifically.
  void Function(int fromPeerId)? onScreenShareStopped;
  /// Fires on every peer when the presenter STARTS sharing their screen.
  /// The receiver uses it to nudge their renderer (null → re-bind) so
  /// Chromium-web actually flushes the previous frame and starts painting
  /// the screen track instead of holding the camera's last frame.
  void Function(int fromPeerId)? onScreenShareStarted;
  void Function(int peerId, Map<String, dynamic> data)? onMeshAnswer;
  void Function(int peerId, Map<String, dynamic> data)? onMeshIce;
  void Function(int peerId)? onPeerHello;
  void Function(int peerId)? onPeerLeave;
  /// Fires on the caller's side when the empresario taps "Luci" on the
  /// incoming-call screen instead of "Contestar". Payload carries
  /// `luci_agent_id` and `business_id` so the caller's app can pivot from
  /// the WebRTC call to a Luci voice session (the AI takes over as voicemail).
  void Function(Map<String, dynamic> data)? onLuciTakeover;

  /// Fires on every peer (except the sender) when somebody taps a
  /// reaction emoji on the call. The CallPage uses it to spawn a
  /// floating-emoji animation that drifts up from the bottom — same
  /// vibe as TikTok-style live-reactions. Sender is excluded inside
  /// the broadcast handler in `connect()` so we don't echo our own.
  void Function(String emoji, int? fromPeerId)? onReaction;

  CallService(
    this._supabase, {
    ApiClient? apiService,
    required this.onOffer,
    required this.onAnswer,
    required this.onIceCandidate,
    this.onIncomingCall,
    this.onReady,
    this.onHangUp,
    this.onModeChange,
  }) : _apiService = apiService;

  // 1. Listen for Incoming Calls on my private channel
  void listenToIncomingCalls(int myUserId) {
    if (_userChannel != null) return;

    _userChannel = _supabase.channel('user:$myUserId');
    _userChannel!
        .onBroadcast(
          event: 'incoming_call',
          callback: (payload) {
            if (onIncomingCall != null) {
              onIncomingCall!(payload);
            }
          },
        )
        .subscribe();
  }

  // 2. Start a Call (Notify Receiver first)
  Future<void> startCallNotification(
    int receiverId,
    Map<String, dynamic> callerProfile,
    String callId, {
    bool isVideo = true,
  }) async {
    // We broadcast to the RECEIVER'S channel
    final receiverChannel = _supabase.channel('user:$receiverId');

    // Wait for subscription to be established before sending
    final completer = Completer<void>();
    receiverChannel.subscribe((status, [error]) {
      if (status == RealtimeSubscribeStatus.subscribed &&
          !completer.isCompleted) {
        completer.complete();
      } else if (error != null && !completer.isCompleted) {
        completer.complete(); // Proceed even on error
      }
    });
    // Fallback timeout: proceed after 4s regardless
    await completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () {},
    );

    // Broadcast to Receiver
    await receiverChannel.sendBroadcastMessage(
      event: 'incoming_call',
      payload: {
        'call_id': callId,
        'caller': {
          ...callerProfile,
          'isVideo': isVideo, // Pass the video state
        },
      },
    );

    // 2b. Log Call in Database (Backend)
    try {
      if (_apiService != null) {
        final callIdInt = int.tryParse(callId);
        await _apiService.post(
          '/calls/start',
          body: {
            'id': callIdInt ?? callId, // Backend expects int; allow coercion
            'caller_id': callerProfile['id'],
            'receiver_id': receiverId,
            'caller_type': 'client', // Assuming client-client for now
            'receiver_type':
                'client', // Logic might need refinement for Business
            'is_video': isVideo,
          },
        );
      }
    } catch (e) {
      debugPrint('Error logging call to DB: $e');
    }

    await _supabase.removeChannel(receiverChannel);
  }

  // 3. Connect to Call Room (Signaling)
  Future<void> connect(String callId, {int? myId}) async {
    _myId = myId;
    _connectedCallId = callId;
    _reconnectAttempts = 0;
    _signalingChannel = _supabase.channel('call:$callId');

    bool isForMe(Map<String, dynamic> data) {
      final to = (data['to'] as num?)?.toInt();
      if (to == null) return true; // legacy 1-on-1, no routing
      return _myId != null && to == _myId;
    }

    int? peerFrom(Map<String, dynamic> data) =>
        (data['from'] as num?)?.toInt();

    _signalingChannel!
        .onBroadcast(
          event: 'offer',
          callback: (payload) {
            final data = Map<String, dynamic>.from(
              payload['payload'] ?? payload,
            );
            if (!isForMe(data)) return;
            final peer = peerFrom(data);
            if (peer != null && onMeshOffer != null) {
              onMeshOffer!(peer, data);
            } else {
              onOffer(data);
            }
          },
        )
        .onBroadcast(
          event: 'answer',
          callback: (payload) {
            final data = Map<String, dynamic>.from(
              payload['payload'] ?? payload,
            );
            if (!isForMe(data)) return;
            final peer = peerFrom(data);
            if (peer != null && onMeshAnswer != null) {
              onMeshAnswer!(peer, data);
            } else {
              onAnswer(data);
            }
          },
        )
        .onBroadcast(
          event: 'candidate',
          callback: (payload) {
            final data = Map<String, dynamic>.from(
              payload['payload'] ?? payload,
            );
            if (!isForMe(data)) return;
            final peer = peerFrom(data);
            if (peer != null && onMeshIce != null) {
              onMeshIce!(peer, data);
            } else {
              onIceCandidate(data);
            }
          },
        )
        .onBroadcast(
          event: 'hangup',
          callback: (_) {
            if (onHangUp != null) onHangUp!();
          },
        )
        .onBroadcast(
          event: 'mode_change',
          callback: (payload) {
            final data = payload['payload'] ?? payload;
            final isVideo = data['isVideo'] as bool? ?? false;
            onModeChange?.call(isVideo);
          },
        )
        .onBroadcast(
          event: 'ready',
          callback: (payload) {
            final data = payload['payload'] ?? payload;
            if (onReady != null) onReady!(data);
          },
        )
        .onBroadcast(
          event: 'hello',
          callback: (payload) {
            final data = Map<String, dynamic>.from(
              payload['payload'] ?? payload,
            );
            final from = peerFrom(data);
            if (from != null && from != _myId) onPeerHello?.call(from);
          },
        )
        .onBroadcast(
          event: 'leave',
          callback: (payload) {
            final data = Map<String, dynamic>.from(
              payload['payload'] ?? payload,
            );
            final from = peerFrom(data);
            if (from != null && from != _myId) onPeerLeave?.call(from);
          },
        )
        .onBroadcast(
          event: 'screen_share_stopped',
          callback: (payload) {
            final data = Map<String, dynamic>.from(
              payload['payload'] ?? payload,
            );
            final from = peerFrom(data);
            if (from != null && from != _myId) {
              onScreenShareStopped?.call(from);
            }
          },
        )
        .onBroadcast(
          event: 'screen_share_started',
          callback: (payload) {
            final data = Map<String, dynamic>.from(
              payload['payload'] ?? payload,
            );
            final from = peerFrom(data);
            if (from != null && from != _myId) {
              onScreenShareStarted?.call(from);
            }
          },
        )
        .onBroadcast(
          event: 'luci_takeover',
          callback: (payload) {
            final data = Map<String, dynamic>.from(
              payload['payload'] ?? payload,
            );
            debugPrint('📞 [Signaling] luci_takeover received: $data');
            onLuciTakeover?.call(data);
          },
        )
        .onBroadcast(
          event: 'reaction',
          callback: (payload) {
            final data = Map<String, dynamic>.from(
              payload['payload'] ?? payload,
            );
            final from = peerFrom(data);
            // Drop our own echoes — we already animated the emoji
            // locally the moment the user tapped it.
            if (from == _myId) return;
            final emoji = data['emoji']?.toString() ?? '';
            if (emoji.isEmpty) return;
            onReaction?.call(emoji, from);
          },
        );

    final completer = Completer<void>();
    _signalingChannel!.subscribe((status, [error]) {
      debugPrint('📡 [Signaling] call:$callId channel → $status${error != null ? ' error=$error' : ''}');
      if (status == RealtimeSubscribeStatus.subscribed) {
        _reconnectAttempts = 0; // Clear retry counter once we're up.
        if (!completer.isCompleted) completer.complete();
        return;
      }
      // Channel died mid-call — without the signaling channel the WebRTC
      // peers can't exchange offer/answer/ice and the call stays stuck in
      // "Conectando...". Try to rebuild it from scratch with backoff.
      if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut ||
          status == RealtimeSubscribeStatus.closed) {
        debugPrint('📡 [Signaling] Channel $status — scheduling reconnect');
        _scheduleReconnect();
      }
      if (error != null && !completer.isCompleted) {
        completer.complete(); // Proceed even on error to avoid blocking forever
      }
    });

    // Timeout fallback for unreliable networks
    return completer.future.timeout(const Duration(seconds: 4), onTimeout: () {});
  }

  /// Tear down the current signaling channel and re-subscribe with the same
  /// call id. Uses exponential backoff capped at ~8 s; gives up after 10
  /// attempts so we don't thrash a broken network forever but still give
  /// flaky connections a fair chance to recover.
  void _scheduleReconnect() {
    if (_disposed) return;
    if (_connectedCallId == null) return;
    if (_reconnectAttempts >= 10) {
      debugPrint('📡 [Signaling] Max reconnect attempts (10) reached — giving up');
      return;
    }
    _reconnectTimer?.cancel();
    // First 3 retries are fast (300, 600, 1200 ms) to handle transient drops;
    // subsequent ones back off up to ~8 s.
    final delay = Duration(
      milliseconds: 300 * (1 << _reconnectAttempts).clamp(1, 16),
    );
    _reconnectAttempts++;
    debugPrint(
      '📡 [Signaling] Reconnect attempt #$_reconnectAttempts '
      'in ${delay.inMilliseconds}ms for call $_connectedCallId',
    );
    _reconnectTimer = Timer(delay, () async {
      if (_disposed || _connectedCallId == null) return;
      try {
        final oldChannel = _signalingChannel;
        _signalingChannel = null;
        if (oldChannel != null) {
          try {
            await _supabase.removeChannel(oldChannel);
          } catch (_) {}
        }
        final myId = _myId;
        await connect(_connectedCallId!, myId: myId);
        debugPrint('📡 [Signaling] Reconnect #$_reconnectAttempts succeeded');
      } catch (e) {
        debugPrint('📡 [Signaling] Reconnect failed: $e');
        _scheduleReconnect();
      }
    });
  }

  void sendOffer(String callId, Map<String, dynamic> offer) {
    _signalingChannel?.sendBroadcastMessage(event: 'offer', payload: offer);
  }

  void sendAnswer(String callId, Map<String, dynamic> answer) {
    _signalingChannel?.sendBroadcastMessage(event: 'answer', payload: answer);
  }

  void sendIceCandidate(String callId, Map<String, dynamic> candidate) {
    _signalingChannel?.sendBroadcastMessage(
      event: 'candidate',
      payload: candidate,
    );
  }

  // ── Mesh helpers (multi-party routing) ────────────────────
  // Each payload carries `from` and `to` so peers can route messages.

  void sendMeshOffer(int peerId, Map<String, dynamic> offer) {
    debugPrint('📡 [Signaling] Sending mesh offer: from=$_myId to=$peerId sdp=${offer['sdp'] != null ? "OK" : "NULL"}');
    _signalingChannel?.sendBroadcastMessage(
      event: 'offer',
      payload: {...offer, 'from': _myId, 'to': peerId},
    );
  }

  void sendMeshAnswer(int peerId, Map<String, dynamic> answer) {
    _signalingChannel?.sendBroadcastMessage(
      event: 'answer',
      payload: {...answer, 'from': _myId, 'to': peerId},
    );
  }

  void sendMeshIce(int peerId, Map<String, dynamic> candidate) {
    _signalingChannel?.sendBroadcastMessage(
      event: 'candidate',
      payload: {...candidate, 'from': _myId, 'to': peerId},
    );
  }

  /// Announce ourselves to everyone already in the room.
  void sendHello() {
    _signalingChannel?.sendBroadcastMessage(
      event: 'hello',
      payload: {'from': _myId},
    );
  }

  void sendLeave() {
    _signalingChannel?.sendBroadcastMessage(
      event: 'leave',
      payload: {'from': _myId},
    );
  }

  void sendHangUp(String callId) {
    _signalingChannel?.sendBroadcastMessage(event: 'hangup', payload: {});
  }

  /// Cancel a still-ringing call on the receiver's side. The `incoming_call`
  /// broadcast is delivered on the receiver's personal channel
  /// (`user:{receiverId}`); the call's signaling channel (`call:{callId}`)
  /// only matters once they accept. So when the caller times out or hangs
  /// up before the callee picks up, this is the channel we have to push the
  /// hangup to — otherwise their `IncomingCallOverlay` keeps ringing
  /// forever even though we already gave up.
  Future<void> cancelIncomingCall(int receiverId) async {
    final ch = _supabase.channel('user:$receiverId');
    final completer = Completer<void>();
    ch.subscribe((status, [error]) {
      if (status == RealtimeSubscribeStatus.subscribed &&
          !completer.isCompleted) {
        completer.complete();
      } else if (error != null && !completer.isCompleted) {
        completer.complete();
      }
    });
    await completer.future.timeout(const Duration(seconds: 2),
        onTimeout: () {});
    try {
      await ch.sendBroadcastMessage(event: 'hangup', payload: {});
    } catch (e) {
      debugPrint('cancelIncomingCall send failed: $e');
    }
    // Tiny delay so the broadcast actually leaves the wire before we tear
    // the channel down — removing it too eagerly drops the message.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    try {
      await _supabase.removeChannel(ch);
    } catch (_) {}
  }

  /// Tell every peer I just stopped sharing my screen so they can reset
  /// their remote renderer (replaceTrack + renegotiation alone doesn't
  /// reliably unfreeze the last screen frame on Chromium-web).
  void sendScreenShareStopped() {
    _signalingChannel?.sendBroadcastMessage(
      event: 'screen_share_stopped',
      payload: {'from': _myId},
    );
  }

  /// Tell every peer I just STARTED sharing my screen. Same Chromium-web
  /// quirk as `sendScreenShareStopped`: replaceTrack swaps the source on
  /// the existing sender but the receiver's <video> element keeps painting
  /// the last camera frame until a keyframe lands, which can take seconds.
  /// This broadcast is the trigger to immediately null/re-bind the
  /// renderer so the new track shows up the moment its first frame
  /// arrives.
  void sendScreenShareStarted() {
    _signalingChannel?.sendBroadcastMessage(
      event: 'screen_share_started',
      payload: {'from': _myId},
    );
  }

  /// Broadcast a reaction emoji on the signaling channel so every
  /// peer can render the same floating animation. Lightweight payload
  /// (just the emoji + sender id) — the actual visual is rebuilt
  /// locally on each device.
  void sendReaction(String emoji) {
    _signalingChannel?.sendBroadcastMessage(
      event: 'reaction',
      payload: {'from': _myId, 'emoji': emoji},
    );
  }

  void sendModeChange(String callId, bool isVideo) {
    _signalingChannel?.sendBroadcastMessage(
      event: 'mode_change',
      payload: {'isVideo': isVideo},
    );
  }

  void sendReady(String callId) {
    _signalingChannel?.sendBroadcastMessage(event: 'ready', payload: {});
  }

  Future<void> endCallInBackend(String callId, {String status = 'ended'}) async {
    if (_apiService == null) return;
    final callIdInt = int.tryParse(callId);
    if (callIdInt == null) return;
    try {
      await _apiService.post(
        '/calls/end',
        body: {'call_id': callIdInt, 'status': status},
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Error ending call in backend: $e');
      }
    }
  }

  Future<String?> uploadRecording({
    required String callId,
    required Uint8List bytes,
    int durationSeconds = 0,
  }) async {
    try {
      final fileName = 'session_$callId.webm';
      final path = 'private/$fileName';

      await _supabase.storage.from('call-recordings').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'video/webm'),
          );

      final url = _supabase.storage.from('call-recordings').getPublicUrl(path);

      // Link to call_session in DB via backend
      if (_apiService != null) {
        await _apiService.post('/calls/record', body: {
          'call_id': callId,
          'recording_url': url,
          'duration_seconds': durationSeconds,
        });
      }

      return url;
    } catch (e) {
      debugPrint('❌ [CallService] Failed to upload recording: $e');
      return null;
    }
  }

  void hangUp(String callId, {String status = 'ended'}) {
    // Broadcast hangup before closing channel
    sendHangUp(callId);

    // Best-effort backend logging.
    endCallInBackend(callId, status: status);

    // Give it a split second to send
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_signalingChannel != null) {
        _supabase.removeChannel(_signalingChannel!);
        _signalingChannel = null;
      }
    });
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _connectedCallId = null;
    if (_userChannel != null) _supabase.removeChannel(_userChannel!);
    if (_signalingChannel != null) {
      _supabase.removeChannel(_signalingChannel!);
    }
  }
}
