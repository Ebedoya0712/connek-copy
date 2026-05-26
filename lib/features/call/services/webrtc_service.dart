import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Manages a single WebRTC peer connection for 1-on-1 calls.
///
/// Handles:
/// - Peer connection lifecycle (create, connect, close)
/// - Local/remote media streams and renderers
/// - SDP offer/answer exchange
/// - ICE candidate buffering (candidates that arrive before remote description)
/// - Media controls (mic, camera, speaker, switch camera)
class WebRTCService {
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  final List<RTCIceCandidate> _pendingCandidates = [];
  bool _isRemoteDescriptionSet = false;

  bool isVideoEnabled = false;
  bool isMicEnabled = true;
  bool isSpeakerOn = true;
  bool isFrontCamera = true;
  bool isConnected = false;

  // Callbacks
  final Function(RTCSessionDescription) onLocalDescription;
  final Function(RTCIceCandidate) onIceCandidate;
  final Function(MediaStream)? onRemoteStream;
  final Function(RTCPeerConnectionState)? onConnectionStateChange;
  final VoidCallback? onDisconnected;

  WebRTCService({
    required this.onLocalDescription,
    required this.onIceCandidate,
    this.onRemoteStream,
    this.onConnectionStateChange,
    this.onDisconnected,
  });

  static const Map<String, dynamic> _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
    ],
    'sdpSemantics': 'unified-plan',
  };

  /// Initialize renderers, peer connection, and local media.
  Future<void> initialize({required bool isVideo}) async {
    await localRenderer.initialize();
    await remoteRenderer.initialize();

    isVideoEnabled = isVideo;
    isSpeakerOn = isVideo; // Speaker on for video, earpiece for audio

    _peerConnection = await createPeerConnection(_iceServers);

    // ICE candidate handler
    _peerConnection!.onIceCandidate = (candidate) {
      debugPrint('📡 [WebRTC] Local ICE candidate generated');
      onIceCandidate(candidate);
    };

    // Remote track handler
    _peerConnection!.onTrack = (event) {
      debugPrint('📡 [WebRTC] Remote track received: ${event.track.kind}');
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
        remoteRenderer.srcObject = _remoteStream;
        onRemoteStream?.call(_remoteStream!);
      }
    };

    // Connection state handler
    _peerConnection!.onConnectionState = (state) {
      debugPrint('📡 [WebRTC] Connection state: $state');
      isConnected = state == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
      onConnectionStateChange?.call(state);

      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        debugPrint('📡 [WebRTC] Connection failed — attempting ICE restart');
        _attemptIceRestart();
      }
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        // Wait 10s before declaring dead
        Future.delayed(const Duration(seconds: 10), () {
          if (!isConnected) {
            debugPrint('📡 [WebRTC] Still disconnected after 10s — hanging up');
            onDisconnected?.call();
          }
        });
      }
    };

    // Get local media
    await _acquireLocalMedia(isVideo);

    // Set speaker mode
    if (!kIsWeb) {
      try {
        await Helper.setSpeakerphoneOn(isSpeakerOn);
      } catch (_) {}
    }
  }

  Future<void> _acquireLocalMedia(bool video) async {
    // Try with video first, fall back to audio-only if camera fails
    if (video) {
      try {
        _localStream = await navigator.mediaDevices.getUserMedia({
          'audio': true,
          'video': {'facingMode': 'user'},
        });
        debugPrint('📡 [WebRTC] Got audio + video stream');
      } catch (e) {
        debugPrint('📡 [WebRTC] Video failed ($e), falling back to audio-only');
        isVideoEnabled = false;
        _localStream = await navigator.mediaDevices.getUserMedia({
          'audio': true,
          'video': false,
        });
        debugPrint('📡 [WebRTC] Got audio-only stream');
      }
    } else {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': false,
      });
      debugPrint('📡 [WebRTC] Got audio-only stream');
    }

    localRenderer.srcObject = _localStream;

    // Add tracks to peer connection
    for (final track in _localStream!.getTracks()) {
      await _peerConnection!.addTrack(track, _localStream!);
    }
  }

  // ── SDP Exchange ──────────────────────────────────────────

  /// Caller creates and sends an offer.
  Future<void> createOffer() async {
    final offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);
    debugPrint('📡 [WebRTC] Offer created');
    onLocalDescription(offer);
  }

  /// Receiver handles incoming offer and sends back an answer.
  Future<void> handleRemoteOffer(RTCSessionDescription offer) async {
    await _peerConnection!.setRemoteDescription(offer);
    _isRemoteDescriptionSet = true;
    _flushPendingCandidates();

    final answer = await _peerConnection!.createAnswer();
    await _peerConnection!.setLocalDescription(answer);
    debugPrint('📡 [WebRTC] Answer created');
    onLocalDescription(answer);
  }

  /// Caller handles incoming answer.
  Future<void> handleRemoteAnswer(RTCSessionDescription answer) async {
    await _peerConnection!.setRemoteDescription(answer);
    _isRemoteDescriptionSet = true;
    _flushPendingCandidates();
    debugPrint('📡 [WebRTC] Remote answer set');
  }

  // ── ICE Candidates ────────────────────────────────────────

  Future<void> addIceCandidate(RTCIceCandidate candidate) async {
    if (_isRemoteDescriptionSet) {
      await _peerConnection!.addCandidate(candidate);
    } else {
      _pendingCandidates.add(candidate);
      debugPrint('📡 [WebRTC] Buffered ICE candidate (${_pendingCandidates.length} pending)');
    }
  }

  void _flushPendingCandidates() {
    for (final c in _pendingCandidates) {
      _peerConnection?.addCandidate(c);
    }
    if (_pendingCandidates.isNotEmpty) {
      debugPrint('📡 [WebRTC] Flushed ${_pendingCandidates.length} buffered ICE candidates');
    }
    _pendingCandidates.clear();
  }

  Future<void> _attemptIceRestart() async {
    try {
      final offer = await _peerConnection!.createOffer({'iceRestart': true});
      await _peerConnection!.setLocalDescription(offer);
      onLocalDescription(offer);
      debugPrint('📡 [WebRTC] ICE restart offer sent');
    } catch (e) {
      debugPrint('📡 [WebRTC] ICE restart failed: $e');
    }
  }

  // ── Media Controls ────────────────────────────────────────

  void toggleMic() {
    final audioTracks = _localStream?.getAudioTracks();
    if (audioTracks != null && audioTracks.isNotEmpty) {
      isMicEnabled = !isMicEnabled;
      audioTracks.first.enabled = isMicEnabled;
      debugPrint('📡 [WebRTC] Mic ${isMicEnabled ? "ON" : "OFF"}');
    }
  }

  Future<void> toggleCamera() async {
    final videoTracks = _localStream?.getVideoTracks();

    if (videoTracks != null && videoTracks.isNotEmpty) {
      // Has video track — toggle it
      isVideoEnabled = !isVideoEnabled;
      videoTracks.first.enabled = isVideoEnabled;
      debugPrint('📡 [WebRTC] Camera ${isVideoEnabled ? "ON" : "OFF"}');
    } else if (!isVideoEnabled) {
      // No video track — add one
      isVideoEnabled = true;
      try {
        final videoStream = await navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {'facingMode': isFrontCamera ? 'user' : 'environment'},
        });
        final videoTrack = videoStream.getVideoTracks().first;
        await _peerConnection!.addTrack(videoTrack, _localStream!);
        _localStream!.addTrack(videoTrack);
        localRenderer.srcObject = _localStream;
        debugPrint('📡 [WebRTC] Camera track added mid-call');
      } catch (e) {
        isVideoEnabled = false;
        debugPrint('📡 [WebRTC] Failed to add camera: $e');
      }
    }
  }

  Future<void> switchCamera() async {
    final videoTracks = _localStream?.getVideoTracks();
    if (videoTracks != null && videoTracks.isNotEmpty) {
      isFrontCamera = !isFrontCamera;
      if (!kIsWeb) {
        await Helper.switchCamera(videoTracks.first);
      } else {
        // Web: replace track with opposite facing mode
        final newStream = await navigator.mediaDevices.getUserMedia({
          'audio': false,
          'video': {'facingMode': isFrontCamera ? 'user' : 'environment'},
        });
        final newTrack = newStream.getVideoTracks().first;
        final senders = await _peerConnection!.getSenders();
        for (final sender in senders) {
          if (sender.track?.kind == 'video') {
            await sender.replaceTrack(newTrack);
            break;
          }
        }
        _localStream!.removeTrack(videoTracks.first);
        _localStream!.addTrack(newTrack);
        localRenderer.srcObject = _localStream;
      }
      debugPrint('📡 [WebRTC] Camera switched to ${isFrontCamera ? "front" : "back"}');
    }
  }

  void toggleSpeaker() {
    isSpeakerOn = !isSpeakerOn;
    if (!kIsWeb) {
      try {
        Helper.setSpeakerphoneOn(isSpeakerOn);
      } catch (_) {}
    }
    debugPrint('📡 [WebRTC] Speaker ${isSpeakerOn ? "ON" : "OFF"}');
  }

  bool isScreenSharing = false;
  MediaStreamTrack? _savedCameraTrack;
  // Standalone stream for screen-share so we don't mix the screen track with
  // the camera track inside `_localStream` — that mix was causing the local
  // renderer to display the wrong track (black frames) when toggling.
  MediaStream? _screenStream;

  /// Replace current video track with the user's screen. Restores the camera
  /// track (if any) when called again.
  Future<bool> toggleScreenShare() async {
    try {
      if (!isScreenSharing) {
        // Platform-specific capture constraints — see
        // WebRTCMeshService.toggleScreenShare for the full rationale.
        // Web needs hints to avoid Chrome defaulting to "this tab";
        // mobile uses MediaProjection (Android) / ReplayKit (iOS) which
        // already capture the entire screen and don't understand the
        // web-only constraint keys.
        final Map<String, dynamic> displayConstraints = kIsWeb
            ? {
                'video': {
                  'displaySurface': 'monitor',
                  'logicalSurface': true,
                  'cursor': 'always',
                },
                'audio': false,
                'selfBrowserSurface': 'exclude',
                'surfaceSwitching': 'include',
                'systemAudio': 'include',
              }
            : {
                'video': true,
                'audio': false,
              };
        final displayStream =
            await navigator.mediaDevices.getDisplayMedia(displayConstraints);
        final screenTrack = displayStream.getVideoTracks().first;

        // Swap the outgoing track on the peer connection so the remote sees
        // our screen instead of the camera. Save the camera track so we can
        // restore it on toggle-off.
        final senders = await _peerConnection!.getSenders();
        bool replaced = false;
        for (final sender in senders) {
          if (sender.track?.kind == 'video') {
            _savedCameraTrack = sender.track;
            await sender.replaceTrack(screenTrack);
            replaced = true;
            break;
          }
        }
        if (!replaced) {
          // No video sender existed yet (e.g. audio-only call upgraded
          // mid-flight) — add the screen track as a new sender.
          await _peerConnection!.addTrack(screenTrack, displayStream);
        }

        // Local preview: point the renderer at the dedicated display stream.
        // Reassigning to null first forces flutter_webrtc to flush its cached
        // frame and pick up the new track — without this nudge the preview
        // stays on the last camera frame (or goes black).
        _screenStream = displayStream;
        localRenderer.srcObject = null;
        localRenderer.srcObject = displayStream;

        // When the user clicks the browser/OS "Stop sharing" UI, fall back
        // to the camera automatically.
        screenTrack.onEnded = () {
          if (isScreenSharing) toggleScreenShare();
        };
        isScreenSharing = true;
        debugPrint('📡 [WebRTC] Screen share started');
        return true;
      } else {
        // Restore the camera on the outgoing sender first so the remote
        // doesn't see a frozen frame while we tear down the screen stream.
        if (_savedCameraTrack != null) {
          final senders = await _peerConnection!.getSenders();
          for (final sender in senders) {
            if (sender.track?.kind == 'video') {
              await sender.replaceTrack(_savedCameraTrack);
              break;
            }
          }
        }

        // Stop every track on the screen-share stream and drop the reference.
        for (final t in _screenStream?.getTracks() ?? const <MediaStreamTrack>[]) {
          try {
            t.stop();
          } catch (_) {}
        }
        _screenStream = null;
        _savedCameraTrack = null;

        // Force the renderer to re-bind to the camera stream.
        localRenderer.srcObject = null;
        localRenderer.srcObject = _localStream;

        isScreenSharing = false;
        debugPrint('📡 [WebRTC] Screen share stopped');
        return false;
      }
    } catch (e) {
      debugPrint('📡 [WebRTC] Screen share failed: $e');
      // Best-effort recovery: drop any partial screen stream and reset state
      // so the next toggle works.
      try {
        for (final t in _screenStream?.getTracks() ?? const <MediaStreamTrack>[]) {
          t.stop();
        }
      } catch (_) {}
      _screenStream = null;
      _savedCameraTrack = null;
      isScreenSharing = false;
      try {
        localRenderer.srcObject = null;
        localRenderer.srcObject = _localStream;
      } catch (_) {}
      return false;
    }
  }

  // ── Cleanup ───────────────────────────────────────────────

  Future<void> dispose() async {
    // Stop all local tracks
    _localStream?.getTracks().forEach((track) => track.stop());
    await _localStream?.dispose();
    _localStream = null;

    // Close peer connection
    await _peerConnection?.close();
    _peerConnection = null;

    // Dispose renderers
    localRenderer.srcObject = null;
    remoteRenderer.srcObject = null;
    await localRenderer.dispose();
    await remoteRenderer.dispose();

    _pendingCandidates.clear();
    _isRemoteDescriptionSet = false;
    isConnected = false;

    debugPrint('📡 [WebRTC] Disposed');
  }
}
