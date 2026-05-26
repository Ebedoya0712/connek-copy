import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:go_router/go_router.dart';

import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:floating/floating.dart';

import 'package:connek_frontend/routes/app_router.dart' show rootNavigatorKey;
import '../../../../core/network/api_client.dart';
import '../widgets/call_feedback_dialog.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'dart:convert';
import '../widgets/interactive_remote_view.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../settings/providers/profile_provider.dart';
import '../providers/active_call_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CallPage extends ConsumerStatefulWidget {
  final String callId;
  final bool isCaller;
  final bool isVideo;
  final String remotePartyName;
  final String? remotePartyImage;
  final int? receiverId;
  final int? conversationId;

  const CallPage({
    super.key,
    required this.callId,
    required this.isCaller,
    this.receiverId,
    this.isVideo = true,
    this.remotePartyName = '',
    this.remotePartyImage,
    this.conversationId,
  });

  @override
  ConsumerState<CallPage> createState() => _CallPageState();
}

class _CallPageState extends ConsumerState<CallPage>
    with WidgetsBindingObserver {
  // Draggable local video position (UI-only, doesn't need to survive).
  double _localVideoX = 16;
  double _localVideoY = 60;

  bool _permissionDialogShown = false;
  // Flips to true the first time we observe a non-null activeCall. Without
  // this, a null state on the very first build (start() is async so state
  // isn't set yet) makes us auto-pop back to chat — the "titila" bug.
  bool _everSawCall = false;

  /// Which tile the user has put into focus mode by tapping. While in
  /// focus mode that tile fills the available space and the others
  /// collapse, giving WhatsApp-style "tap to enlarge". Tapping again
  /// (or anywhere outside the tile) restores the split layout.
  ///   * `null`              → no focus, normal split / grid.
  ///   * `0`                 → my own camera (split case where the
  ///     remote is sharing screen and I'm tapping the bottom strip).
  ///   * any other peer id   → that remote tile.
  /// We use peer id rather than a Widget key so the value survives a
  /// rebuild that swaps tiles (e.g. screen-share start/stop).
  int? _focusedPeerId;

  /// Whether the secondary row of controls (Voltear / Añadir /
  /// Reacción / Más) is visible. The primary row stays always-on.
  /// User toggles by tapping the drag handle or by flicking up/down
  /// on it. Default false → minimalist call screen at start.
  bool _controlsExpanded = false;

  /// Live drag offset for the controls handle. Positive = dragged
  /// down (collapsing), negative = dragged up (expanding). Reset to
  /// 0 on drag end after the threshold check.
  double _controlsDragDy = 0;

  /// Floating reaction emojis that animate up and fade out. Each
  /// entry has a unique id, the emoji char, and a vertical offset
  /// driven by the elapsed time since spawn. We GC them after their
  /// 1.6 s lifetime expires.
  final List<_FloatingReaction> _reactions = [];
  int _reactionIdCounter = 0;

  // Listener that surfaces camera-toggle failures via snackbar.
  StreamSubscription<String>? _cameraErrorSub;
  // Listener for reactions arriving from remote peers — spawns the
  // same floating animation as a local tap.
  StreamSubscription? _reactionSub;

  /// Picture-in-Picture controller (Android only — iOS no-ops).
  /// Cuando el usuario presiona Home/back durante la llamada, vamos
  /// a PiP en vez de poner la app en background "real". El video
  /// remoto sigue visible en una ventana flotante encima de
  /// cualquier otra app, igual que YouTube/Meet/WhatsApp.
  /// iOS no lo necesita: con CallKit + VoIP background mode el
  /// flujo nativo ya muestra la barra "Touch to return to call".
  final Floating? _floating = (defaultTargetPlatform == TargetPlatform.android)
      ? Floating()
      : null;
  bool _entersPipOnPause = true;

  @override
  void initState() {
    super.initState();
    // Necesario para didChangeAppLifecycleState (PiP trigger).
    WidgetsBinding.instance.addObserver(this);
    // True fullscreen: hide the status + nav bars while the call is on
    // screen. Restored in dispose(). `edgeToEdge` is the fallback on platforms
    // that don't support sticky immersive (iOS basically no-ops).
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.immersiveSticky,
      overlays: const <SystemUiOverlay>[],
    );
    // Tell the global floating bubble we're visible so it hides itself.
    // MUST be deferred past the current frame — flipping the notifier
    // synchronously here fires its listeners (MiniCallBar rebuild) while
    // the widget tree is still building, which throws
    // "setState() called during build".
    WidgetsBinding.instance.addPostFrameCallback((_) {
      callScreenVisible.value = true;
      debugPrint('🟨 [CallPage] initState → callScreenVisible=true');
    });
    // Fire-and-forget: notifier decides whether to start or reuse.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Don't start a fresh call if a Luci takeover transition is in
      // flight or just finished. Otherwise we briefly re-mount this page
      // while the router is reconciling the stack, hit initState, and
      // start() arms a brand-new "Conectando…" outgoing call right after
      // the user already hung up Luci. The flag is the single source of
      // truth for "we're transiting through CallPage, don't reignite".
      if (luciTakeoverInProgress.value) {
        debugPrint(
            '🟨 [CallPage] initState: luciTakeoverInProgress=true → skipping start()');
        return;
      }
      final notifier = ref.read(activeCallProvider.notifier);
      final existing = ref.read(activeCallProvider);
      if (existing == null || existing.callId != widget.callId) {
        notifier.start(StartCallConfig(
          callId: widget.callId,
          isCaller: widget.isCaller,
          isVideo: widget.isVideo,
          remoteName: widget.remotePartyName,
          remoteImage: widget.remotePartyImage,
          receiverId: widget.receiverId,
          conversationId: widget.conversationId,
        ));
      }
    });
    // Surface getUserMedia failures (camera busy in another tab, permission
    // denied, …) — without this the toggle silently flips ON-then-OFF and
    // the user has no idea why.
    _cameraErrorSub = cameraErrorEvents.stream.listen((reason) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(reason),
          backgroundColor: CkColors.error500,
          duration: const Duration(seconds: 4),
        ),
      );
    });
    // Spawn floating-emoji animations when remote peers tap a
    // reaction. `local: false` so we don't loop the broadcast back.
    _reactionSub = callReactionEvents.stream.listen((evt) {
      if (!mounted) return;
      _addReaction(evt.emoji, local: false);
    });
  }

  @override
  void deactivate() {
    // MUST be deferred — flipping this during deactivate runs inside the
    // framework's build phase, and the listener (AnimatedBuilder) would
    // call setState while a parent is still building. Post-frame callback
    // is guaranteed to fire after the current build completes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      callScreenVisible.value = false;
      debugPrint('🟨 [CallPage] post-deactivate → callScreenVisible=false');
    });
    super.deactivate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraErrorSub?.cancel();
    _cameraErrorSub = null;
    _reactionSub?.cancel();
    _reactionSub = null;
    // Floating no tiene método dispose en v5.x — el binding nativo se
    // suelta cuando el plugin pierde el observer.
    // Restore system UI so the rest of the app gets its status / nav bars
    // back when the user minimises the call to the floating bubble.
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.edgeToEdge,
      overlays: SystemUiOverlay.values,
    );
    super.dispose();
  }

  /// Bandera anti-loop. AppLifecycleState.inactive se dispara MUY
  /// seguido (panel de notif, dialog, llamada del sistema, entrar a
  /// PiP, salir de PiP…). Sin esta bandera el callback re-disparaba
  /// _enterPipIfPossible mientras Android estaba transicionando a PiP
  /// y la app se trababa.
  bool _pipRequestInFlight = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // PiP SOLO en `paused` (la app realmente pasó a background, no en
    // `inactive` que también se dispara en estados transitorios como
    // panel de notificaciones bajado, dialog modal del sistema, etc.).
    // Antes usábamos inactive y eso causaba que PiP se intentara
    // entrar y salir constantemente, bloqueando la UI.
    if (state == AppLifecycleState.paused &&
        _entersPipOnPause &&
        !_pipRequestInFlight) {
      _enterPipIfPossible();
    }
    if (state == AppLifecycleState.resumed) {
      // Limpieza: al volver al foreground, soltamos la bandera para
      // que el siguiente paused pueda volver a intentar PiP.
      _pipRequestInFlight = false;
    }
  }

  Future<void> _enterPipIfPossible() async {
    final f = _floating;
    if (f == null) return;
    final call = ref.read(activeCallProvider);
    if (call == null || !call.isConnected) return;
    _pipRequestInFlight = true;
    try {
      final available = await f.isPipAvailable;
      if (!available) {
        _pipRequestInFlight = false;
        return;
      }
      // 16:9 favorece el remoto (suele ser horizontal o tablet).
      await f.enable(
        ImmediatePiP(aspectRatio: const Rational(16, 9)),
      );
      // No reseteamos _pipRequestInFlight aquí: lo hace el handler
      // de `resumed` cuando el usuario vuelve a la app.
    } catch (e) {
      debugPrint('⚠️ [CallPage] enterPip failed: $e');
      _pipRequestInFlight = false;
    }
  }

  // NOTE: dispose() intentionally does not tear down the call. The session
  // lives in `activeCallProvider` and survives this widget's disposal so the
  // user can return via the floating bubble.

  void _toggleMic() => ref.read(activeCallProvider.notifier).toggleMic();

  Future<void> _toggleCamera() async =>
      ref.read(activeCallProvider.notifier).toggleCamera();

  void _switchCamera() =>
      ref.read(activeCallProvider.notifier).switchCamera();

  void _toggleSpeaker() =>
      ref.read(activeCallProvider.notifier).toggleSpeaker();

  Future<void> _toggleScreenShare() async {
    final mesh = ref.read(activeCallProvider)?.meshService;
    final wasSharing = mesh?.isScreenSharing ?? false;
    await ref.read(activeCallProvider.notifier).toggleScreenShare();
    if (!mounted) return;
    var isNowSharing =
        ref.read(activeCallProvider)?.meshService.isScreenSharing ?? false;

    // Si pretendíamos PARAR pero el flag siguió en true, el toggle se
    // quedó atascado (capture track muerta, getUserMedia falló, race
    // de iOS). Forzamos un hard-stop para que el usuario salga de
    // 'sigo compartiendo'.
    if (wasSharing && isNowSharing && mesh != null) {
      debugPrint('⚠️ [CallPage] toggleScreenShare did not stop — forcing');
      try {
        await mesh.forceStopScreenShare();
        isNowSharing = mesh.isScreenSharing;
      } catch (e) {
        debugPrint('⚠️ [CallPage] forceStopScreenShare failed: $e');
      }
    }

    // Key fix: if the user just STARTED sharing, minimize the call screen.
    // Otherwise `getDisplayMedia` captures this very page (which is showing
    // the remote party's video full-screen), so the remote ends up seeing
    // their own video echoed back. After popping, the user sees whatever is
    // behind the call (home, apps, chat) and that's what gets shared.
    if (!wasSharing && isNowSharing) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Compartiendo pantalla. Abre la app que quieras mostrar; '
            'toca la barra de llamada para volver.',
          ),
          duration: Duration(seconds: 4),
        ),
      );
      _exitCall();
    }
  }

  Future<void> _endCall({bool fromRemote = false}) async {
    final call = ref.read(activeCallProvider);
    final wasConnected = call?.isConnected == true;
    final status = wasConnected
        ? 'ended'
        : (fromRemote ? 'rejected' : 'missed');
    // Capture the data we need for the post-call rating BEFORE the
    // notifier wipes the active-call snapshot (state == null after
    // endByUser, so reads at that point return null).
    final callId = call?.callId;
    final peerName = call?.remoteName.isNotEmpty == true
        ? call!.remoteName
        : (widget.remotePartyName.isEmpty ? 'Tu llamada' : widget.remotePartyName);
    final peerAvatar = call?.remoteImage ?? widget.remotePartyImage;
    final duration = (call?.startTime != null)
        ? DateTime.now().difference(call!.startTime!)
        : null;
    // Heuristic: if the call's receiverId matches a business id we
    // know about, peerIsBusiness=true so the dialog offers the
    // "publish as public review" checkbox. We don't know that 100 %
    // here so the backend re-validates before exposing the review.
    final peerIsBusiness = call?.receiverId != null &&
        call?.receiverId != call?.myId &&
        widget.remotePartyName.isNotEmpty;

    // Await the log so the message hits the cache (and thus the dedup
    // check on the other side) before we tear down the call session.
    await _logCallToChat(fromRemote: fromRemote, status: status, call: call);
    await ref.read(activeCallProvider.notifier).endByUser();
    if (!mounted) return;

    // Show the rating dialog only for calls that actually connected.
    // No point asking "califica esta llamada" when it was missed or
    // rejected — there's nothing to rate. The dialog itself is
    // dismissible (skip / tap-outside) so it never blocks the flow.
    if (wasConnected && callId != null && callId.isNotEmpty) {
      // Don't await — we want CallPage to start unmounting in
      // parallel; the dialog mounts on the root navigator, so it
      // outlives this state.
      // ignore: discarded_futures
      _showFeedbackDialogAfterFrame(
        callId: callId,
        peerName: peerName,
        peerAvatar: peerAvatar,
        peerIsBusiness: peerIsBusiness,
        duration: duration,
      );
    }
    _exitCall();
  }

  void _showFeedbackDialogAfterFrame({
    required String callId,
    required String peerName,
    String? peerAvatar,
    required bool peerIsBusiness,
    Duration? duration,
  }) {
    // Wait for the next frame so CallPage finishes its pop animation
    // and the root navigator's context is the active one. Without
    // this the dialog briefly stacked on top of CallPage and got
    // dismissed when the route popped underneath it.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      await CallFeedbackDialog.show(
        ctx,
        callId: callId,
        peerName: peerName,
        peerAvatar: peerAvatar,
        peerIsBusiness: peerIsBusiness,
        callDuration: duration,
      );
    });
  }

  /// Posts an in-chat `call_log` row so the conversation shows "Llamada
  /// saliente / entrante / perdida" with duration. Both sides try to post —
  /// previously only the caller did, but if the caller's app crashed,
  /// disconnected, or never reached this code path, no log was ever
  /// recorded. We dedupe by checking the local message cache for a fresh
  /// call_log on this conversation; if one already exists in the last 15s,
  /// we skip ours so duplicates don't pile up.
  Future<void> _logCallToChat({
    required bool fromRemote,
    required String status,
    required ActiveCall? call,
  }) async {
    final convId = widget.conversationId ?? call?.conversationId;
    if (convId == null || convId <= 0) return;

    // Dedup: did the OTHER side already post within the last 15 seconds?
    try {
      final notifier = ref.read(chatProvider.notifier);
      final stream = notifier.getMessagesStream(convId);
      final recent = await stream.first.timeout(
        const Duration(milliseconds: 400),
        onTimeout: () => const [],
      );
      final cutoff = DateTime.now()
          .toUtc()
          .subtract(const Duration(seconds: 15));
      final alreadyLogged = recent.any((m) =>
          m.contentType == 'call_log' &&
          m.createdAt.toUtc().isAfter(cutoff));
      if (alreadyLogged) {
        debugPrint('[call] call_log already present for $convId, skipping');
        return;
      }
    } catch (_) {/* fall through and try to post anyway */}

    final durationSec = call?.startTime == null
        ? 0
        : DateTime.now().difference(call!.startTime!).inSeconds;
    final wasMissed = status != 'ended';
    final payload = {
      'is_video': widget.isVideo,
      'direction': widget.isCaller ? 'outgoing' : 'incoming',
      'duration_seconds': durationSec,
      'missed': wasMissed,
      'status': status,
      'ended_at': DateTime.now().toIso8601String(),
    };
    try {
      await ref
          .read(chatProvider.notifier)
          .sendMessage(convId, jsonEncode(payload), contentType: 'call_log');
      debugPrint('[call] posted call_log conv=$convId status=$status missed=$wasMissed');
    } catch (e) {
      debugPrint('[call] sendMessage(call_log) failed: $e');
    }
  }

  /// Pop the call screen without ending the call — leaves the session alive
  /// in `activeCallProvider`; `MiniCallBar` will be visible on other pages.
  void _exitCall() {
    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/chats');
    }
  }

  void _maybeShowPermissionDialog(ActiveCall call) {
    if (_permissionDialogShown) return;
    _permissionDialogShown = true;
    final missing = call.missingPermission;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: CkBnk.bnk1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Icon(
          missing == 'cámara'
              ? Icons.videocam_off_rounded
              : Icons.mic_off_rounded,
          color: CkColors.warning500,
          size: 48,
        ),
        title: Text(
          'Permiso de $missing',
          style: const TextStyle(
            color: CkColors.neutral0,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        content: Text(
          'Activa el permiso de $missing en Configuración > Connek para realizar llamadas.',
          style: const TextStyle(color: CkColors.white70, fontSize: 14),
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(activeCallProvider.notifier).end();
              _exitCall();
            },
            child: const Text('Cancelar',
                style: TextStyle(color: CkColors.white54)),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              openAppSettings();
            },
            icon: const Icon(Icons.settings, size: 18),
            label: const Text('Abrir Configuración'),
            style: ElevatedButton.styleFrom(
              backgroundColor: CkColors.primary500,
              foregroundColor: CkColors.neutral0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final call = ref.watch(activeCallProvider);
    final duration =
        ref.watch(callDurationProvider).valueOrNull ?? '00:00';

    if (call != null) _everSawCall = true;

    if (call == null) {
      // If we've already seen a live call and it's now gone → peer hung up or
      // user ended → exit. If we've never seen one, `start()` just hasn't
      // finished its first async hop yet — show a loading screen and wait.
      // EXCEPT: when a Luci takeover is mid-flight, the activeCallProvider
      // gets nulled while the route is being swapped to /luci/test/...
      // Auto-popping here would pop the brand-new LuciTestCallPage off the
      // stack and dump the user back to chat. The flag flips off ~800 ms
      // later once the swap has settled.
      if (_everSawCall && !luciTakeoverInProgress.value) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _exitCall();
        });
        return const Scaffold(backgroundColor: CkColors.neutral900);
      }
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation(CkColors.neutral0),
          ),
        ),
      );
    }

    // Permission denied → show dialog once, black background behind.
    if (call.permissionDenied) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeShowPermissionDialog(call);
      });
      return const Scaffold(backgroundColor: CkColors.neutral900);
    }

    return PopScope(
      canPop: true,
      // Leaving the screen with the system back gesture just minimises the
      // call — the session lives on in activeCallProvider and MiniCallBar
      // appears on other screens.
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Layer 1: Remote video / Avatar
            _buildRemoteView(call, duration),

            // Layer 2: Local video preview (PiP)
            if (call.meshService.isVideoEnabled) _buildLocalPreview(call),

            // Connecting overlay goes BELOW controls so buttons stay usable.
            // Doble guard (isConnecting && !isConnected) — antes el flag
            // isConnecting podía quedarse pegado en true tras un ICE retry
            // o un screen-share renegotiation, dejando el overlay encima
            // del UI de la llamada que sí estaba activa. Si ya hay peer
            // remoto conectado el overlay se oculta sí o sí.
            if (call.isConnecting && !call.isConnected)
              _buildConnectingOverlay(call),

            // Layer 3: Top bar
            _buildTopBar(call, duration),

            // Layer 4: Connek brand watermark (above controls, subtle)
            _buildBrandWatermark(),

            // Layer 5: Bottom controls (stays visible during connecting too)
            _buildControls(call),

            // Layer 6: Floating reaction emojis (TikTok-style). On
            // top of everything but ignores pointer events so the
            // controls below stay interactive.
            _buildReactionOverlay(),
          ],
        ),
      ),
    );
  }

  Widget _buildRemoteView(ActiveCall call, String duration) {
    final renderers = call.meshService.remoteRenderers;
    if (call.isConnected && renderers.isNotEmpty) {
      // Single remote: full-screen with interactive overlay (zoom + draw).
      // Identifier for the local client — used to tag annotation broadcasts
      // so the sender doesn't echo their own strokes back.
      final myClientId = ref.read(clientIdProvider) ?? 0;
      if (renderers.length == 1) {
        // Single peer (1-on-1). Use _PeerVideoTile so audio-only calls
        // and "camera off" video calls fall back to a centered avatar +
        // name instead of staring at a black RTCVideoView.
        // Fall back to the call's conversationId when the launcher
        // didn't pass one through `extra` — e.g. callbacks from the
        // history. Without this the annotation broadcast channel
        // (`annotations:<convId>`) never gets created and drawings
        // stay local.
        final convId = widget.conversationId ?? call.conversationId;
        final entry = renderers.entries.first;
        final remoteSharing = call.screenSharingPeers.contains(entry.key);
        final iAmSharing = call.myId != null &&
            call.screenSharingPeers.contains(call.myId);
        final remoteTile = _PeerVideoTile(
          peerId: entry.key,
          renderer: entry.value,
          conversationId: convId,
          myClientId: myClientId,
          initialName: call.remoteName.isNotEmpty
              ? call.remoteName
              : widget.remotePartyName,
          initialPhoto: widget.remotePartyImage ?? call.remoteImage,
          meshService: call.meshService,
          isSharingScreen: remoteSharing,
        );
        // When somebody is screen-sharing in a 1-on-1, split the
        // viewport: the screen share takes ~70 % of the screen and
        // the camera tile of the OTHER party stays visible at the
        // bottom. Auto-collapses to single-tile when the share
        // stops (`screenSharingPeers` empties → both `remoteSharing`
        // and `iAmSharing` go false → falls through to the single
        // tile return below). Tapping a side puts that side in
        // focus mode — the focused tile expands to take the whole
        // viewport while the other collapses; tap again to return
        // to the split.
        if (remoteSharing || iAmSharing) {
          final localRenderer = call.meshService.localRenderer;
          final localId = call.myId ?? 0;
          // Discord-style: when *I* am the one screen-sharing, the
          // big tile shows MY screen with Contain (preserves aspect
          // ratio so a 16:9 desktop doesn't get stretched into a
          // portrait phone shape — this was the distortion the user
          // reported). When the REMOTE shares, the InteractiveRemoteView
          // already handles Contain internally via isSharingScreen.
          final localTile = _LocalCameraTile(
            renderer: localRenderer,
            isVideoOn: call.meshService.isVideoEnabled,
            // Cámara propia siempre Cover (retrato natural).
            // Pantalla propia → Contain para no deformar.
            preserveAspect: iAmSharing,
          );
          // Compute flex weights based on focus state.
          final remoteFlex = _focusedPeerId == null
              ? 7
              : (_focusedPeerId == entry.key ? 100 : 0);
          final localFlex = _focusedPeerId == null
              ? 3
              : (_focusedPeerId == localId ? 100 : 0);
          // Discord card frame: dark canvas behind, padding so tiles
          // don't kiss the edges, rounded corners + subtle border on
          // each card. Bottom padding clears the controls drawer
          // (taller when expanded).
          final controlsBottom =
              MediaQuery.of(context).padding.bottom +
                  (_controlsExpanded ? 188 : 110);
          return Container(
            color: CkBnk.bnk1,
            padding: EdgeInsets.fromLTRB(8, 8, 8, controlsBottom),
            child: Column(
              children: [
                Expanded(
                  flex: remoteFlex,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _toggleFocus(entry.key),
                    child: _DiscordCardFrame(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: KeyedSubtree(
                          key: ValueKey('remote-${entry.key}'),
                          child: remoteTile,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_focusedPeerId == null) const SizedBox(height: 8),
                Expanded(
                  flex: localFlex,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _toggleFocus(localId),
                    child: _DiscordCardFrame(child: localTile),
                  ),
                ),
              ],
            ),
          );
        }
        // No screen share → ensure focus state is cleared so the
        // next time the share starts the split begins in 70/30 even
        // if the user left a tile focused last time.
        if (_focusedPeerId != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _focusedPeerId != null) {
              setState(() => _focusedPeerId = null);
            }
          });
        }
        return remoteTile;
      }
      // Multi-peer mesh: WhatsApp-style grid. Each tile carries the peer's
      // profile photo + name; if their stream has video frames the tile
      // renders the live video, otherwise it falls back to a centered
      // avatar so you always know who's in the room.
      final convId = widget.conversationId ?? call.conversationId;
      final tiles = renderers.entries.map((e) {
        return _DiscordCardFrame(
          child: _PeerVideoTile(
            peerId: e.key,
            renderer: e.value,
            conversationId: convId,
            myClientId: myClientId,
            meshService: call.meshService,
            isSharingScreen: call.screenSharingPeers.contains(e.key),
          ),
        );
      }).toList();
      final cols = tiles.length <= 2 ? 1 : 2;
      // Discord-style grid: padding + gap + dark canvas under so
      // tiles don't touch each other or the screen edges.
      final controlsBottom =
          MediaQuery.of(context).padding.bottom +
              (_controlsExpanded ? 188 : 110);
      return Container(
        color: CkBnk.bnk1,
        padding: EdgeInsets.fromLTRB(8, 8, 8, controlsBottom),
        child: GridView.count(
          crossAxisCount: cols,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          padding: EdgeInsets.zero,
          children: tiles,
        ),
      );
    }

    // Avatar fallback (audio call or no remote video)
    return Container(
      color: CkBnk.bnk1,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Avatar
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [CkColors.info500, CkColors.primary500],
                ),
                boxShadow: [
                  BoxShadow(
                    color: CkColors.info500.withValues(alpha: 0.3),
                    blurRadius: 30,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: () {
                // Prefer the URL passed in via the route extras; fall back
                // to whatever the ActiveCall state captured during signaling
                // setup so we don't render "?" when the launcher didn't
                // include the avatar (e.g., calling back from the history).
                final img = widget.remotePartyImage ?? call.remoteImage;
                if (img != null && img.isNotEmpty) {
                  return ClipOval(
                    child: CachedNetworkImage(
                      imageUrl: img,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => _buildAvatarInitial(call),
                    ),
                  );
                }
                return _buildAvatarInitial(call);
              }(),
            ),
            const SizedBox(height: 24),
            Text(
              call.remoteName.isNotEmpty
                  ? call.remoteName
                  : widget.remotePartyName,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontSize: 24,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (call.isConnected)
              Text(
                duration,
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.white70, fontSize: 16),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarInitial(ActiveCall? call) {
    // Prefer the live ActiveCall remoteName (set during signaling) over the
    // launcher-provided remotePartyName, since callbacks from history don't
    // always pass `extra` and would otherwise fall through to "?".
    final name = (call?.remoteName.isNotEmpty == true)
        ? call!.remoteName
        : widget.remotePartyName;
    return Center(
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: CkColors.neutral0,
          fontSize: 48,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildLocalPreview(ActiveCall call) {
    return Positioned(
      right: _localVideoX,
      top: _localVideoY,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _localVideoX -= details.delta.dx;
            _localVideoY += details.delta.dy;
          });
        },
        child: Container(
          width: 120,
          height: 160,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CkColors.white24, width: 2),
            boxShadow: [
              BoxShadow(
                color: CkColors.neutral1000.withValues(alpha: 0.5),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: RTCVideoView(
              call.meshService.localRenderer,
              mirror: call.meshService.isFrontCamera,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(ActiveCall call, String duration) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: EdgeInsets.only(
          top: MediaQuery.of(context).padding.top + 8,
          left: 20,
          right: 20,
          bottom: 12,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [CkColors.neutral1000.withValues(alpha: 0.6), Colors.transparent],
          ),
        ),
        child: Row(
          children: [
            // Back/minimize
            GestureDetector(
              onTap: _exitCall,
              child: const Icon(Icons.arrow_back_ios_new, color: CkColors.neutral0, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    call.remoteName.isEmpty
                        ? widget.remotePartyName
                        : call.remoteName,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    call.isConnecting
                        ? 'Conectando...'
                        : (call.isConnected ? duration : 'Desconectado'),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: call.isConnecting
                          ? CkColors.warning500
                          : CkColors.white70,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            // Call type indicator
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: CkColors.neutral0.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    widget.isVideo ? Icons.videocam : Icons.call,
                    color: CkColors.white70,
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    widget.isVideo ? 'Video' : 'Audio',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandWatermark() {
    return Positioned(
      left: 16,
      bottom: MediaQuery.of(context).padding.bottom + 130,
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.55,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: CkColors.neutral1000.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: CkColors.white24, width: 0.5),
            ),
            child: Image.asset(
              'assets/images/conneck_logo_white.png',
              height: 18,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }

  /// Toggle focus mode for a tile. If [peerId] is already focused,
  /// clear focus and return to the split layout. Otherwise focus
  /// that tile (it expands to fill the viewport, the other collapses
  /// behind it). The animation is driven by Expanded flex weights, so
  /// no extra animation controllers are needed — Flutter's
  /// AnimatedSwitcher handles the cross-fade.
  void _toggleFocus(int peerId) {
    setState(() {
      _focusedPeerId = (_focusedPeerId == peerId) ? null : peerId;
    });
  }

  /// "Voz y video" bottom-sheet — wired to the "Más" button on the
  /// secondary row. Surfaces audio-processing toggles + a manual
  /// Luci handoff for businesses.
  Future<void> _showVoiceVideoSheet() async {
    final call = ref.read(activeCallProvider);
    if (call == null) return;
    final touched = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CkBnk.bnk1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _VoiceVideoSheet(call: call),
    );
    // If the user toggled any processing flag the sheet returns true.
    // Re-acquire the mic so the new constraints take effect; on
    // pure-PTT toggles no re-acquire is needed (track.enabled covers
    // it) but applyAudioProcessing is idempotent so it's safe.
    if (touched == true) {
      try {
        await call.meshService.applyAudioProcessing();
      } catch (e) {
        debugPrint('[CallPage] applyAudioProcessing failed: $e');
      }
    }
  }

  /// Toggle the secondary controls row by tap on the drag handle.
  void _toggleControls() {
    setState(() => _controlsExpanded = !_controlsExpanded);
  }

  /// Open the standalone whiteboard. When the call has a
  /// conversationId we hand it to the page so strokes broadcast on
  /// `whiteboard:<id>` and both peers see them; without it the
  /// canvas is solo (local-only).
  void _openWhiteboard() {
    final call = ref.read(activeCallProvider);
    final convId = call?.conversationId;
    final query = convId != null ? '?conv=$convId' : '';
    GoRouter.of(context).push('/whiteboard$query');
  }

  /// Pop a quick reaction onto the call view (TikTok-style: emoji
  /// floats up from the bottom-center with a slight horizontal
  /// drift, fades out at the top). Optionally [broadcast] to the
  /// other peers so they see the same animation. When [local] is
  /// false we don't broadcast — used for incoming reactions to
  /// avoid loops.
  void _addReaction(String emoji, {bool local = true}) {
    final id = ++_reactionIdCounter;
    setState(() {
      _reactions.add(_FloatingReaction(id: id, emoji: emoji));
    });
    Future<void>.delayed(const Duration(milliseconds: 2400), () {
      if (!mounted) return;
      setState(() => _reactions.removeWhere((r) => r.id == id));
    });
    if (local) {
      try {
        ref.read(activeCallProvider)?.callService.sendReaction(emoji);
      } catch (_) {}
    }
  }

  void _showReactionPicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: CkBnk.bnk1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            alignment: WrapAlignment.center,
            children: const ['👏', '❤️', '😂', '🔥', '🎉', '👍', '🙏', '💯']
                .map(
                  (e) => GestureDetector(
                    onTap: () {
                      Navigator.pop(ctx);
                      _addReaction(e);
                    },
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: CkColors.white12,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Text(e, style: const TextStyle(fontSize: 28)),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildControls(ActiveCall call) {
    final mesh = call.meshService;
    final isSharing = mesh.isScreenSharing;
    final isMicMuted = !mesh.isMicEnabled;
    final isCameraOff = !mesh.isVideoEnabled;
    final isSpeakerOn = mesh.isSpeakerOn;
    // Drawer-style layout. Primary row always visible; secondary row
    // appears only when the user pulls up the drag handle (or taps
    // it). AnimatedSize gives a smooth expand/collapse animation, no
    // layout jank.
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).padding.bottom + 16,
              top: 4,
              left: 12,
              right: 12,
            ),
            decoration: BoxDecoration(
              color: CkColors.neutral1000.withValues(alpha: 0.55),
              border: Border(
                top: BorderSide(
                  color: CkColors.neutral0.withValues(alpha: 0.08),
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Drag handle ──────────────────────────────────
                // Tap → toggle. Vertical drag → if delta beyond
                // threshold, snap to the matching state (drag up
                // ≥30 px expands, drag down ≥30 px collapses).
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleControls,
                  onVerticalDragUpdate: (d) {
                    setState(() => _controlsDragDy += d.delta.dy);
                  },
                  onVerticalDragEnd: (_) {
                    if (_controlsDragDy <= -30 && !_controlsExpanded) {
                      setState(() {
                        _controlsExpanded = true;
                        _controlsDragDy = 0;
                      });
                    } else if (_controlsDragDy >= 30 && _controlsExpanded) {
                      setState(() {
                        _controlsExpanded = false;
                        _controlsDragDy = 0;
                      });
                    } else {
                      setState(() => _controlsDragDy = 0);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    alignment: Alignment.center,
                    child: AnimatedRotation(
                      turns: _controlsExpanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: CkColors.neutral0.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
                // ── Secondary row (collapses when not expanded) ──
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.bottomCenter,
                  child: _controlsExpanded
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: 14, top: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _buildControlButton(
                                icon: Icons.cameraswitch,
                                label: 'Voltear',
                                isActive: !isCameraOff,
                                compact: true,
                                onTap: isCameraOff ? () {} : _switchCamera,
                              ),
                              _buildControlButton(
                                icon: Icons.person_add_alt_1,
                                label: 'Añadir',
                                isActive: false,
                                compact: true,
                                onTap: _addPersonStub,
                              ),
                              _buildControlButton(
                                icon: Icons.draw_outlined,
                                label: 'Pizarrón',
                                isActive: false,
                                compact: true,
                                onTap: _openWhiteboard,
                              ),
                              _buildControlButton(
                                icon: Icons.emoji_emotions_outlined,
                                label: 'Reacción',
                                isActive: false,
                                compact: true,
                                onTap: _showReactionPicker,
                              ),
                              _buildControlButton(
                                icon: Icons.tune,
                                label: 'Más',
                                isActive: false,
                                compact: true,
                                onTap: _showVoiceVideoSheet,
                              ),
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                // ── Primary row ──────────────────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildControlButton(
                      icon: isMicMuted ? Icons.mic_off : Icons.mic,
                      label: 'Silenciar',
                      isActive: !isMicMuted,
                      onTap: _toggleMic,
                    ),
                    _buildControlButton(
                      icon: isCameraOff
                          ? Icons.videocam_off
                          : Icons.videocam,
                      label: isCameraOff ? 'Encender' : 'Apagar',
                      isActive: !isCameraOff,
                      onTap: _toggleCamera,
                    ),
                    _buildControlButton(
                      icon: isSpeakerOn ? Icons.volume_up : Icons.hearing,
                      label: 'Altavoz',
                      isActive: isSpeakerOn,
                      onTap: _toggleSpeaker,
                    ),
                    _buildControlButton(
                      icon: Icons.screen_share,
                      label: 'Pantalla',
                      isActive: isSharing,
                      onTap: _toggleScreenShare,
                    ),
                    _buildControlButton(
                      icon: Icons.call_end,
                      label: 'Colgar',
                      isActive: false,
                      isHangUp: true,
                      onTap: () => _endCall(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Floating-reaction overlay: renders the active emojis above the
  /// call view. Positioned near the bottom-center, animates up to
  /// roughly 60 % of screen height before fading out.
  Widget _buildReactionOverlay() {
    if (_reactions.isEmpty) return const SizedBox.shrink();
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            for (final r in _reactions)
              _FloatingReactionView(key: ValueKey(r.id), reaction: r),
          ],
        ),
      ),
    );
  }

  Future<void> _addPersonStub() async {
    // Multi-party WebRTC requires an SFU, so for now we offer an INVITATION
    // flow: the user picks a contact and we send them an incoming_call ring
    // plus a chat message so they can join in.
    final activeCall = ref.read(activeCallProvider);
    final excludedIds = <int>{
      if (activeCall?.myId != null) activeCall!.myId!,
      if (activeCall?.receiverId != null) activeCall!.receiverId!,
      if (activeCall?.knownPeers != null) ...activeCall!.knownPeers,
    };

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final picked = await showModalBottomSheet<_CallInviteTarget>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _InvitePickerSheet(excludedIds: excludedIds),
    );
    if (picked == null || !mounted) return;
    await _sendCallInvite(picked);
  }

  String? _resolveClientImage(String? photoId, int clientId) {
    if (photoId == null || photoId.isEmpty) return null;
    if (photoId.startsWith('http')) return photoId;
    try {
      final path = photoId.contains('/') ? photoId : '$clientId/$photoId';
      return Supabase.instance.client.storage.from('client').getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }

  Future<void> _sendCallInvite(_CallInviteTarget target) async {
    final receiverId = target.clientId;
    final myClientId = ref.read(clientIdProvider) ?? 0;

    // Read MY profile so the invite shows who's actually inviting (not the
    // person I'm already in a call with).
    final me = ref.read(profileProvider).valueOrNull;
    final myName = () {
      final first = me?.firstName ?? '';
      final last = me?.lastName ?? '';
      final full = '$first $last'.trim();
      return full.isEmpty ? 'Usuario' : full;
    }();
    final myImage = _resolveClientImage(me?.photoId, myClientId);

    // Resolve (or create) a conversation with the target so we can drop the
    // in-chat invite trail. For contacts coming from clients/leads/team we may
    // not have one yet.
    int? conversationId = target.conversationId;
    if (conversationId == null && myClientId != 0) {
      conversationId = await ref
          .read(chatProvider.notifier)
          .getOrCreateConversation(
            client1: myClientId,
            client2: receiverId,
          );
    }

    // 1) Send an in-chat invite message so the receiver has a trail.
    if (conversationId != null) {
      try {
        final payload = jsonEncode({
          'call_id': widget.callId,
          'is_video': widget.isVideo,
          'inviter_id': myClientId,
          'inviter_name': myName,
          'inviter_image': myImage,
        });
        await ref
            .read(chatProvider.notifier)
            .sendMessage(conversationId, payload, contentType: 'call_invite');
      } catch (e) {
        debugPrint('⚠️ invite message failed: $e');
      }
    }

    // 2) Broadcast an incoming_call to their user channel so they get a ring.
    try {
      final sb = Supabase.instance.client;
      final channel = sb.channel('user:$receiverId');
      await channel.subscribe((status, [error]) async {
        if (status == RealtimeSubscribeStatus.subscribed) {
          await channel.sendBroadcastMessage(
            event: 'incoming_call',
            payload: {
              'call_id': widget.callId,
              'conversation_id': conversationId,
              'caller': {
                'id': myClientId,
                'name': myName,
                'profile_image': myImage,
                'isVideo': widget.isVideo,
                'is_video': widget.isVideo,
              },
            },
          );
          await sb.removeChannel(channel);
        }
      });
    } catch (e) {
      debugPrint('⚠️ invite broadcast failed: $e');
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text('Invitación enviada a ${target.name}'),
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
    bool isHangUp = false,
    bool compact = false,
  }) {
    // Higher fill alphas + a thin white border so each button keeps its
    // shape against the blurred dark veil — readable in light mode, even
    // when the camera feed behind is bright. Active = filled-translucent;
    // inactive = stronger fill so the silhouette never disappears.
    //
    // `compact` shrinks the circle ~20% — used by the secondary row
    // (Voltear / Añadir / Reacción / Más) so the primary actions
    // (Silenciar / Video / Altavoz / Pantalla / Colgar) keep visual
    // weight as the primary affordances.
    final double size = compact ? 44 : 56;
    final double iconSize = compact ? 20 : 26;
    final Color fill = isHangUp
        ? CkColors.error500
        : (isActive
            ? CkColors.neutral0.withValues(alpha: 0.32)
            : CkColors.neutral0.withValues(alpha: 0.18));
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill,
              border: isHangUp
                  ? null
                  : Border.all(
                      color: CkColors.neutral0.withValues(alpha: 0.18),
                    ),
            ),
            child: Icon(
              icon,
              color: CkColors.neutral0,
              size: iconSize,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: CkColors.neutral0,
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectingOverlay(ActiveCall call) {
    // IgnorePointer: el overlay es decorativo (avatar pulsante +
    // texto "Llamando..."). Si captura taps el usuario queda
    // atrapado — no puede colgar, no puede mutear, no puede salir
    // — porque el overlay se queda en pantalla cuando call.isConnecting
    // se queda pegado en true (ICE retry tras un Failed, peer remoto
    // demora, race en screen-share renegotiation). El comentario
    // del Stack decía "Connecting overlay goes BELOW controls" pero
    // no era cierto en práctica: el Container era opaco y un Stack
    // tradicional sí intercepta hits aunque esté visualmente debajo.
    return IgnorePointer(
      child: Container(
        color: CkBnk.bnk1,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Pulsing avatar
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.95, end: 1.05),
                duration: const Duration(milliseconds: 1200),
                curve: Curves.easeInOut,
                builder: (context, scale, child) {
                  return Transform.scale(scale: scale, child: child);
                },
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [CkColors.info500, CkColors.primary500],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: CkColors.info500.withValues(alpha: 0.4),
                        blurRadius: 40,
                        spreadRadius: 8,
                      ),
                    ],
                  ),
                  child: () {
                    final img = widget.remotePartyImage ?? call.remoteImage;
                    if (img != null && img.isNotEmpty) {
                      return ClipOval(
                        child: CachedNetworkImage(
                          imageUrl: img,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) =>
                              _buildAvatarInitial(call),
                        ),
                      );
                    }
                    return _buildAvatarInitial(call);
                  }(),
                ),
              ),
              const SizedBox(height: 32),
              Text(
                widget.remotePartyName,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.neutral0,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                widget.isCaller ? 'Llamando...' : 'Conectando...',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.info500,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Unified handle for anyone the caller can invite to a live call.
/// The [conversationId] is optional — when null, the invite flow resolves or
/// creates one on the fly via `getOrCreateConversation`.
class _CallInviteTarget {
  _CallInviteTarget({
    required this.clientId,
    required this.name,
    this.image,
    this.conversationId,
    this.tag,
  });

  final int clientId;
  final String name;
  final String? image;
  final int? conversationId;
  final String? tag; // 'chat' | 'cliente' | 'lead' | 'equipo'
}

class _InvitePickerSheet extends ConsumerStatefulWidget {
  const _InvitePickerSheet({this.excludedIds = const <int>{}});
  
  final Set<int> excludedIds;

  @override
  ConsumerState<_InvitePickerSheet> createState() => _InvitePickerSheetState();
}

class _InvitePickerSheetState extends ConsumerState<_InvitePickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  List<_CallInviteTarget> _all = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final myClientId = ref.read(clientIdProvider);
    final seen = <int>{};
    final results = <_CallInviteTarget>[];

    // Source 1 — existing chats. We already have conversation_id.
    final chats = ref.read(chatProvider).valueOrNull ?? const <ChatConversation>[];
    for (final c in chats) {
      if (c.isGroup) continue;
      final cid = (c.contact['client_id'] as num?)?.toInt() ??
          (c.contact['id'] as num?)?.toInt();
      if (cid == null || cid <= 0) continue;
      if (myClientId != null && cid == myClientId) continue;
      if (widget.excludedIds.contains(cid)) continue;
      if (!seen.add(cid)) continue;
      results.add(_CallInviteTarget(
        clientId: cid,
        name: c.displayName,
        image: c.displayImage,
        conversationId: c.id,
        tag: c.isBusiness ? 'empresario' : 'contacto',
      ));
    }

    // Source 2 — clients, leads, team (business mode only).
    try {
      final suggested = await ref
          .read(chatProvider.notifier)
          .getSuggestedUsers(filter: 'all');
      for (final s in suggested) {
        final cid = (s['id'] as num?)?.toInt();
        if (cid == null || cid <= 0) continue;
        if (myClientId != null && cid == myClientId) continue;
        if (widget.excludedIds.contains(cid)) continue;
        if (!seen.add(cid)) continue;
        results.add(_CallInviteTarget(
          clientId: cid,
          name: (s['name'] as String?) ?? '',
          image: s['image'] as String?,
          tag: s['tag'] as String?,
        ));
      }
    } catch (_) {
      // Business-scope endpoints may fail silently for individual accounts.
    }

    if (!mounted) return;
    setState(() {
      _all = results;
      _loading = false;
    });
  }

  List<_CallInviteTarget> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all
        .where((t) => t.name.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final list = _filtered;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral500.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Text(
                'Añadir a la llamada',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.06)
                      : CkColors.neutral100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search, size: 18, color: CkColors.neutral500),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 14,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          border: InputBorder.none,
                          hintText: 'Buscar por nombre',
                          hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            color: CkColors.neutral500,
                          ),
                        ),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: CkColors.neutral500,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : (list.isEmpty
                      ? Center(
                          child: Text(
                            _query.isEmpty
                                ? 'Sin contactos'
                                : 'Sin resultados para "$_query"',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                          ),
                        )
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final t = list[i];
                            final img = t.image;
                            final hasImg = img != null &&
                                img.isNotEmpty &&
                                img.startsWith('http');
                            return ListTile(
                              leading: CircleAvatar(
                                radius: 22,
                                backgroundColor: CkBnk.bnk2,
                                backgroundImage: hasImg
                                    ? CachedNetworkImageProvider(img)
                                    : null,
                                child: !hasImg
                                    ? Text(
                                        t.name.isNotEmpty
                                            ? t.name[0].toUpperCase()
                                            : '?',
                                        style: const TextStyle(
                                          color: CkColors.neutral0,
                                        ),
                                      )
                                    : null,
                              ),
                              title: Text(
                                t.name,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              subtitle: t.tag == null
                                  ? null
                                  : Text(
                                      _tagLabel(t.tag!),
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 12,
                                        color: CkColors.neutral500,
                                      ),
                                    ),
                              onTap: () => Navigator.pop(context, t),
                            );
                          },
                        )),
            ),
          ],
        ),
      ),
    );
  }

  static String _tagLabel(String tag) {
    switch (tag) {
      case 'cliente':
        return 'Cliente';
      case 'lead':
        return 'Lead';
      case 'equipo':
        return 'Equipo';
      case 'empresario':
        return 'Empresario';
      case 'contacto':
        return 'Contacto';
      default:
        return tag;
    }
  }
}

/// Single tile in the multi-peer call grid. Resolves the peer's name +
/// profile photo from the `client` table on mount, polls the renderer to
/// detect when video frames are arriving, and switches between two views:
///   - Video on: passes through to InteractiveRemoteView (zoom + draw).
///   - Video off: WhatsApp-style avatar tile centered with the name.
/// This makes it obvious who's in the call even when their camera is off
/// or the audio-only stream hasn't been upgraded with video yet.
class _PeerVideoTile extends StatefulWidget {
  const _PeerVideoTile({
    required this.peerId,
    required this.renderer,
    this.conversationId,
    this.myClientId,
    this.initialName,
    this.initialPhoto,
    this.meshService,
    this.isSharingScreen = false,
  });

  final int peerId;
  final RTCVideoRenderer renderer;
  final int? conversationId;
  final int? myClientId;
  /// Pre-resolved name/photo from the launcher (route extras). Shown
  /// immediately so the tile isn't blank while the DB lookup runs.
  final String? initialName;
  final String? initialPhoto;
  /// Mesh service used to poll the peer's audio level. When non-null and
  /// the level crosses [_speakThreshold], an animated pulse renders
  /// around the avatar (WhatsApp-style "is talking" indicator).
  final dynamic meshService; // WebRTCMeshService — kept loose to avoid import
  /// True when this peer is currently sharing their screen — drives
  /// whether the drawing toolbar is shown over the video. Drawing on top
  /// of a plain camera feed isn't useful; we only enable annotations
  /// when there's a screen to mark up.
  final bool isSharingScreen;

  @override
  State<_PeerVideoTile> createState() => _PeerVideoTileState();
}

class _PeerVideoTileState extends State<_PeerVideoTile>
    with SingleTickerProviderStateMixin {
  String? _name;
  String? _photo;
  bool _hasVideo = false;
  bool _isSpeaking = false;
  Timer? _videoCheck;
  Timer? _audioPoll;
  late final AnimationController _pulseCtrl;

  // audioLevel above this counts as "talking". WebRTC reports background
  // noise around 0.005–0.02 so 0.05 is a comfortable threshold that
  // catches actual speech without flickering on ambient noise.
  static const double _speakThreshold = 0.05;

  @override
  void initState() {
    super.initState();
    // Seed from the launcher so the tile already shows something while
    // the client lookup is in flight.
    _name = (widget.initialName?.trim().isNotEmpty == true)
        ? widget.initialName!.trim()
        : null;
    _photo = (widget.initialPhoto?.trim().isNotEmpty == true)
        ? widget.initialPhoto!.trim()
        : null;
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
    _loadPeer();
    // Probe the stream every 500ms — RTCVideoRenderer doesn't expose a
    // "track changed" hook, and replaceTrack swaps the source without
    // firing onTrack on the receiver, so we poll the underlying stream
    // for active video tracks.
    _checkVideo();
    _videoCheck =
        Timer.periodic(const Duration(milliseconds: 500), (_) => _checkVideo());
    // Poll the peer's audio level every 200ms so we can pulse the avatar
    // when they're actually speaking (skipped when meshService isn't
    // available — e.g. unit-test stubs).
    if (widget.meshService != null) {
      _audioPoll = Timer.periodic(
        const Duration(milliseconds: 200),
        (_) => _pollAudioLevel(),
      );
    }
  }

  Future<void> _pollAudioLevel() async {
    try {
      final lvl = await widget.meshService.peerAudioLevel(widget.peerId)
          as double;
      final speaking = lvl >= _speakThreshold;
      if (speaking != _isSpeaking && mounted) {
        setState(() => _isSpeaking = speaking);
      }
    } catch (_) {/* ignore — peer might be tearing down */}
  }

  void _checkVideo() {
    final stream = widget.renderer.srcObject;
    final hasVid = stream != null &&
        stream.getVideoTracks().any((t) => t.enabled);
    if (hasVid != _hasVideo && mounted) {
      setState(() => _hasVideo = hasVid);
    }
  }

  Future<void> _loadPeer() async {
    try {
      final res = await Supabase.instance.client
          .from('client')
          .select('first_name, last_name, profile_url, photo_id')
          .eq('id', widget.peerId)
          .maybeSingle();
      if (res == null || !mounted) return;
      final first = (res['first_name'] ?? '').toString().trim();
      final last = (res['last_name'] ?? '').toString().trim();
      final pu = res['profile_url']?.toString().trim();
      final pid = res['photo_id']?.toString().trim();
      final raw = (pu != null && pu.isNotEmpty)
          ? pu
          : (pid != null && pid.isNotEmpty ? pid : null);
      String? photo;
      if (raw != null) {
        if (raw.startsWith('http')) {
          photo = raw;
        } else {
          final path =
              raw.contains('/') ? raw : '${widget.peerId}/$raw';
          try {
            photo = Supabase.instance.client.storage
                .from('client')
                .getPublicUrl(path);
          } catch (_) {/* leave photo null → letter fallback */}
        }
      }
      if (!mounted) return;
      setState(() {
        final fullName = '$first $last'.trim();
        // Don't clobber seeded values when the DB returns empty fields —
        // the launcher's data is better than nothing.
        if (fullName.isNotEmpty) _name = fullName;
        if (photo != null && photo.isNotEmpty) _photo = photo;
      });
    } catch (e) {
      debugPrint('[_PeerVideoTile] load failed: $e');
    }
  }

  @override
  void dispose() {
    _videoCheck?.cancel();
    _audioPoll?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayName = _name ?? 'Peer ${widget.peerId}';
    // Always render InteractiveRemoteView underneath so the drawing
    // toolbar (lápiz / fijar / borrar) is visible from the moment the
    // call starts — even on audio calls or while waiting for the peer
    // to enable their camera. When there's no video, an avatar overlay
    // sits on top of the (empty) RTCVideoView with IgnorePointer so
    // taps still reach the toolbar underneath.
    return Container(
      color: CkBnk.bnk2,
      child: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveRemoteView(
            renderer: widget.renderer,
            label: displayName,
            conversationId: widget.conversationId,
            myClientId: widget.myClientId,
            // Without this the annotation canvas mounted alright but never
            // knew when the underlying renderer flipped from camera frames
            // to screen-share frames, so the user could only mark up the
            // camera tile. Forwarding the flag also auto-engages draw-mode
            // (see InteractiveRemoteView.didUpdateWidget) the moment the
            // peer starts sharing.
            isSharingScreen: widget.isSharingScreen,
          ),
          if (!_hasVideo)
            IgnorePointer(
              child: Container(
                color: CkBnk.bnk2,
                child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Stack the avatar circle with two expanding pulse rings that
            // grow + fade when the peer is speaking. The rings are
            // anchored to the same center via SizedBox(width:140) so the
            // layout doesn't reflow while pulsing.
            SizedBox(
              width: 140,
              height: 140,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (_isSpeaking) ..._buildSpeakingRings(),
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [CkColors.info500, CkColors.primary500],
                      ),
                      // A subtle solid green halo while speaking — gives
                      // the static avatar an obvious "live" tint even
                      // before the rings grow into view.
                      border: _isSpeaking
                          ? Border.all(
                              color: CkColors.success500,
                              width: 3,
                            )
                          : null,
                    ),
                    child: ClipOval(
                      child: (_photo != null && _photo!.isNotEmpty)
                          ? CachedNetworkImage(
                              imageUrl: _photo!,
                              fit: BoxFit.cover,
                              // Show the initial WHILE loading instead of
                              // a blank circle — that's the bug that made
                              // the avatar look empty after we resolved
                              // the URL.
                              placeholder: (_, __) =>
                                  _initialFor(displayName),
                              errorWidget: (_, __, ___) =>
                                  _initialFor(displayName),
                            )
                          : _initialFor(displayName),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                displayName,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.neutral0,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Two concentric rings expanding outward and fading out. Phase-shifted
  /// so the second ring trails the first by half a cycle for a steady
  /// "wave" feel, like WhatsApp's speaking indicator.
  List<Widget> _buildSpeakingRings() {
    return [
      _SpeakingRing(controller: _pulseCtrl, phase: 0.0),
      _SpeakingRing(controller: _pulseCtrl, phase: 0.5),
    ];
  }

  Widget _initialFor(String name) {
    return Center(
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: CkColors.neutral0,
          fontSize: 36,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// Lightweight tile that shows the local camera preview (or an
/// avatar fallback when the camera is off). Used in the 1-on-1 layout
/// when somebody is screen-sharing — without it the user-facing camera
/// disappeared during a screen share, making the screen feel
/// disconnected from the conversation.
class _LocalCameraTile extends StatelessWidget {
  const _LocalCameraTile({
    required this.renderer,
    required this.isVideoOn,
    this.preserveAspect = false,
  });

  final RTCVideoRenderer renderer;
  final bool isVideoOn;

  /// When true, render with `Contain` (letterbox to preserve the
  /// source aspect ratio). Used when the local renderer is showing
  /// a screen capture — a 16:9 desktop forced into a portrait phone
  /// tile via Cover stretches the image grotesquely (the distortion
  /// the user reported). For a normal selfie camera Cover stays
  /// the right call: portrait source, portrait tile, no letterbox.
  final bool preserveAspect;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: CkColors.neutral1000,
      child: isVideoOn
          ? RTCVideoView(
              renderer,
              // Don't mirror your own screen capture — only the
              // selfie camera benefits from mirroring.
              mirror: !preserveAspect,
              objectFit: preserveAspect
                  ? RTCVideoViewObjectFit.RTCVideoViewObjectFitContain
                  : RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            )
          : const Center(
              child: Icon(Icons.videocam_off,
                  color: CkColors.white54, size: 36),
            ),
    );
  }
}

/// Discord-style card frame: dark canvas + rounded corners + subtle
/// border. Wraps any tile (remote video, local camera, screen
/// share) so the call layout looks ordered instead of pegged to
/// the screen edges.
class _DiscordCardFrame extends StatelessWidget {
  const _DiscordCardFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: CkBnk.bnk2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: CkColors.neutral0.withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// One ring of the WhatsApp-style "is speaking" indicator. Listens to the
/// shared pulse controller and renders a circle that expands from the
/// avatar's radius outward while fading from semi-opaque to transparent.
/// Two of these are stacked with a half-cycle phase offset for a steady
/// concentric wave.
class _SpeakingRing extends StatelessWidget {
  const _SpeakingRing({
    required this.controller,
    required this.phase,
  });

  final AnimationController controller;
  /// 0.0 → 1.0 phase shift so multiple rings can trail each other.
  final double phase;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) {
        // Wrap the value into [0,1] with the requested phase shift.
        final raw = (controller.value + phase) % 1.0;
        final size = 88.0 + raw * 52.0; // 88 (avatar) → 140 (tile)
        final opacity = (1.0 - raw).clamp(0.0, 1.0);
        return IgnorePointer(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: CkColors.success500.withValues(alpha: opacity),
                width: 3,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// "Voz y video" bottom-sheet shown when the user taps **Más** on the
/// call control bar. Surfaces audio-processing toggles + a manual
/// Luci handoff for businesses.
class _VoiceVideoSheet extends ConsumerStatefulWidget {
  const _VoiceVideoSheet({required this.call});

  final ActiveCall call;

  @override
  ConsumerState<_VoiceVideoSheet> createState() => _VoiceVideoSheetState();
}

class _VoiceVideoSheetState extends ConsumerState<_VoiceVideoSheet> {
  late bool _ptt;
  late bool _ns;
  late bool _ec;
  late bool _agc;
  bool _audioFlagsTouched = false;
  bool _handoffInFlight = false;

  @override
  void initState() {
    super.initState();
    final m = widget.call.meshService;
    _ptt = m.pushToTalkEnabled;
    _ns = m.noiseSuppression;
    _ec = m.echoCancellation;
    _agc = m.autoGainControl;
  }

  void _setAudioFlag(void Function() apply) {
    setState(() {
      apply();
      _audioFlagsTouched = true;
    });
  }

  Future<void> _handoffToLuci() async {
    if (_handoffInFlight) return;
    setState(() => _handoffInFlight = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final api = ref.read(apiClientProvider);
      final res = await api
          .post('/calls/${widget.call.callId}/handoff-to-luci', body: {})
          .timeout(const Duration(seconds: 8));
      final data = res is Map ? res : null;
      final agentId = (data?['luci_agent_id'] as num?)?.toInt();
      final businessId = (data?['business_id'] as num?)?.toInt();
      if (agentId == null || businessId == null) {
        throw Exception('Respuesta inválida del servidor');
      }
      navigator.pop(_audioFlagsTouched);
      final myId = widget.call.myId;
      if (mounted) {
        // ignore: discarded_futures
        GoRouter.of(context).pushReplacement(
          '/luci/test/$agentId/$businessId?autoStart=true'
          '&conversationId=${widget.call.conversationId ?? 0}',
          extra: myId,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _handoffInFlight = false);
        messenger.showSnackBar(
          SnackBar(
            content: Text('No se pudo pasar a Luci: $e'),
            backgroundColor: CkColors.error500,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Show the Luci button only when we're calling a business that
    // could legitimately have a Luci agent. Best-effort UI gate; the
    // backend still hard-validates auto_answer_with_luci + agent.active.
    final receiverIsBusiness = widget.call.receiverId != null &&
        widget.call.receiverId != widget.call.myId;
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: CkColors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Voz y video',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.neutral0,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              const _SheetSectionHeader(label: 'MICRÓFONO'),
              _SheetToggleRow(
                icon: Icons.mic,
                title: 'Push-to-talk',
                subtitle:
                    'Tu mic queda en silencio hasta que mantengas presionado el botón.',
                value: _ptt,
                onChanged: (v) => _setAudioFlag(() {
                  _ptt = v;
                  widget.call.meshService.setPushToTalk(v);
                }),
              ),
              const SizedBox(height: 16),
              const _SheetSectionHeader(label: 'PROCESAMIENTO'),
              _SheetToggleRow(
                icon: Icons.spa_outlined,
                title: 'Reducción de ruido',
                subtitle:
                    'Filtra teclados, fans, conversaciones de fondo. Apaga si vas a cantar o tocar instrumentos.',
                value: _ns,
                onChanged: (v) => _setAudioFlag(() => _ns = v),
              ),
              _SheetToggleRow(
                icon: Icons.refresh,
                title: 'Cancelación de eco',
                subtitle:
                    'Quita el eco que vuelve cuando los altavoces se oyen en tu mic.',
                value: _ec,
                onChanged: (v) => _setAudioFlag(() => _ec = v),
              ),
              _SheetToggleRow(
                icon: Icons.equalizer,
                title: 'Ganancia automática',
                subtitle:
                    'Iguala el volumen de tu voz. Apaga si compartes audio del sistema (suele bombear).',
                value: _agc,
                onChanged: (v) => _setAudioFlag(() => _agc = v),
              ),
              if (receiverIsBusiness) ...[
                const SizedBox(height: 22),
                const _SheetSectionHeader(label: 'ASISTENTE'),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: _handoffInFlight
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: CkColors.neutral0,
                            ),
                          )
                        : const Icon(Icons.smart_toy_outlined),
                    label: Text(
                      _handoffInFlight
                          ? 'Pasando llamada…'
                          : 'Que Luci tome la llamada',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: _handoffInFlight ? null : _handoffToLuci,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CkColors.secondary600,
                      foregroundColor: CkColors.neutral0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () {
                    widget.call.meshService.noiseSuppression = _ns;
                    widget.call.meshService.echoCancellation = _ec;
                    widget.call.meshService.autoGainControl = _agc;
                    Navigator.of(context).pop(_audioFlagsTouched);
                  },
                  child: Text(
                    'Listo',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetSectionHeader extends StatelessWidget {
  const _SheetSectionHeader({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        label,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: CkColors.neutral0.withValues(alpha: 0.45),
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.4,
        ),
      ),
    );
  }
}

class _SheetToggleRow extends StatelessWidget {
  const _SheetToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: CkColors.white70, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0.withValues(alpha: 0.55),
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: CkColors.success500,
            activeTrackColor: CkColors.success500.withValues(alpha: 0.45),
            inactiveThumbColor: CkColors.white54,
            inactiveTrackColor: CkColors.white12,
          ),
        ],
      ),
    );
  }
}

/// One floating-reaction record. Spawn timestamp + per-instance
/// drift targets give each emoji its own "lane" so spammed reactions
/// don't stack on top of each other.
class _FloatingReaction {
  _FloatingReaction({required this.id, required this.emoji})
      : spawnedAt = DateTime.now(),
        startDx = (_rand.nextDouble() - 0.5) * 180,
        endDx = (_rand.nextDouble() - 0.5) * 280;

  final int id;
  final String emoji;
  final DateTime spawnedAt;
  final double startDx;
  final double endDx;

  static final _rand = math.Random();
}

/// Animates a single emoji from near the bottom upward with a
/// slight horizontal drift + wobble, popping in at spawn and fading
/// at the top. Single controller per widget; disposes automatically
/// when the parent's `_reactions` list drops the entry.
class _FloatingReactionView extends StatefulWidget {
  const _FloatingReactionView({super.key, required this.reaction});

  final _FloatingReaction reaction;

  @override
  State<_FloatingReactionView> createState() => _FloatingReactionViewState();
}

class _FloatingReactionViewState extends State<_FloatingReactionView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..forward();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final h = media.size.height;
    final w = media.size.width;
    return AnimatedBuilder(
      animation: _ctl,
      builder: (context, _) {
        final t = _ctl.value;
        // Bottom anchor goes UP as t grows. 110 px clears the
        // controls bar so the emoji starts visible.
        final bottom = 110 + (h * 0.55) * Curves.easeOutQuad.transform(t);
        // Horizontal: lerp between startDx and endDx with a sine
        // wobble so the path doesn't feel mechanical.
        final wobble = math.sin(t * math.pi * 2) * 12;
        final dx = widget.reaction.startDx +
            (widget.reaction.endDx - widget.reaction.startDx) * t +
            wobble;
        // Pop-in scale: 0.4 → 1.2 → 1.0 in the first 240 ms.
        final scale = t < 0.12
            ? 0.4 + (t / 0.12) * 0.8
            : (t < 0.24 ? 1.2 - ((t - 0.12) / 0.12) * 0.2 : 1.0);
        final opacity = t < 0.7
            ? 1.0
            : math.max(0.0, 1.0 - (t - 0.7) / 0.3);
        return Positioned(
          left: w / 2 - 24 + dx,
          bottom: bottom,
          child: Opacity(
            opacity: opacity,
            child: Transform.scale(
              scale: scale,
              child: Text(
                widget.reaction.emoji,
                style: const TextStyle(fontSize: 44),
              ),
            ),
          ),
        );
      },
    );
  }
}
