import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Mesh WebRTC: manages N peer connections sharing a single local stream.
/// Each remote participant keyed by their numeric client id.
class WebRTCMeshService {
  WebRTCMeshService({
    required this.myId,
    required this.onLocalOffer,
    required this.onLocalAnswer,
    required this.onLocalIce,
    required this.onRemoteStream,
    required this.onPeerRemoved,
  });

  final int myId;
  final void Function(int peerId, RTCSessionDescription desc) onLocalOffer;
  final void Function(int peerId, RTCSessionDescription desc) onLocalAnswer;
  final void Function(int peerId, RTCIceCandidate candidate) onLocalIce;
  final void Function(int peerId, MediaStream stream) onRemoteStream;
  final void Function(int peerId) onPeerRemoved;

  /// Optional hook fired once we've finished tearing down our screen share
  /// locally. The caller (ActiveCallNotifier) uses it to broadcast a
  /// `screen_share_started` signal so every remote peer can null/re-bind
  /// its renderer and pick up the new track immediately instead of waiting
  /// for the next keyframe.
  void Function()? onScreenShareStartedLocally;

  /// `screen_share_stopped` signal so every remote peer can clear its
  /// renderer — `replaceTrack` + renegotiation alone doesn't reliably
  /// unfreeze the last screen frame on Chromium-web.
  void Function()? onScreenShareStoppedLocally;

  /// Fired when `toggleCamera` fails to acquire a camera track (camera
  /// busy in another tab, permission denied, no device, etc). The UI
  /// uses this to surface a snackbar so the user understands why the
  /// toggle flipped back off.
  void Function(String reason)? onCameraError;

  /// Reset the remote renderer bound to [peerId] — used by the receiver
  /// when the presenter signals they stopped sharing. On Flutter web,
  /// reassigning `srcObject` with the same MediaStream reference is a
  /// no-op, so the old `<video>` element keeps the cached last frame.
  /// Fix: FULLY recreate the renderer — new HTMLVideoElement = no cache.
  Future<void> resetRemoteRenderer(int peerId) async {
    final old = _remoteRenderers[peerId];
    final s = _remoteStreams[peerId];
    if (old == null || s == null) return;

    // Check if the stream still has active video tracks. If not (audio-only
    // call returning from screen share), just clear the renderer entirely
    // so the UI falls back to the avatar / audio view.
    final videoTracks = s.getVideoTracks();
    final hasActiveVideo = videoTracks.isNotEmpty &&
        videoTracks.any((t) => t.enabled == true);

    // Brand-new renderer instance (new video element under the hood).
    final fresh = RTCVideoRenderer();
    await fresh.initialize();
    // Only assign the stream if there's still an active video track;
    // otherwise leave srcObject null so the renderer shows nothing.
    if (hasActiveVideo) {
      fresh.srcObject = s;
    }
    _remoteRenderers[peerId] = fresh;
    // Let the render loop pick up the new element before tearing down the
    // old one; disposing immediately can race with an in-flight paint.
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      try {
        old.srcObject = null;
        old.dispose();
      } catch (_) {}
    });
  }

  /// Completely clear the remote renderer for [peerId] so the UI falls back
  /// to the audio/avatar view. Used when the remote peer stops screen sharing
  /// in an audio-only call — there's no camera track to show, so we must
  /// remove the renderer entirely.
  void clearRemoteVideo(int peerId) {
    final r = _remoteRenderers.remove(peerId);
    _remoteStreams.remove(peerId);
    if (r != null) {
      try {
        r.srcObject = null;
        r.dispose();
      } catch (_) {}
    }
  }

  /// Force a renderer rebind for [peerId]. Used when the remote peer swaps
  /// their outgoing video source (e.g. starts screen-sharing). Chromium-web
  /// often holds the last frame of the previous track until a keyframe
  /// arrives — toggling srcObject through null nudges it to flush.
  void refreshRemoteRenderer(int peerId) {
    final r = _remoteRenderers[peerId];
    final s = _remoteStreams[peerId];
    if (r == null || s == null) return;
    try {
      r.srcObject = null;
    } catch (_) {}
    try {
      r.srcObject = s;
    } catch (_) {}
  }

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  MediaStream? _localStream;

  final Map<int, RTCPeerConnection> _peers = {};
  final Map<int, RTCVideoRenderer> _remoteRenderers = {};
  final Map<int, MediaStream> _remoteStreams = {};
  final Map<int, List<RTCIceCandidate>> _pendingIce = {};
  final Set<int> _remoteSet = {};
  // 15-second grace timers armed when a peer enters `disconnected`. If
  // they recover to `connected` we cancel; if not, the timer fires
  // `removePeer`. Without this a single ICE blip kicks healthy peers off.
  final Map<int, Timer> _disconnectGrace = {};

  // ICE-restart counter per peer. We attempt the restart up to 2 times
  // when the peer transitions to `Failed`, then give up and remove the
  // peer. Without this counter a flaky network would loop forever.
  // Cap absoluto: NO se resetea al recuperar (Connected) porque eso
  // permitía loops infinitos en redes con flaps cortos.
  final Map<int, int> _iceRestartAttempts = {};
  // Fallback timers de 8 s para cada ICE restart en vuelo. Sin canceler
  // estos cuando un nuevo intent arranca, los timers se apilaban y
  // disparaban removePeer múltiples veces en cadena.
  final Map<int, Timer> _iceRestartFallback = {};

  bool isMicEnabled = true;
  bool isVideoEnabled = false;
  bool isFrontCamera = true;
  bool isSpeakerOn = true;

  /// Push-to-talk: when true the mic stays muted unless [pttHold] is on.
  /// The toggle in the "Voz y video" sheet flips this; the call page
  /// then surfaces a press-and-hold button on the main view.
  bool pushToTalkEnabled = false;
  /// True while the user is currently HOLDING the PTT button. Combined
  /// with [pushToTalkEnabled] decides the actual track.enabled state.
  bool pttHold = false;
  /// Audio processing flags. Defaults match what
  /// `getUserMedia({audio: true})` does implicitly on most browsers /
  /// mobile platforms — exposing them lets users override per call.
  /// Changes only take effect on the next `applyAudioProcessing` call;
  /// the runtime renegotiation cost is high, so we only re-acquire the
  /// mic when the user closes the sheet.
  bool noiseSuppression = true;
  bool echoCancellation = true;
  bool autoGainControl = true;

  Map<int, RTCVideoRenderer> get remoteRenderers =>
      Map.unmodifiable(_remoteRenderers);
  List<int> get peerIds => _peers.keys.toList();

  /// Instantaneous audio level (0..1) for the inbound audio of [peerId],
  /// pulled from `RTCPeerConnection.getStats()`. Returns 0 when the peer
  /// isn't connected or the browser doesn't expose `audioLevel` yet.
  /// Used by the call grid to render a "speaking" pulse around the
  /// avatar, à la WhatsApp.
  Future<double> peerAudioLevel(int peerId) async {
    final pc = _peers[peerId];
    if (pc == null) return 0.0;
    try {
      final reports = await pc.getStats();
      for (final r in reports) {
        if (r.type != 'inbound-rtp') continue;
        final kind = r.values['kind'] ?? r.values['mediaType'];
        if (kind != 'audio') continue;
        final lvl = r.values['audioLevel'];
        if (lvl is num) return lvl.toDouble().clamp(0.0, 1.0);
      }
    } catch (_) {/* getStats races during teardown — ignore */}
    return 0.0;
  }

  // STUN alone fails when both peers sit behind symmetric NATs (home WiFi ↔
  // corporate office is the classic case). SDP/ICE completes but media
  // packets never traverse, so the call appears to connect but audio/video
  // is silent and the peer drops after a few seconds.
  //
  // Metered OpenRelay is a free public TURN we use as a fallback. TCP 443
  // is included so ICE still works from networks that block UDP entirely.
  // For production, replace with a private TURN (coturn on a $5 VPS or
  // Xirsys / Twilio / Metered paid tier) so you control rate limits.
  static const Map<String, dynamic> _iceServers = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
      {
        'urls': 'turn:openrelay.metered.ca:80',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:openrelay.metered.ca:443',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
      {
        'urls': 'turn:openrelay.metered.ca:443?transport=tcp',
        'username': 'openrelayproject',
        'credential': 'openrelayproject',
      },
    ],
    'sdpSemantics': 'unified-plan',
    'iceTransportPolicy': 'all',
  };

  /// Build the audio constraints honouring the current processing
  /// flags.
  ///
  /// flutter_webrtc Android (`MediaConstraintsUtils`) accepts ONLY
  /// the legacy WebRTC `{mandatory: {...}, optional: [...]}` shape;
  /// passing the W3C-flat keys (`{echoCancellation: true, ...}`)
  /// makes it log "mandatory constraints are not a map / optional
  /// constraints are not an array" and silently drop the flags —
  /// the user toggles in the Voz y video sheet stop having any
  /// effect. Web (Chromium) wants the W3C-flat shape; iOS accepts
  /// both. So we branch.
  Map<String, dynamic> _audioConstraints() {
    if (kIsWeb) {
      return {
        'echoCancellation': echoCancellation,
        'noiseSuppression': noiseSuppression,
        'autoGainControl': autoGainControl,
      };
    }
    // Android / iOS: legacy `googXxx` keys go inside `mandatory`.
    // The plugin maps each to the matching native flag.
    return {
      'mandatory': {
        'googEchoCancellation': echoCancellation,
        'googNoiseSuppression': noiseSuppression,
        'googAutoGainControl': autoGainControl,
        // Highpass smooths low-frequency rumble (fans, AC). Stays
        // tied to noise-suppression because both are about cleaning
        // up ambient sound; toggling them together avoids a state
        // where NS is off but the highpass kept low end.
        'googHighpassFilter': noiseSuppression,
      },
      'optional': const <Map<String, dynamic>>[],
    };
  }

  Future<void> initialize({required bool video}) async {
    await localRenderer.initialize();
    isVideoEnabled = video;
    isSpeakerOn = video;

    final constraints = <String, dynamic>{
      'audio': _audioConstraints(),
      'video': video ? {'facingMode': isFrontCamera ? 'user' : 'environment'} : false,
    };
    try {
      _localStream = await navigator.mediaDevices.getUserMedia(constraints);
    } catch (e) {
      // Audio-only fallback if video denied.
      debugPrint('[Mesh] video failed ($e), audio-only fallback');
      isVideoEnabled = false;
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': _audioConstraints(),
        'video': false,
      });
    }
    localRenderer.srcObject = _localStream;
    // Apply PTT initial state (probably off). track.enabled is a
    // cheap toggle, no renegotiation needed.
    _applyPttState();
  }

  /// Recomputes `track.enabled` from [isMicEnabled], [pushToTalkEnabled]
  /// and [pttHold]. Called whenever any of those flip.
  void _applyPttState() {
    final tracks = _localStream?.getAudioTracks() ?? const [];
    final shouldBeOn = pushToTalkEnabled
        ? (isMicEnabled && pttHold)
        : isMicEnabled;
    for (final t in tracks) {
      t.enabled = shouldBeOn;
    }
  }

  /// Toggle PTT mode on/off. Note: enabling PTT silences the mic
  /// immediately (until the user holds the PTT button); disabling it
  /// restores the mic to whatever [isMicEnabled] is.
  void setPushToTalk(bool enabled) {
    if (pushToTalkEnabled == enabled) return;
    pushToTalkEnabled = enabled;
    pttHold = false;
    _applyPttState();
  }

  /// Track the press-and-hold state of the PTT button. UI calls
  /// `setPttHold(true)` on pointer down and `false` on up.
  void setPttHold(bool holding) {
    if (pttHold == holding) return;
    pttHold = holding;
    _applyPttState();
  }

  /// Re-acquire the mic with the current processing flags. Called
  /// when the user closes the "Voz y video" sheet after toggling
  /// noiseSuppression / echoCancellation / autoGainControl. Replaces
  /// the audio track on every peer without tearing down video, so
  /// the call doesn't blink.
  Future<void> applyAudioProcessing() async {
    final stream = _localStream;
    if (stream == null) return;
    MediaStream? freshStream;
    try {
      freshStream = await navigator.mediaDevices.getUserMedia({
        'audio': _audioConstraints(),
        'video': false,
      });
    } catch (e) {
      debugPrint('[Mesh] applyAudioProcessing getUserMedia failed: $e');
      return;
    }
    final newAudio = freshStream.getAudioTracks().firstOrNull;
    if (newAudio == null) return;
    final oldAudios = stream.getAudioTracks();
    // Replace on every peer's audio sender.
    for (final entry in _peers.entries) {
      final senders = await entry.value.getSenders();
      for (final s in senders) {
        if (s.track?.kind == 'audio') {
          try {
            await s.replaceTrack(newAudio);
          } catch (e) {
            debugPrint('[Mesh] replaceTrack(audio) failed: $e');
          }
        }
      }
    }
    // Swap on the local stream too, then stop the old tracks so the
    // mic LED / Doze counter releases.
    for (final t in oldAudios) {
      try { t.stop(); } catch (_) {}
      stream.removeTrack(t);
    }
    stream.addTrack(newAudio);
    _applyPttState();
  }

  Future<RTCPeerConnection> _createPeer(int peerId) async {
    final pc = await createPeerConnection(_iceServers);

    final stream = _localStream;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        await pc.addTrack(track, stream);
      }
    }

    pc.onIceCandidate = (candidate) {
      onLocalIce(peerId, candidate);
    };

    pc.onTrack = (event) async {
      if (event.streams.isEmpty) return;
      final remote = event.streams.first;
      _remoteStreams[peerId] = remote;
      final r = _remoteRenderers[peerId] ?? RTCVideoRenderer();
      if (_remoteRenderers[peerId] == null) {
        await r.initialize();
        _remoteRenderers[peerId] = r;
      }
      r.srcObject = remote;

      // Caller-side autoplay-policy workaround for Chromium-web:
      // when WE initiated the call, by the time the remote stream
      // arrives the user-gesture window has already expired, so the
      // browser blocks audio playback on the underlying <video>
      // element. Force a re-bind + try unmute to overcome it.
      // ignore: unawaited_futures
      _unblockAutoplay(r, remote, peerId);

      // Listen for tracks being removed from the remote stream (e.g. when
      // the remote peer stops screen-sharing in an audio-only call and
      // removes the video sender). Without this the renderer keeps showing
      // the frozen last frame because there's no explicit signal.
      remote.onRemoveTrack = (track) {
        debugPrint('[Mesh] Remote track removed from peer $peerId: ${track.kind}');
        if (track.kind == 'video') {
          // If no video tracks remain, clear the renderer so the UI falls
          // back to the avatar/audio view.
          final remaining = remote.getVideoTracks();
          if (remaining.isEmpty) {
            final renderer = _remoteRenderers[peerId];
            if (renderer != null) {
              renderer.srcObject = null;
            }
          }
        }
      };

      onRemoteStream(peerId, remote);
    };

    pc.onConnectionState = (state) {
      debugPrint('[Mesh] peer $peerId connectionState=$state');
      // RTCPeerConnectionState transitions cheat-sheet:
      //   connected     → ICE alive, media flowing
      //   disconnected  → TRANSIENT — network blip / NAT rebind. Often
      //                   recovers within a few seconds. Do NOT tear
      //                   down the peer here, give it a grace window.
      //   failed        → ICE genuinely gave up. Unrecoverable.
      //   closed        → close() was called locally.
      //
      // Old code called removePeer() on `disconnected` too, which made
      // a healthy peer appear "disconnected" forever after every brief
      // network hiccup. Fix: only tear down on failed/closed; on
      // disconnected start a 15 s grace timer that gets cancelled if we
      // bounce back to connected, and only fires if the peer really
      // doesn't recover.
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        // Recovered or initial connect — cancel any pending teardown
        // y el fallback del ICE restart si llegamos a Connected antes
        // del 8 s deadline.
        //
        // NOTA IMPORTANTE: el contador _iceRestartAttempts NO se
        // resetea aquí. Antes lo hacíamos pensando "una red flaky
        // largo plazo no debería agotar el budget de un golpe",
        // pero exactamente eso causaba un loop: red flaky alterna
        // Connected→Failed→Connected→Failed cada pocos segundos,
        // el contador nunca llegaba al cap, y el ICE restart se
        // disparaba indefinidamente. Cada createOffer + setLocal
        // + ice gathering consume CPU y red — el teléfono se
        // sobrecalentaba y la app se trababa.
        //
        // Ahora el cap es absoluto por sesión de peer. Si los 2
        // intentos no recuperan, removePeer y el caller decide
        // si reintenta toda la llamada.
        _disconnectGrace.remove(peerId)?.cancel();
        _iceRestartFallback.remove(peerId)?.cancel();
        return;
      }
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        _disconnectGrace.remove(peerId)?.cancel();
        removePeer(peerId);
        return;
      }
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        // ICE genuinely gave up — try ONE ICE restart antes de matar
        // al peer. Cap absoluto de 2 intentos por sesión: el contador
        // no se resetea al volver a Connected (eso causaba un loop
        // infinito en redes flaky que sobrecalentaba el teléfono).
        _disconnectGrace.remove(peerId)?.cancel();
        final attempts = _iceRestartAttempts.putIfAbsent(peerId, () => 0)!;
        if (attempts < 2) {
          _iceRestartAttempts[peerId] = attempts + 1;
          debugPrint(
              '[Mesh] peer $peerId Failed — ICE restart #${attempts + 1}/2');
          // ignore: discarded_futures
          () async {
            try {
              final offer = await pc.createOffer({
                'offerToReceiveAudio': 1,
                'offerToReceiveVideo': 1,
                'iceRestart': true,
              });
              await pc.setLocalDescription(offer);
              onLocalOffer(peerId, offer);
            } catch (e) {
              debugPrint('[Mesh] ICE restart failed: $e — removing peer');
              removePeer(peerId);
            }
          }();
          // Fallback timer: si en 8 s no recuperó, removePeer. CANCELO
          // cualquier timer previo del mismo peer para que no se
          // acumulen — antes los timers se apilaban y disparaban
          // múltiples removePeer en cadena.
          _iceRestartFallback[peerId]?.cancel();
          _iceRestartFallback[peerId] = Timer(const Duration(seconds: 8), () {
            _iceRestartFallback.remove(peerId);
            final live = _peers[peerId];
            if (live != null &&
                live.connectionState !=
                    RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
              debugPrint('[Mesh] ICE restart no recuperó — removePeer $peerId');
              removePeer(peerId);
            }
          });
        } else {
          debugPrint(
              '[Mesh] peer $peerId Failed — cap de restarts agotado, removePeer');
          removePeer(peerId);
        }
        return;
      }
      if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        // Re-arm only if we don't already have a timer running for this
        // peer (avoids stacking on multiple disconnect → connected →
        // disconnected ripples).
        _disconnectGrace.putIfAbsent(peerId, () {
          return Timer(const Duration(seconds: 15), () {
            _disconnectGrace.remove(peerId);
            // If after 15 s we're still not back to `connected`, treat
            // it as gone. Re-read the live state before removing in
            // case the callback fires after a recovery this code
            // doesn't see directly.
            final live = _peers[peerId];
            final liveState = live?.connectionState;
            if (liveState !=
                RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
              debugPrint(
                  '[Mesh] peer $peerId still disconnected after grace — removing');
              removePeer(peerId);
            }
          });
        });
      }
    };
    pc.onIceConnectionState = (state) {
      debugPrint('[Mesh] peer $peerId iceConnectionState=$state');
    };
    pc.onIceGatheringState = (state) {
      debugPrint('[Mesh] peer $peerId iceGatheringState=$state');
    };

    _peers[peerId] = pc;
    _pendingIce[peerId] = [];
    return pc;
  }

  /// Start an outbound peer connection (we send the offer).
  Future<void> addPeerAsOfferer(int peerId) async {
    if (_peers.containsKey(peerId)) return;
    debugPrint('[Mesh] Creating peer connection for $peerId...');
    final pc = await _createPeer(peerId);
    final offer = await pc.createOffer({'offerToReceiveAudio': 1, 'offerToReceiveVideo': 1});
    await pc.setLocalDescription(offer);
    debugPrint('[Mesh] Offer created for $peerId, sdp=${offer.sdp != null ? "OK (${offer.sdp!.length} chars)" : "NULL"}');
    onLocalOffer(peerId, offer);
  }

  /// Handle an incoming offer from `peerId`. Creates the PC if needed and replies with answer.
  Future<void> handleRemoteOffer(
    int peerId,
    RTCSessionDescription desc,
  ) async {
    final pc = _peers[peerId] ?? await _createPeer(peerId);
    await pc.setRemoteDescription(desc);
    _remoteSet.add(peerId);
    await _flushIce(peerId);
    final answer = await pc.createAnswer();
    await pc.setLocalDescription(answer);
    onLocalAnswer(peerId, answer);
  }

  Future<void> handleRemoteAnswer(
    int peerId,
    RTCSessionDescription desc,
  ) async {
    final pc = _peers[peerId];
    if (pc == null) return;
    await pc.setRemoteDescription(desc);
    _remoteSet.add(peerId);
    await _flushIce(peerId);
  }

  Future<void> handleRemoteIce(int peerId, RTCIceCandidate candidate) async {
    final pc = _peers[peerId];
    if (pc == null) {
      (_pendingIce[peerId] ??= []).add(candidate);
      return;
    }
    if (!_remoteSet.contains(peerId)) {
      (_pendingIce[peerId] ??= []).add(candidate);
      return;
    }
    await pc.addCandidate(candidate);
  }

  Future<void> _flushIce(int peerId) async {
    final pending = _pendingIce[peerId];
    final pc = _peers[peerId];
    if (pending == null || pc == null) return;
    for (final c in pending) {
      try {
        await pc.addCandidate(c);
      } catch (_) {}
    }
    pending.clear();
  }

  Future<void> removePeer(int peerId) async {
    _disconnectGrace.remove(peerId)?.cancel();
    _iceRestartFallback.remove(peerId)?.cancel();
    _iceRestartAttempts.remove(peerId);
    final pc = _peers.remove(peerId);
    if (pc != null) {
      try {
        await pc.close();
      } catch (_) {}
    }
    final r = _remoteRenderers.remove(peerId);
    try {
      r?.srcObject = null;
      await r?.dispose();
    } catch (_) {}
    _remoteStreams.remove(peerId);
    _pendingIce.remove(peerId);
    _remoteSet.remove(peerId);
    onPeerRemoved(peerId);
  }

  // ── Media controls ─────────────────────────────────────────

  void toggleMic() {
    final tracks = _localStream?.getAudioTracks() ?? const [];
    if (tracks.isEmpty) return;
    isMicEnabled = !isMicEnabled;
    // PTT mode keeps the track silenced unless the button is held;
    // honour that even on manual toggle.
    final shouldBeOn = pushToTalkEnabled
        ? (isMicEnabled && pttHold)
        : isMicEnabled;
    for (final t in tracks) {
      t.enabled = shouldBeOn;
    }
  }

  Future<void> toggleCamera() async {
    final tracks = _localStream?.getVideoTracks() ?? const [];
    if (tracks.isNotEmpty) {
      isVideoEnabled = !isVideoEnabled;
      for (final t in tracks) {
        t.enabled = isVideoEnabled;
      }
      return;
    }
    if (isVideoEnabled) return;

    isVideoEnabled = true;
    try {
      final s = await navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {'facingMode': isFrontCamera ? 'user' : 'environment'},
      });
      final track = s.getVideoTracks().first;
      _localStream?.addTrack(track);
      // Re-assign srcObject so the local renderer refreshes with the new track.
      localRenderer.srcObject = null;
      localRenderer.srcObject = _localStream;

      final peerIds = _peers.keys.toList();
      for (final peerId in peerIds) {
        final pc = _peers[peerId];
        if (pc == null) continue;
        await pc.addTrack(track, _localStream!);
        // Renegotiate: remote side needs a new offer to receive the track.
        await _renegotiateWith(peerId);
      }
    } catch (e) {
      isVideoEnabled = false;
      debugPrint('[Mesh] enable camera failed: $e');
      // Fire the optional error hook so the UI can show the user a
      // clear message ("camera in use by another tab", "permission
      // denied", …). Without this the toggle flickers ON-then-OFF
      // silently and the user has no idea why.
      onCameraError?.call(_describeMediaError(e));
      // Re-throw so callers (active_call_provider.toggleCamera) can
      // surface the failure to the call page.
      rethrow;
    }
  }

  /// Friendly Spanish message for the most common `getUserMedia`
  /// failures so the snackbar in CallPage is actionable.
  String _describeMediaError(Object e) {
    final s = e.toString();
    if (s.contains('NotReadableError') ||
        s.contains('Could not start') ||
        s.contains('TrackStartError')) {
      return 'La cámara está en uso por otra pestaña o aplicación. '
          'Ciérrala e intenta de nuevo.';
    }
    if (s.contains('NotAllowedError') || s.contains('Permission denied')) {
      return 'Permiso de cámara denegado. Habilítalo en la configuración '
          'del navegador / sistema.';
    }
    if (s.contains('NotFoundError') ||
        s.contains('DevicesNotFoundError')) {
      return 'No se encontró ninguna cámara conectada.';
    }
    if (s.contains('OverconstrainedError')) {
      return 'La cámara no soporta los parámetros pedidos.';
    }
    return 'No se pudo activar la cámara: $s';
  }

  /// Creates a new offer for [peerId] and pushes it out via [onLocalOffer].
  /// Used after adding/removing tracks on an already-connected PC so the
  /// remote side renegotiates and starts receiving the new media.
  Future<void> _renegotiateWith(int peerId) async {
    final pc = _peers[peerId];
    if (pc == null) return;
    try {
      final offer = await pc.createOffer({
        'offerToReceiveAudio': 1,
        'offerToReceiveVideo': 1,
      });
      await pc.setLocalDescription(offer);
      debugPrint('[Mesh] Renegotiation offer → peer $peerId');
      onLocalOffer(peerId, offer);
    } catch (e) {
      debugPrint('[Mesh] renegotiate($peerId) failed: $e');
    }
  }

  Future<void> switchCamera() async {
    final tracks = _localStream?.getVideoTracks() ?? const [];
    if (tracks.isEmpty) return;
    isFrontCamera = !isFrontCamera;
    if (!kIsWeb) {
      await Helper.switchCamera(tracks.first);
      return;
    }
    // Web: replace track.
    final s = await navigator.mediaDevices.getUserMedia({
      'audio': false,
      'video': {'facingMode': isFrontCamera ? 'user' : 'environment'},
    });
    final newTrack = s.getVideoTracks().first;
    for (final pc in _peers.values) {
      final senders = await pc.getSenders();
      for (final sender in senders) {
        if (sender.track?.kind == 'video') {
          await sender.replaceTrack(newTrack);
          break;
        }
      }
    }
    for (final t in tracks) {
      _localStream?.removeTrack(t);
    }
    _localStream?.addTrack(newTrack);
    localRenderer.srcObject = _localStream;
  }

  void toggleSpeaker() {
    isSpeakerOn = !isSpeakerOn;
    if (!kIsWeb) {
      try {
        Helper.setSpeakerphoneOn(isSpeakerOn);
      } catch (_) {}
    }
  }

  bool isScreenSharing = false;
  final Map<int, MediaStreamTrack> _savedCameraTrackByPeer = {};

  /// Share screen with all peers. Works in both video and audio-only calls.
  Future<bool> toggleScreenShare() async {
    try {
      if (!isScreenSharing) {
        // Capture constraints differ by platform:
        //   - Web (Chrome): need explicit hints so the picker defaults to
        //     "Entire screen" instead of "This tab" (which only captures
        //     the app). Chrome 107+ honours `selfBrowserSurface:exclude`
        //     to hide the tab option entirely so the user can't pick it
        //     by accident.
        //   - Mobile (Android/iOS): MediaProjection (Android) and
        //     ReplayKit (iOS) capture the whole screen by definition —
        //     no picker, no constraints needed. Passing the web-only
        //     hints here can confuse the native plugin and end up
        //     restricting the capture to the foreground app, which is
        //     exactly the bug the user reported.
        // Capture constraints differ by platform:
        //   * Web (Chromium): the W3C-flat shape with `min/max/ideal`
        //     subkeys is honoured. Hints get the picker to default to
        //     "Entire screen" instead of "This tab".
        //   * Mobile (Android MediaProjection / iOS ReplayKit): the
        //     native plugin only understands `'video': true` here —
        //     passing the legacy `mandatory/optional` block crashed
        //     the app on Android the moment the user tapped Compartir
        //     pantalla (NullPointerException inside MediaConstraints
        //     when keys like `maxHeight` are unrecognised). Bitrate /
        //     framerate caps are applied below via setParameters
        //     instead, which IS supported on both Android and iOS.
        final Map<String, dynamic> displayConstraints = kIsWeb
            ? {
                'video': {
                  'displaySurface': 'monitor',
                  'logicalSurface': true,
                  'cursor': 'always',
                  'width': {'max': 1280},
                  'height': {'max': 720},
                  'frameRate': {'max': 15},
                },
                'audio': false,
                'selfBrowserSurface': 'exclude',
                'surfaceSwitching': 'include',
                'systemAudio': 'include',
              }
            : <String, dynamic>{
                'video': true,
                'audio': false,
              };
        final stream =
            await navigator.mediaDevices.getDisplayMedia(displayConstraints);
        final screenTrack = stream.getVideoTracks().first;
        // applyConstraints on a screen-capture track is web-only.
        // Android/iOS native plugins throw UnsupportedOperationException
        // and the throw escapes the try because flutter_webrtc bridges
        // it through the platform channel as a fatal — that's what
        // was crashing the app the moment screen-share started.
        if (kIsWeb) {
          try {
            await screenTrack.applyConstraints({
              'width': 1280,
              'height': 720,
              'frameRate': 15,
            });
          } catch (_) {}
        }

        for (final entry in _peers.entries) {
          final senders = await entry.value.getSenders();
          bool replaced = false;
          for (final s in senders) {
            if (s.track?.kind == 'video') {
              _savedCameraTrackByPeer[entry.key] = s.track!;
              await s.replaceTrack(screenTrack);
              replaced = true;
              // Encoder-side bitrate cap. The receiver was getting
              // distorted/torn frames during screen-share because the
              // sender tried to push 4–6 Mbps through a residential
              // uplink. 1.5 Mbps is plenty for 720p15 of mostly-static
              // screen content and keeps the channel from queuing up
              // packets that arrive too late to decode.
              //
              // Cap is web-only: on Android the native plugin's
              // setParameters can throw if the encoder doesn't support
              // dynamic reconfig, and the throw escapes the catch via
              // the platform channel — that's what was crashing the
              // app on screen-share start. The capture plugin already
              // limits resolution to ~1280×720 by default on mobile,
              // so the bitrate stays within reason without our hint.
              if (kIsWeb) {
                try {
                  final params = s.parameters;
                  final encs = params.encodings ?? [];
                  if (encs.isNotEmpty) {
                    for (final enc in encs) {
                      enc.maxBitrate = 1500 * 1000;
                      enc.maxFramerate = 15;
                    }
                    await s.setParameters(params);
                  }
                } catch (e) {
                  debugPrint('[Mesh] setParameters (screen) failed: $e');
                }
              }
              break;
            }
          }
          // Audio-only call (or anyone without a video sender): add the
          // screen track as a new sender. The renegotiate loop below
          // delivers the SDP update so the remote peer starts receiving.
          if (!replaced) {
            await entry.value.addTrack(screenTrack, _localStream!);
          }
        }
        _localStream?.addTrack(screenTrack);
        localRenderer.srcObject = null;
        localRenderer.srcObject = _localStream;

        // Renegotiate EVERY peer (not just those that needed addTrack).
        // replaceTrack alone keeps the same RTP sender, which means
        // Chromium-web doesn't always emit a fresh keyframe — receivers
        // may stay stuck on the last camera frame for several seconds.
        // A fresh offer/answer pair forces a clean SDP cycle and prompts
        // the encoder to produce a keyframe so the screen actually shows
        // up on the other end.
        for (final peerId in _peers.keys.toList()) {
          try {
            await _renegotiateWith(peerId);
          } catch (e) {
            debugPrint('[Mesh] renegotiate after start-share failed: $e');
          }
        }

        screenTrack.onEnded = () {
          if (isScreenSharing) toggleScreenShare();
        };
        isScreenSharing = true;
        isVideoEnabled = true;
        debugPrint('[Mesh] Screen share started');

        // Tell the active-call notifier to broadcast `screen_share_started`
        // on the signaling channel — receivers will null/re-bind their
        // renderer for our peer-id so the new track lands instantly.
        // Small delay so the renegotiation offers reach remotes first.
        Future.delayed(const Duration(milliseconds: 350), () {
          onScreenShareStartedLocally?.call();
        });
        return true;
      } else {
        // Stop sharing. The hard part: `replaceTrack(saved)` keeps the SAME
        // RTP sender / transceiver, so Chromium doesn't emit a fresh
        // keyframe and the remote stays stuck on the last screen frame.
        // The reliable fix is to acquire a BRAND-NEW camera track (via
        // getUserMedia) and replace with that — a new MediaStreamTrack
        // forces Chrome to produce a keyframe.
        final wasVideoCall = _savedCameraTrackByPeer.isNotEmpty;

        // For video calls, grab a fresh camera track. For audio-only calls
        // we'll just remove the screen sender.
        MediaStreamTrack? freshCameraTrack;
        MediaStream? freshCameraStream;
        if (wasVideoCall) {
          try {
            freshCameraStream = await navigator.mediaDevices.getUserMedia({
              'video': {'facingMode': isFrontCamera ? 'user' : 'environment'},
              'audio': false,
            });
            freshCameraTrack = freshCameraStream.getVideoTracks().first;
          } catch (e) {
            debugPrint('[Mesh] Failed to re-acquire camera: $e — '
                'falling back to saved track');
          }
        }

        // Identify the screen track in our local stream so we can stop only
        // it (not the original camera track, which we'll also replace).
        final oldLocalVideoTracks = <MediaStreamTrack>[
          ...(_localStream?.getVideoTracks() ?? const []),
        ];

        // Swap tracks on every peer.
        for (final entry in _peers.entries) {
          final saved = _savedCameraTrackByPeer[entry.key];
          final senders = await entry.value.getSenders();
          for (final s in senders) {
            if (s.track?.kind == 'video') {
              if (freshCameraTrack != null) {
                // Video call: replace with a BRAND-NEW camera track so the
                // remote gets a keyframe and unfreezes.
                await s.replaceTrack(freshCameraTrack);
              } else if (saved != null) {
                // Fallback: reuse the originally-saved camera track.
                await s.replaceTrack(saved);
              } else {
                // Audio-only call: remove the screen sender entirely.
                await entry.value.removeTrack(s);
              }
              break;
            }
          }
        }
        _savedCameraTrackByPeer.clear();

        // Stop every old video track (screen + stale camera), they're all
        // replaced now.
        for (final t in oldLocalVideoTracks) {
          try { t.stop(); } catch (_) {}
          _localStream?.removeTrack(t);
        }
        // Add the fresh camera track to the local stream (video call).
        if (freshCameraTrack != null) {
          _localStream?.addTrack(freshCameraTrack);
        }
        localRenderer.srcObject = null;
        localRenderer.srcObject = _localStream;

        // Renegotiate every peer so the SDP reflects the new state and the
        // remote actually drops the frozen screen frame.
        for (final peerId in _peers.keys.toList()) {
          try {
            await _renegotiateWith(peerId);
          } catch (e) {
            debugPrint('[Mesh] renegotiate after stop-share failed: $e');
          }
        }

        isScreenSharing = false;
        isVideoEnabled = freshCameraTrack != null;
        debugPrint(
          '[Mesh] Screen share stopped  '
          'wasVideoCall=$wasVideoCall  freshCamera=${freshCameraTrack != null}',
        );
        // Delay the broadcast slightly so that the renegotiation offers have
        // time to arrive at the remote before it resets its renderer. Without
        // this gap the receiver recreates its <video> element before the SDP
        // renegotiation completes, and the new renderer may show the stale
        // frame from the old transceiver.
        await Future<void>.delayed(const Duration(milliseconds: 350));
        // Fire the caller's screen-share-stopped hook so the active call
        // notifier can broadcast it to every peer. Broadcast is what
        // actually unfreezes the remote frame — renegotiation alone isn't
        // reliable on Chromium-web.
        onScreenShareStoppedLocally?.call();
        return false;
      }
    } catch (e) {
      debugPrint('[Mesh] screen share failed: $e');
      // Defensive cleanup: el flag SIEMPRE debe quedar consistente con
      // el estado real. Sin esto, un fallo a mitad del swap dejaba
      // isScreenSharing=true sin track real → siguiente tap a Pantalla
      // caía al branch 'stop' que también fallaba, y el usuario veía
      // 'sigo compartiendo' sin poder apagarlo.
      isScreenSharing = false;
      _savedCameraTrackByPeer.clear();
      return false;
    }
  }

  /// Hard-stop del screen share — usado cuando el toggle normal falla
  /// y el usuario queda atrapado mostrando una pantalla que ya no se
  /// está capturando, o cuando iOS cierra el ReplayKit externamente.
  /// Idempotente: si no hay screen share activo es no-op.
  Future<void> forceStopScreenShare() async {
    if (!isScreenSharing && _savedCameraTrackByPeer.isEmpty) return;
    debugPrint('[Mesh] forceStopScreenShare invoked');
    try {
      // Detén cualquier track de video en el local stream sin
      // discriminar — re-acquirimos cámara fresca abajo si era video.
      final tracks = <MediaStreamTrack>[
        ...(_localStream?.getVideoTracks() ?? const []),
      ];
      for (final t in tracks) {
        try { t.stop(); } catch (_) {}
        _localStream?.removeTrack(t);
      }
      _savedCameraTrackByPeer.clear();
      isScreenSharing = false;
      // Re-acquire camera si era video call para que la otra parte vea
      // tu cara en vez de pantalla congelada.
      if (isVideoEnabled) {
        try {
          final fresh = await navigator.mediaDevices.getUserMedia({
            'video': {'facingMode': isFrontCamera ? 'user' : 'environment'},
            'audio': false,
          });
          final cam = fresh.getVideoTracks().firstOrNull;
          if (cam != null) {
            for (final entry in _peers.entries) {
              final senders = await entry.value.getSenders();
              for (final s in senders) {
                if (s.track?.kind == 'video') {
                  try { await s.replaceTrack(cam); } catch (_) {}
                  break;
                }
              }
            }
            _localStream?.addTrack(cam);
            localRenderer.srcObject = null;
            localRenderer.srcObject = _localStream;
          }
        } catch (e) {
          debugPrint('[Mesh] forceStopScreenShare: re-acquire camera failed: $e');
          isVideoEnabled = false;
        }
      }
      onScreenShareStoppedLocally?.call();
    } catch (e) {
      debugPrint('[Mesh] forceStopScreenShare error: $e');
    }
  }

  /// Caller-side autoplay-policy workaround for Chromium-web. When WE
  /// initiated the call, the user-gesture window has already expired by
  /// the time the remote stream arrives, so the browser blocks audio on
  /// the underlying <video> element. We force a re-bind + unmute + speaker
  /// to coax it into playing.
  Future<void> _unblockAutoplay(
    RTCVideoRenderer r,
    MediaStream remote,
    int peerId,
  ) async {
    try {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      r.srcObject = null;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      r.srcObject = remote;
      try {
        (r as dynamic).muted = false;
      } catch (_) {}
      try {
        await Helper.setSpeakerphoneOn(true);
      } catch (_) {}
      debugPrint('[Mesh] re-bound remote renderer for peer $peerId '
          'to unblock autoplay');
    } catch (e) {
      debugPrint('[Mesh] autoplay unblock failed: $e');
    }
  }

  Future<void> dispose() async {
    for (final t in _disconnectGrace.values) {
      t.cancel();
    }
    _disconnectGrace.clear();
    for (final id in _peers.keys.toList()) {
      await removePeer(id);
    }
    try {
      _localStream?.getTracks().forEach((t) => t.stop());
      await _localStream?.dispose();
    } catch (_) {}
    try {
      localRenderer.srcObject = null;
      await localRenderer.dispose();
    } catch (_) {}
  }
}
