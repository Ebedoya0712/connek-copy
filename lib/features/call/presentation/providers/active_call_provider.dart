import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../../features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/routes/app_router.dart';
import '../../../../core/network/api_client.dart';
import '../../services/call_service.dart';
import '../../services/webrtc_mesh_service.dart';
import 'ringtone_provider.dart';

/// Immutable snapshot of a live call. Mutable pieces (media toggles, peer set,
/// renderers) live in the services referenced here — UI rebuilds by watching
/// [activeCallProvider] every time the notifier emits a new snapshot.
class ActiveCall {
  const ActiveCall({
    required this.callId,
    required this.isCaller,
    required this.isVideo,
    required this.remoteName,
    required this.meshService,
    required this.callService,
    this.remoteImage,
    this.receiverId,
    this.conversationId,
    this.myId,
    this.startTime,
    this.isConnecting = true,
    this.isConnected = false,
    this.permissionDenied = false,
    this.missingPermission = '',
    this.knownPeers = const <int>{},
    this.screenSharingPeers = const <int>{},
  });

  final String callId;
  final bool isCaller;
  final bool isVideo;
  final String remoteName;
  final String? remoteImage;
  final int? receiverId;
  final int? conversationId;
  final int? myId;
  final DateTime? startTime;
  final bool isConnecting;
  final bool isConnected;
  final bool permissionDenied;
  final String missingPermission;
  final Set<int> knownPeers;
  /// Peer ids currently sharing their screen. Driven by the
  /// `screen_share_started` / `screen_share_stopped` broadcasts. The call
  /// UI uses this to gate the drawing toolbar on each tile — there's no
  /// reason to draw on top of a plain camera feed, only on a shared
  /// screen.
  final Set<int> screenSharingPeers;
  final WebRTCMeshService meshService;
  final CallService callService;

  ActiveCall copyWith({
    bool? isVideo,
    int? myId,
    DateTime? startTime,
    bool? isConnecting,
    bool? isConnected,
    bool? permissionDenied,
    String? missingPermission,
    Set<int>? knownPeers,
    Set<int>? screenSharingPeers,
  }) {
    return ActiveCall(
      callId: callId,
      isCaller: isCaller,
      isVideo: isVideo ?? this.isVideo,
      remoteName: remoteName,
      remoteImage: remoteImage,
      receiverId: receiverId,
      conversationId: conversationId,
      meshService: meshService,
      callService: callService,
      myId: myId ?? this.myId,
      startTime: startTime ?? this.startTime,
      isConnecting: isConnecting ?? this.isConnecting,
      isConnected: isConnected ?? this.isConnected,
      permissionDenied: permissionDenied ?? this.permissionDenied,
      missingPermission: missingPermission ?? this.missingPermission,
      knownPeers: knownPeers ?? this.knownPeers,
      screenSharingPeers: screenSharingPeers ?? this.screenSharingPeers,
    );
  }
}

/// Config passed when starting a new call.
class StartCallConfig {
  const StartCallConfig({
    required this.callId,
    required this.isCaller,
    required this.isVideo,
    required this.remoteName,
    this.remoteImage,
    this.receiverId,
    this.conversationId,
  });

  final String callId;
  final bool isCaller;
  final bool isVideo;
  final String remoteName;
  final String? remoteImage;
  final int? receiverId;
  final int? conversationId;
}

final activeCallProvider =
    NotifierProvider<ActiveCallNotifier, ActiveCall?>(ActiveCallNotifier.new);

/// True while the fullscreen `CallPage` is mounted on screen. Flipped by
/// `CallPage` in initState / dispose. The floating call bubble listens to
/// this to hide itself while the user is actually looking at the call UI.
///
/// Using a top-level `ValueNotifier` (not a Riverpod provider) because we
/// need to flip this from widget life-cycle hooks (initState / deactivate),
/// which Riverpod explicitly forbids for providers — the microtask
/// workaround was racy and sometimes left the bubble hidden on pop.
final ValueNotifier<bool> callScreenVisible = ValueNotifier<bool>(false);

/// Monotonic counter bumped every time a call finishes. The Llamadas page
/// watches this and invalidates `callHistoryProvider` so the row for the
/// just-ended call shows up without a manual pull-to-refresh.
final ValueNotifier<int> callHistoryRefreshTick = ValueNotifier<int>(0);

/// Broadcast stream of human-readable camera errors. The mesh service
/// pushes a string here when `getUserMedia` fails (camera busy in
/// another tab, permission denied, …) and CallPage listens to surface
/// the message via a snackbar so the user understands why the toggle
/// flipped back to OFF.
final StreamController<String> cameraErrorEvents =
    StreamController<String>.broadcast();

/// Broadcast stream of reactions arriving from remote peers. CallPage
/// subscribes and spawns a floating emoji per event — same TikTok-
/// style live-reactions feel for incoming and outgoing taps.
class _RemoteReaction {
  const _RemoteReaction({required this.emoji, this.fromPeerId});
  final String emoji;
  final int? fromPeerId;
}

final StreamController<_RemoteReaction> callReactionEvents =
    StreamController<_RemoteReaction>.broadcast();

/// True while a Luci takeover is mid-flight (we've called pushReplacement
/// to /luci/test but the active call is being torn down in parallel).
/// CallPage watches this so its "state went null → auto-pop" branch
/// doesn't fire and pop the brand-new Luci page off the stack.
///
/// Lives outside Riverpod state because the empresario's takeover
/// broadcast arrives via the realtime callback chain, which can't easily
/// reach into a notifier-derived state without another rebuild round-trip.
final ValueNotifier<bool> luciTakeoverInProgress =
    ValueNotifier<bool>(false);

class ActiveCallNotifier extends Notifier<ActiveCall?> {
  DateTime? _lastHelloSent;
  Timer? _readyRetryTimer;
  // WhatsApp-style "no-answer" auto-hangup. If the callee never picks up
  // within this window the caller's side ends the call as 'missed' so the
  // ringback doesn't loop forever.
  Timer? _ringTimeoutTimer;
  static const Duration _ringTimeout = Duration(seconds: 30);

  @override
  ActiveCall? build() {
    ref.onDispose(() {
      _readyRetryTimer?.cancel();
      _ringTimeoutTimer?.cancel();
    });
    return null;
  }

  /// Acquires the keep-screen-on flag (Android) / disables the idle timer
  /// (iOS) for the duration of an active call. Logs an explicit success
  /// line so we can confirm in field reports that the lock was actually
  /// applied — silent failures here are exactly why the original bug
  /// ("screen sleeps mid-call") slipped through.
  Future<void> _acquireWakelock({required String reason}) async {
    try {
      await WakelockPlus.enable();
      // Read back the actual state to catch the case where enable() reports
      // success but the OEM/Doze-mode dropped the flag immediately.
      final on = await WakelockPlus.enabled;
      if (on) {
        debugPrint('[ActiveCall] 🔆 wakelock acquired ($reason)');
      } else {
        debugPrint('[ActiveCall] ⚠️ wakelock enable() returned but flag is OFF '
            '— OEM may be ignoring keep-screen-on ($reason)');
      }
    } catch (e) {
      debugPrint('[ActiveCall] WakelockPlus.enable failed ($reason): $e');
    }
  }

  Future<void> _releaseWakelock({required String reason}) async {
    try {
      await WakelockPlus.disable();
      debugPrint('[ActiveCall] 🌙 wakelock released ($reason)');
    } catch (e) {
      debugPrint('[ActiveCall] WakelockPlus.disable failed ($reason): $e');
    }
  }

  /// Re-applies the wakelock if there's an active call. Called from the
  /// global lifecycle observer on `AppLifecycleState.resumed` because some
  /// Android OEMs (Xiaomi, OPPO, Honor) silently drop FLAG_KEEP_SCREEN_ON
  /// when the activity is paused and don't restore it on resume.
  Future<void> ensureWakelockForActiveCall() async {
    if (state == null) return;
    final on = await WakelockPlus.enabled;
    if (!on) {
      debugPrint('[ActiveCall] wakelock dropped while paused — re-acquiring');
      await _acquireWakelock(reason: 'resume');
    }
  }

  /// Called by `CallPage.initState` when the user opens the call screen for a
  /// call that isn't live yet. If a call with the same `callId` is already
  /// live we no-op (the widget will just read the existing state).
  Future<void> start(StartCallConfig config) async {
    if (state?.callId == config.callId) return;
    // Tear down any stale session (shouldn't happen but defensive).
    await end();

    // Provisional state — set *synchronously* before any async work so the
    // fullscreen CallPage can render on its very first frame. Without this
    // the page sees `state == null` on build #1, schedules `_exitCall()` via
    // `addPostFrameCallback` and pops before `start()` ever finishes setting
    // up WebRTC — the user just sees a black flicker on the chat screen.
    // The dummy services here are placeholders; the real mesh / callService
    // replace them once initialised below.
    state = ActiveCall(
      callId: config.callId,
      isCaller: config.isCaller,
      isVideo: config.isVideo,
      remoteName: config.remoteName,
      remoteImage: config.remoteImage,
      receiverId: config.receiverId,
      conversationId: config.conversationId,
      meshService: _dummyMesh(),
      callService: _dummyCallService(),
      isConnecting: true,
    );

    // Keep the screen on for the whole call session — including while the
    // user has minimized the call to the floating bubble. Released in end().
    // We tie the lock to the call lifecycle, not CallPage, because the page
    // disposes when the user goes back to chat to keep the call running in
    // the background; if the lock lived on the page the device would sleep
    // mid-call as soon as it was minimized.
    await _acquireWakelock(reason: 'start');

    // Start ringback *immediately* for the caller so they hear the "tuuu tuuu"
    // the moment they tap the call button — permissions + mesh init below can
    // take up to ~2 s on cold start, and silence during that window feels
    // broken. If anything fails afterwards, `end()` cancels the tone.
    if (config.isCaller) {
      try {
        // Fire-and-forget: never let audio errors block the call.
        // ignore: unawaited_futures
        ref.read(ringtoneProvider).playOutgoing(config.callId);
      } catch (_) {}
      // Arm the no-answer timeout. If the callee never picks up within
      // _ringTimeout the call auto-hangs up as 'missed' instead of
      // ringing forever (WhatsApp-style behaviour).
      _startRingTimeout();
    }

    // 1. Permissions.
    final result = await _requestPermissions(config.isVideo);
    if (!result.granted) {
      // Create a placeholder state so the page can show the permission dialog.
      state = ActiveCall(
        callId: config.callId,
        isCaller: config.isCaller,
        isVideo: config.isVideo,
        remoteName: config.remoteName,
        remoteImage: config.remoteImage,
        receiverId: config.receiverId,
        conversationId: config.conversationId,
        meshService: _dummyMesh(),
        callService: _dummyCallService(),
        permissionDenied: true,
        missingPermission: result.missing,
      );
      return;
    }

    // 2. Resolve my client id.
    int? myId = ref.read(clientIdProvider);
    if (myId == null) {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        try {
          final res = await Supabase.instance.client
              .from('client')
              .select('id')
              .eq('user_id', user.id)
              .maybeSingle();
          myId = (res?['id'] as num?)?.toInt();
        } catch (_) {}
      }
    }
    debugPrint(
      '📞 [Mesh] starting call. myId=$myId callId=${config.callId} '
      'isCaller=${config.isCaller}',
    );

    // 3. Signaling service.
    final callService = CallService(
      Supabase.instance.client,
      apiService: ref.read(apiClientProvider),
      onOffer: (_) {},
      onAnswer: (_) {},
      onIceCandidate: (_) {},
      onHangUp: () => _onRemoteHangUp(),
      onModeChange: (_) {},
    );
    callService.onMeshOffer = _onMeshOffer;
    callService.onMeshAnswer = _onMeshAnswer;
    callService.onMeshIce = _onMeshIce;
    callService.onPeerHello = _onPeerHello;
    callService.onPeerLeave = _onPeerLeave;
    callService.onLuciTakeover = _onLuciTakeover;
    // Live reactions: a remote peer tapped a reaction emoji. We
    // forward to a global stream so the CallPage can spawn a
    // floating-emoji animation. Sender filtering already happened in
    // CallService.connect — this callback only fires for OTHER peers.
    callService.onReaction = (emoji, fromPeerId) {
      callReactionEvents.add(_RemoteReaction(emoji: emoji, fromPeerId: fromPeerId));
    };
    // When a remote peer stops sharing their screen, they broadcast so we
    // can reset our renderer for them — `removeTrack` + renegotiation alone
    // doesn't reliably unfreeze the last screen frame on Chromium-web.
    // When a remote peer starts sharing, force-rebind our renderer for
    // their stream. Their replaceTrack swap reaches us as a new source on
    // the same RTP sender — Chromium-web tends to keep painting the last
    // camera frame until a keyframe lands, but a srcObject null/re-bind
    // immediately picks up new frames.
    callService.onScreenShareStarted = (fromPeerId) async {
      final current = state;
      if (current == null) return;
      // Mark this peer as sharing so the call grid can show the drawing
      // toolbar on their tile.
      state = current.copyWith(
        screenSharingPeers: {...current.screenSharingPeers, fromPeerId},
      );
      // A short delay lets the renegotiation answer settle before we touch
      // the renderer; without it Flutter sometimes binds against a
      // mid-flight stream and the swap is a no-op.
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (state == null) return;
      current.meshService.refreshRemoteRenderer(fromPeerId);
      debugPrint(
        '📡 [ActiveCall] screen share started from=$fromPeerId → renderer refreshed',
      );
    };
    callService.onScreenShareStopped = (fromPeerId) async {
      final current = state;
      if (current == null) return;

      // Drop them from the sharing set immediately so the toolbar
      // disappears on their tile while we wait for SDP to settle.
      final next = {...current.screenSharingPeers}..remove(fromPeerId);
      state = current.copyWith(screenSharingPeers: next);

      // Wait long enough for the SDP renegotiation to complete on the
      // receiver side. The sender broadcasts `screen_share_stopped` 350 ms
      // after sending re-offers; an extra 400 ms here lets the
      // renegotiation answer come back and the new track land before
      // we touch the renderer. Previous 200 ms wasn't enough on flaky
      // mobile networks — the renderer reset hit BEFORE the new track
      // arrived and the user saw the frozen screen frame stuck for
      // several seconds.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (state == null) return;

      // Always reset + clear the renderer. The previous "is there an
      // enabled video track?" heuristic was racy: the new camera track
      // can take 200–800 ms to arrive after renegotiation, and during
      // that window srcObject either still holds the screen track or
      // is briefly empty — so the heuristic flip-flopped and sometimes
      // the camera frame never showed (the user's complaint "no se
      // quita el video"). Doing both clear+reset is idempotent: if a
      // new camera track has already arrived, refreshRemoteRenderer
      // re-binds it; if it hasn't, the tile renders the avatar
      // fallback until the next frame triggers a layout pass.
      final mesh = current.meshService;
      try {
        await mesh.resetRemoteRenderer(fromPeerId);
      } catch (e) {
        debugPrint('📡 [ActiveCall] resetRemoteRenderer failed: $e');
      }
      // A second refresh ~500 ms later catches the case where the
      // camera track arrived AFTER our reset — ensures the new frames
      // get rendered without waiting for the next user-driven rebuild.
      Future.delayed(const Duration(milliseconds: 500), () {
        try {
          mesh.refreshRemoteRenderer(fromPeerId);
        } catch (_) {}
      });
      debugPrint(
        '📡 [ActiveCall] screen share stopped from=$fromPeerId '
        '→ renderer reset + scheduled re-refresh',
      );
      if (state == null) return;
      state = state!.copyWith();
    };
    await callService.connect(config.callId, myId: myId);

    // 4. WebRTC mesh service.
    final meshService = WebRTCMeshService(
      myId: myId ?? 0,
      onLocalOffer: (peerId, desc) {
        callService.sendMeshOffer(peerId, {'sdp': desc.sdp, 'type': desc.type});
      },
      onLocalAnswer: (peerId, desc) {
        callService.sendMeshAnswer(peerId, {'sdp': desc.sdp, 'type': desc.type});
      },
      onLocalIce: (peerId, c) {
        callService.sendMeshIce(peerId, {
          'candidate': c.candidate,
          'sdpMid': c.sdpMid,
          'sdpMLineIndex': c.sdpMLineIndex,
        });
      },
      onRemoteStream: (peerId, stream) {
        final current = state;
        if (current == null) return;
        state = current.copyWith(
          isConnecting: false,
          isConnected: true,
          startTime: current.startTime ?? DateTime.now(),
        );
        // Peer picked up — silence the outgoing ringback and disarm the
        // no-answer timeout so it doesn't fire mid-conversation.
        ref.read(ringtoneProvider).stop();
        _cancelRingTimeout();
      },
      onPeerRemoved: (peerId) {
        final current = state;
        if (current == null) return;
        final peers = Set<int>.from(current.knownPeers)..remove(peerId);
        state = current.copyWith(knownPeers: peers);
        // Tear down only when the call was actually connected AND nobody
        // else is left in the room. We use the signaling-level
        // `knownPeers` set rather than `meshService.peerIds` because in a
        // mesh of 3+ people a single peer connection dropping (network
        // hiccup, ICE restart) would leave `peerIds` momentarily empty
        // for one of the remaining peers and end the call for everyone.
        // `knownPeers` is the authoritative roster — emptied only when
        // every other party has actually sent a `leave` event.
        if (current.isConnected && peers.isEmpty) {
          _endFromPeerExit();
        }
      },
    );
    await meshService.initialize(video: config.isVideo);
    // When the mesh service finishes tearing down a screen share, broadcast
    // so every peer resets their renderer for us. This fires alongside the
    // SDP renegotiation — both together make sure Chromium-web actually
    // drops the frozen last frame.
    meshService.onScreenShareStoppedLocally = () {
      callService.sendScreenShareStopped();
      // Also drop ourselves from the local sharing set so MY tile (if
      // ever rendered) hides its toolbar.
      final s = state;
      if (s != null && s.myId != null) {
        final next = {...s.screenSharingPeers}..remove(s.myId!);
        state = s.copyWith(screenSharingPeers: next);
      }
    };
    // Mirror for the start side — the receiver listens for this broadcast
    // and refreshes their renderer so the new screen track shows up
    // immediately instead of waiting for a keyframe.
    meshService.onScreenShareStartedLocally = () {
      callService.sendScreenShareStarted();
      final s = state;
      if (s != null && s.myId != null) {
        state = s.copyWith(
          screenSharingPeers: {...s.screenSharingPeers, s.myId!},
        );
      }
    };
    // Surface camera-toggle failures (NotReadableError, permission
    // denied, …) so the call page can show a snackbar — without this
    // the toggle just flips on and back off and the user has no clue
    // why.
    meshService.onCameraError = (reason) {
      cameraErrorEvents.add(reason);
    };

    // 5. Commit state.
    state = ActiveCall(
      callId: config.callId,
      isCaller: config.isCaller,
      isVideo: config.isVideo,
      remoteName: config.remoteName,
      remoteImage: config.remoteImage,
      receiverId: config.receiverId,
      conversationId: config.conversationId,
      meshService: meshService,
      callService: callService,
      myId: myId,
    );

    // Ringback is already playing — see top of start(). It's stopped when
    // onRemoteStream fires or the call ends.

    // 6. Announce presence; retry periodically until a peer replies.
    _sendHello();
    _readyRetryTimer?.cancel();
    _readyRetryTimer = Timer.periodic(const Duration(seconds: 2), (t) {
      final s = state;
      if (s == null || s.knownPeers.isNotEmpty) {
        t.cancel();
        return;
      }
      _sendHello();
    });
  }

  // ── Permissions ─────────────────────────────────────────────────

  Future<({bool granted, String missing})> _requestPermissions(
    bool isVideo,
  ) async {
    if (kIsWeb) return (granted: true, missing: '');
    var micStatus = await Permission.microphone.status;
    if (micStatus.isDenied) micStatus = await Permission.microphone.request();
    if (micStatus.isDenied) return (granted: false, missing: 'micrófono');

    if (isVideo) {
      var camStatus = await Permission.camera.status;
      if (camStatus.isDenied) camStatus = await Permission.camera.request();
      if (camStatus.isDenied) return (granted: false, missing: 'cámara');
    }
    return (granted: true, missing: '');
  }

  // ── Mesh signaling handlers ─────────────────────────────────────

  void _sendHello() {
    final now = DateTime.now();
    if (_lastHelloSent != null &&
        now.difference(_lastHelloSent!).inMilliseconds < 500) {
      return;
    }
    _lastHelloSent = now;
    final s = state;
    debugPrint('📞 [Mesh] sending hello (myId=${s?.myId}, callId=${s?.callId})');
    s?.callService.sendHello();
  }

  void _onPeerHello(int peerId) {
    final current = state;
    if (current == null) return;
    if (peerId == current.myId) return;
    final isNew = !current.knownPeers.contains(peerId);
    final peers = Set<int>.from(current.knownPeers)..add(peerId);
    state = current.copyWith(knownPeers: peers);
    debugPrint('📞 [Mesh] hello from $peerId (new=$isNew, myId=${current.myId})');
    if (!isNew) return;

    _sendHello();
    final myId = current.myId;
    if (myId != null && myId > peerId) {
      debugPrint('📞 [Mesh] I ($myId) > peer ($peerId) → creating offer');
      current.meshService.addPeerAsOfferer(peerId);
    } else {
      debugPrint('📞 [Mesh] I ($myId) < peer ($peerId) → waiting for their offer');
    }
  }

  void _onPeerLeave(int peerId) {
    debugPrint('📞 [Mesh] peer $peerId left');
    state?.meshService.removePeer(peerId);
  }

  Future<void> _onMeshOffer(int peerId, Map<String, dynamic> data) async {
    final current = state;
    if (current == null) return;
    debugPrint('📞 [Mesh] offer from $peerId');
    final peers = Set<int>.from(current.knownPeers)..add(peerId);
    state = current.copyWith(knownPeers: peers);
    final sdp = data['sdp'] as String?;
    if (sdp == null) {
      debugPrint('📞 [Mesh] ❌ offer has no SDP');
      return;
    }
    await current.meshService.handleRemoteOffer(
      peerId,
      RTCSessionDescription(sdp, 'offer'),
    );
  }

  Future<void> _onMeshAnswer(int peerId, Map<String, dynamic> data) async {
    final current = state;
    if (current == null) return;
    debugPrint('📞 [Mesh] answer from $peerId');
    final sdp = data['sdp'] as String?;
    if (sdp == null) return;
    await current.meshService.handleRemoteAnswer(
      peerId,
      RTCSessionDescription(sdp, 'answer'),
    );
  }

  Future<void> _onMeshIce(int peerId, Map<String, dynamic> data) async {
    final current = state;
    if (current == null) return;
    await current.meshService.handleRemoteIce(
      peerId,
      RTCIceCandidate(
        data['candidate'] as String?,
        data['sdpMid'] as String?,
        data['sdpMLineIndex'] as int?,
      ),
    );
  }

  /// The empresario tapped "Luci" on the incoming-call screen instead of
  /// "Contestar". They never actually joined the WebRTC call — they just
  /// broadcast a handoff and bowed out. On this side (the caller's app),
  /// we tear down our half of the call and pivot to a Luci voice session
  /// reusing the existing [LuciTestCallPage] pipeline (mic → ElevenLabs WS,
  /// PCM → speaker). To the caller it looks like the call connected, just
  /// to Luci instead of the empresario.
  Future<void> _onLuciTakeover(Map<String, dynamic> data) async {
    debugPrint('📞 [ActiveCall] _onLuciTakeover fired with payload=$data');
    final agentId = (data['luci_agent_id'] as num?)?.toInt();
    final businessId = (data['business_id'] as num?)?.toInt();
    if (agentId == null || businessId == null) {
      debugPrint('📞 [ActiveCall] luci_takeover missing ids: $data');
      return;
    }
    final clientId = state?.myId ?? ref.read(clientIdProvider);
    debugPrint(
      '📞 [ActiveCall] Luci takeover → agent=$agentId business=$businessId '
      'clientId=$clientId',
    );
    // Order matters: navigate FIRST, then tear down. If we end() first,
    // CallPage observes `activeCallProvider == null` and auto-pops to its
    // origin route on the next frame — which means our `pushReplacement`
    // ends up replacing the WRONG route (chat/home, not /call/:id) and
    // the user lands on Luci with broken back-stack. Navigating first
    // pushes /luci/test on top and CallPage unmounts via the route swap.
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) {
      debugPrint('📞 [ActiveCall] no navigator context — falling back to end()');
      await end();
      return;
    }
    debugPrint(
      '📞 [ActiveCall] navigating to /luci/test/$agentId/$businessId',
    );
    // Block CallPage's auto-pop branch until the route swap actually
    // commits. Without this, CallPage rebuilds with state==null mid-frame
    // and its post-frame `_exitCall()` pops the brand-new LuciTestCallPage
    // off the stack — the user sees Luci's face flash then dump them
    // back to the chat.
    luciTakeoverInProgress.value = true;
    // Pass `conversationId` so LuciTestCallPage knows where to land the
    // user when they hang up — without it we can only go to /chats and
    // they'd have to re-tap into the conversation manually.
    final convId = state?.conversationId;
    final convIdQuery = convId != null ? '&conversationId=$convId' : '';
    GoRouter.of(ctx).pushReplacement(
      '/luci/test/$agentId/$businessId?autoStart=true$convIdQuery',
      extra: clientId,
    );
    // Now tear down WebRTC. We avoid `_endAndReport` because that posts a
    // "missed/ended" call_log row — this isn't really a missed call, it's
    // a handoff.
    await end();
    debugPrint('📞 [ActiveCall] Luci takeover complete.');
    // Release the guard a bit after end() so any straggler CallPage builds
    // (deactivate cycle, post-frame callbacks) still see the flag and
    // bail out of the auto-pop branch.
    Future.delayed(const Duration(milliseconds: 800), () {
      luciTakeoverInProgress.value = false;
    });
  }

  // ── Media controls ──────────────────────────────────────────────

  void toggleMic() {
    final current = state;
    if (current == null) return;
    current.meshService.toggleMic();
    // Notify widgets (meshService holds the boolean — we just nudge rebuild).
    state = current.copyWith();
  }

  Future<void> toggleCamera() async {
    final current = state;
    if (current == null) return;
    await current.meshService.toggleCamera();
    state = current.copyWith(isVideo: current.meshService.isVideoEnabled);
  }

  void switchCamera() {
    final current = state;
    if (current == null) return;
    current.meshService.switchCamera();
    state = current.copyWith();
  }

  void toggleSpeaker() {
    final current = state;
    if (current == null) return;
    current.meshService.toggleSpeaker();
    state = current.copyWith();
  }

  Future<void> toggleScreenShare() async {
    final current = state;
    if (current == null) return;
    await current.meshService.toggleScreenShare();
    state = current.copyWith();
  }

  // ── Teardown ────────────────────────────────────────────────────

  void _onRemoteHangUp() {
    final current = state;
    if (current == null) return;
    // Honour every hangup we receive. The previous time-based guard ("ignore
    // hangups in the first 5 s while not connected") was incorrect: during
    // pure ringing the caller has `startTime == null` so the elapsed delta
    // was always 0 → the receiver pressing Rechazar in the first 5 s was
    // dropped on the floor and the caller stayed stuck on "Conectando…".
    // The race that guard tried to defend against (stale events from a
    // re-subscription) doesn't apply to the hangup event — `end()`
    // broadcasts `leave`, not `hangup`. The only path that emits `hangup`
    // is `_endAndReport`, which is always intentional.
    _endAndReport(
      fromRemote: true,
      status: current.isConnected ? 'ended' : 'rejected',
    );
  }

  void _endFromPeerExit() {
    final current = state;
    if (current == null) return;
    _endAndReport(
      fromRemote: true,
      status: current.isConnected ? 'ended' : 'rejected',
    );
  }

  /// User pressed hangup.
  Future<void> endByUser() async {
    final current = state;
    if (current == null) return;
    final status = current.isConnected ? 'ended' : 'missed';
    await _endAndReport(fromRemote: false, status: status);
  }

  Future<void> _endAndReport({
    required bool fromRemote,
    required String status,
  }) async {
    final current = state;
    if (current == null) return;
    // Broadcast the hangup to the peer first (sync), then AWAIT the backend
    // POST. Without the await, the provider invalidates the call history
    // before the new row is persisted and the just-ended call doesn't show
    // up until a manual refresh.
    //
    // IMPORTANT: `hangup` means "tear down the room for everyone" which is
    // ONLY correct in 1:1 calls or while the call is still ringing (so the
    // other side stops ringing on rejection). Once a multi-peer mesh call
    // is connected, this user leaving should NOT end the call for the
    // remaining peers — `end()` will broadcast a `leave` event below, and
    // each remaining peer's `_onPeerLeave → removePeer` cleans up just
    // that one connection. Only the last person standing ends locally
    // via the `peerIds.isEmpty` guard in `onPeerRemoved`.
    try {
      if (!fromRemote) {
        // Use the signaling-level roster (knownPeers), not the live
        // WebRTC peer connections (meshService.peerIds). In a 3+ person
        // mesh, my own webrtc connection list might briefly be {1} or {}
        // due to a transient ICE blip, but the call still has multiple
        // members — so we'd wrongly broadcast `hangup` and tear the room
        // down for everyone. Only broadcast `hangup` when I genuinely am
        // the last person, or the call never actually connected.
        final shouldBroadcastHangup =
            !current.isConnected || current.knownPeers.length <= 1;
        if (shouldBroadcastHangup) {
          current.callService.sendHangUp(current.callId);
        }
        // If the callee never picked up — caller cancelled or rang out —
        // also broadcast hangup on the receiver's PERSONAL channel. The
        // call's signaling channel (`call:{id}`) only carries hangup to
        // peers who already joined; while the receiver is still on the
        // IncomingCallOverlay they're only listening on `user:{theirId}`,
        // so without this they'd keep ringing even after we gave up.
        if (current.isCaller &&
            !current.isConnected &&
            current.receiverId != null) {
          // Fire-and-forget: a slow channel shouldn't block teardown.
          // ignore: unawaited_futures
          current.callService.cancelIncomingCall(current.receiverId!);
        }
      }
      await current.callService
          .endCallInBackend(current.callId, status: status);
    } catch (_) {}
    await end();
  }

  /// Arms the no-answer auto-hangup. Called once when an outgoing call
  /// starts ringing; if [_ringTimeout] elapses without a peer picking up,
  /// the caller-side ends the call as 'missed' so the ringback doesn't
  /// loop forever and the recipient gets a "Llamada perdida" entry.
  void _startRingTimeout() {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = Timer(_ringTimeout, () {
      final s = state;
      if (s == null) return;
      // Already on a call — disarm silently. (Defensive; we cancel the
      // timer in onRemoteStream too, but races during a flaky reconnect
      // could otherwise let it fire mid-conversation.)
      if (s.isConnected) return;
      debugPrint('📞 [ActiveCall] Ring timeout (no answer) — auto-hangup');
      // Fire-and-forget: missed-call status posts the call_log + tears down.
      // ignore: unawaited_futures
      _endAndReport(fromRemote: false, status: 'missed');
    });
  }

  void _cancelRingTimeout() {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
  }

  /// Tear everything down without sending hangup (used when state is placeholder
  /// for permission denied).
  Future<void> end() async {
    debugPrint(
      '🟥 [ActiveCall] end() called — stack:\n${StackTrace.current}',
    );
    _readyRetryTimer?.cancel();
    _readyRetryTimer = null;
    _cancelRingTimeout();
    // Release the keep-screen-on lock acquired in start(). Idempotent — calling
    // disable() when not enabled is safe; we still guard for plugin errors.
    await _releaseWakelock(reason: 'end');
    // Silence the outgoing ringback unconditionally on tear-down.
    try {
      await ref.read(ringtoneProvider).stop();
    } catch (_) {}
    final call = state;
    if (call == null) return;
    try {
      call.callService.sendLeave();
    } catch (_) {}
    try {
      await call.meshService.dispose();
    } catch (e) {
      debugPrint('[ActiveCall] mesh dispose: $e');
    }
    try {
      call.callService.dispose();
    } catch (e) {
      debugPrint('[ActiveCall] callService dispose: $e');
    }
    state = null;
    // Bumping this notifier signals the Llamadas page to invalidate its
    // callHistoryProvider, so the call we just ended shows up without the
    // user needing to pull-to-refresh.
    callHistoryRefreshTick.value++;
  }

  // ── Dummy services for placeholder state (permission denied) ────

  WebRTCMeshService _dummyMesh() => WebRTCMeshService(
        myId: 0,
        onLocalOffer: (_, __) {},
        onLocalAnswer: (_, __) {},
        onLocalIce: (_, __) {},
        onRemoteStream: (_, __) {},
        onPeerRemoved: (_) {},
      );

  CallService _dummyCallService() => CallService(
        Supabase.instance.client,
        apiService: ref.read(apiClientProvider),
        onOffer: (_) {},
        onAnswer: (_) {},
        onIceCandidate: (_) {},
        onHangUp: () {},
        onModeChange: (_) {},
      );
}

/// Derived provider: short "MM:SS" duration that ticks every second when a
/// call is connected. Exposed separately so widgets can rebuild only on the
/// timer tick without re-running expensive ones.
final callDurationProvider = StreamProvider.autoDispose<String>((ref) {
  final call = ref.watch(activeCallProvider);
  if (call == null || call.startTime == null) {
    return Stream.value('00:00');
  }
  return Stream.periodic(const Duration(seconds: 1), (_) {
    final elapsed = DateTime.now().difference(call.startTime!);
    final m = elapsed.inMinutes.toString().padLeft(2, '0');
    final s = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  });
});
