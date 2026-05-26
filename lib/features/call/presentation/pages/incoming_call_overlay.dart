import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../providers/call_signaling_provider.dart';
import '../providers/ringtone_provider.dart';
import 'package:connek_frontend/routes/app_router.dart';
import '../../../../features/auth/providers/user_mode_provider.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../office/providers/luci_provider.dart';
import 'package:connek_frontend/core/push/callkit_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class IncomingCallOverlay extends ConsumerStatefulWidget {
  final Widget child;
  const IncomingCallOverlay({super.key, required this.child});

  @override
  ConsumerState<IncomingCallOverlay> createState() => _IncomingCallOverlayState();
}

class _IncomingCallOverlayState extends ConsumerState<IncomingCallOverlay> {
  StreamSubscription<CallkitAccepted>? _callkitAcceptedSub;
  StreamSubscription<CallkitRejected>? _callkitRejectedSub;

  @override
  void initState() {
    super.initState();
    // When the user accepts/rejects from the NATIVE CallKit UI (i.e. while
    // the app was backgrounded), we still need to clear the in-app signaling
    // state. Otherwise when they return to the app the fullscreen overlay
    // would still be showing on top of the call screen.
    _callkitAcceptedSub =
        CallkitService.instance.onAccepted.listen((_) {
      if (!mounted) return;
      ref.read(ringtoneProvider).stop();
      ref.read(callSignalingProvider.notifier).clear();
    });
    _callkitRejectedSub =
        CallkitService.instance.onRejected.listen((_) {
      if (!mounted) return;
      ref.read(ringtoneProvider).stop();
      ref.read(callSignalingProvider.notifier).clear();
    });
  }

  @override
  void dispose() {
    _callkitAcceptedSub?.cancel();
    _callkitRejectedSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Listen for state changes to handle ringtone side-effects via global provider
    ref.listen(callSignalingProvider, (prev, next) {
      final ringtone = ref.read(ringtoneProvider);
      if (next != null && prev == null) {
        // ALWAYS raise the native CallKit / flutter_callkit_incoming UI.
        // We used to gate this on `WidgetsBinding.lifecycleState` ("only do
        // it if backgrounded"), but that detection turned out to be
        // unreliable — devices reported `resumed` even with the app
        // minimized after a hot restart, so the listener took the in-app
        // branch and the receiver only heard a ringtone with no buttons
        // to answer. Native CallKit handles both cases (foreground +
        // background) cleanly: in foreground it's a heads-up next to the
        // in-app overlay; in background it's the full-screen takeover.
        // CallKit plays its own ringtone, so we deliberately skip
        // playIncoming() here to avoid two ringtones competing.
        debugPrint('📞 [IncomingCallOverlay] incoming → CallKit.showIncoming(${next.callId})');
        // ignore: unawaited_futures
        CallkitService.instance.showIncoming(
          callId: next.callId,
          callerName: next.callerName,
          isVideo: next.isVideo,
          callerImage: next.callerImage,
          callerId: next.callerId,
          conversationId: next.conversationId,
        );
        // Keep the in-app ringtone as a foreground fallback ONLY when the
        // app is clearly visible. If lifecycle is null/unknown we err on
        // the side of letting CallKit's ringtone be the only one — better
        // than two simultaneous rings.
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (lifecycle == AppLifecycleState.resumed) {
          ringtone.playIncoming(next.callId);
        }
      } else if (next == null && prev != null) {
        debugPrint('📞 [IncomingCallOverlay] Signaling TRIGGER: stop()');
        ringtone.stop();
        // Dismiss any native UI we may have raised. Safe to call even when
        // CallKit wasn't shown — the plugin no-ops on unknown UUIDs.
        // ignore: unawaited_futures
        CallkitService.instance.endCall(prev.callId);
      }
    });

    final incomingCall = ref.watch(callSignalingProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Only the empresario sees the "Luci atiende" toggle — clients answer
    // calls themselves, no AI voicemail option for them.
    final isBusinessMode = ref.watch(userModeProvider);
    final myBusinessId = ref.watch(businessIdProvider);

    Future<void> acceptCall() async {
      await ref.read(ringtoneProvider).stop();
      ref.read(callSignalingProvider.notifier).clear();
      final contextForNav = rootNavigatorKey.currentContext;
      if (contextForNav == null) return;
      GoRouter.of(contextForNav).push(
        '/call/${incomingCall!.callId}?isVideo=${incomingCall.isVideo}&isCaller=false${incomingCall.callerId != null ? '&receiverId=${incomingCall.callerId}' : ''}',
        extra: {
          'name': incomingCall.callerName,
          'image': incomingCall.callerImage,
          'conversationId': incomingCall.conversationId,
        },
      );
    }

    // Empresario delegates the call to Luci. We don't navigate the empresario
    // anywhere — they just hand off and stay where they were. The caller's
    // app receives the `luci_takeover` broadcast on the call's signaling
    // channel and pivots from WebRTC → Luci voice session.
    //
    // Returns null on success, or a Spanish error string the overlay can
    // surface inline. Snackbars get hidden behind the fullscreen overlay so
    // we can't rely on them for error feedback here.
    Future<String?> handoffToLuci() async {
      if (incomingCall == null) return 'No hay llamada activa.';
      debugPrint('🤖 [LuciHandoff] start. businessId=$myBusinessId '
          'callId=${incomingCall.callId}');
      try {
        if (myBusinessId == null) {
          debugPrint('🤖 [LuciHandoff] aborting: businessIdProvider returned null');
          return 'Cambia a modo empresario para delegar a Luci.';
        }
        // Look up the empresario's Luci agent. Tapping the Luci button on
        // the incoming-call screen IS the activation gesture — same pattern
        // as Greg in the chat input. So we accept any configured agent and
        // flip `active=true` if it isn't already, instead of forcing the
        // user to bounce to Office and toggle it manually.
        final supabase = Supabase.instance.client;
        debugPrint('🤖 [LuciHandoff] querying luci_agents...');
        final agentRow = await supabase
            .from('luci_agents')
            .select('id, active, voice_id')
            .eq('business_id', myBusinessId)
            .maybeSingle();
        debugPrint('🤖 [LuciHandoff] agentRow=$agentRow');
        final agentId = (agentRow?['id'] as num?)?.toInt();
        if (agentId == null) {
          return 'Configura Luci antes de delegar la llamada.';
        }
        // Auto-activate if needed. The backend's `/luci/sessions` rejects
        // sessions for inactive agents (luci.py:716), so if we don't flip
        // this the client lands on LuciTestCallPage and gets a 403 the
        // moment it tries to start the session — invisible to the
        // empresario who already bowed out.
        if (agentRow?['active'] != true) {
          debugPrint('🤖 [LuciHandoff] agent inactive — activating in DB');
          try {
            await supabase
                .from('luci_agents')
                .update({'active': true})
                .eq('id', agentId);
          } catch (e) {
            debugPrint('🤖 [LuciHandoff] activate failed: $e');
            return 'No se pudo activar Luci: $e';
          }
        }
        // Force a female voice on Luci. The default `voice_id` ends up
        // sounding masculine on some agents (likely cloned/legacy), and
        // the product expectation is "Luci = female receptionist". We
        // pin to ElevenLabs `Sarah` (EXAVITQu4vr4xnSDxMaL) — same default
        // the backend falls back to in luci.py:609. If we change the
        // voice_id we must also re-sync the agent on ElevenLabs side,
        // because the conversational agent there caches its voice config
        // until the next sync.
        const femaleVoiceId = 'EXAVITQu4vr4xnSDxMaL';
        final currentVoice = agentRow?['voice_id'] as String?;
        if (currentVoice != femaleVoiceId) {
          debugPrint(
              '🤖 [LuciHandoff] voice_id=$currentVoice → updating to $femaleVoiceId');
          try {
            await supabase
                .from('luci_agents')
                .update({'voice_id': femaleVoiceId})
                .eq('id', agentId);
            // Fire-and-forget the ElevenLabs re-sync. It can take 1-2 s
            // on cold path; awaiting it would slow the broadcast and
            // make the empresario tap feel laggy. The backend session
            // endpoint also auto-syncs on first miss, so this is a
            // best-effort warm-up.
            // ignore: unawaited_futures
            ref.read(luciServiceProvider).syncToElevenLabs(agentId);
          } catch (e) {
            debugPrint('🤖 [LuciHandoff] voice update/sync failed: $e');
            // Don't bail — better to deliver the call with the old voice
            // than to leave the caller stuck on "Conectando…".
          }
        }

        // Broadcast the handoff on the call's signaling channel. We
        // subscribe transiently — the caller's CallService is already on
        // this channel and picks it up via its `luci_takeover` listener.
        final ch = supabase.channel('call:${incomingCall.callId}');
        final subscribed = Completer<void>();
        ch.subscribe((status, [error]) {
          debugPrint('🤖 [LuciHandoff] channel status=$status error=$error');
          if (status == RealtimeSubscribeStatus.subscribed &&
              !subscribed.isCompleted) {
            subscribed.complete();
          } else if (error != null && !subscribed.isCompleted) {
            subscribed.completeError(error);
          }
        });
        // Bail loudly if Realtime never connects — silent failures are
        // exactly what made the user think the button was broken.
        try {
          await subscribed.future
              .timeout(const Duration(seconds: 4));
        } catch (e) {
          debugPrint('🤖 [LuciHandoff] subscribe timed out / failed: $e');
          await supabase.removeChannel(ch);
          return 'No se pudo conectar a la señalización. Reintenta.';
        }
        debugPrint('🤖 [LuciHandoff] subscribed. Sending broadcast...');
        await ch.sendBroadcastMessage(
          event: 'luci_takeover',
          payload: {
            'luci_agent_id': agentId,
            'business_id': myBusinessId,
          },
        );
        debugPrint('🤖 [LuciHandoff] broadcast sent. Cleaning up...');
        await Future<void>.delayed(const Duration(milliseconds: 250));
        await supabase.removeChannel(ch);

        await ref.read(ringtoneProvider).stop();
        ref.read(callSignalingProvider.notifier).clear();
        debugPrint('🤖 [LuciHandoff] done.');
        return null;
      } catch (e, st) {
        debugPrint('❌ [LuciHandoff] $e\n$st');
        return 'No se pudo delegar a Luci: $e';
      }
    }

    return Stack(
      children: [
        widget.child,
        if (incomingCall != null)
          Positioned.fill(
            child: _FullscreenIncomingCall(
              call: incomingCall,
              isDark: isDark,
              isBusinessMode: isBusinessMode,
              onAccept: acceptCall,
              onAcceptWithLuci: handoffToLuci,
              onDecline: () async {
                await ref.read(ringtoneProvider).stop();
                // Notify the caller on the signaling channel
                final supabase = Supabase.instance.client;
                final signalChannel =
                    supabase.channel('call:${incomingCall.callId}');
                signalChannel.subscribe((status, [error]) {
                  if (status == RealtimeSubscribeStatus.subscribed) {
                    signalChannel.sendBroadcastMessage(
                        event: 'hangup', payload: {});
                    Future.delayed(const Duration(milliseconds: 200),
                        () => supabase.removeChannel(signalChannel));
                  }
                });

                ref
                    .read(callSignalingProvider.notifier)
                    .rejectCall(incomingCall.callId);
              },
            ),
          ),
      ],
    );
  }
}

class _FullscreenIncomingCall extends StatefulWidget {
  final IncomingCall call;
  final bool isDark;
  final bool isBusinessMode;
  final VoidCallback onAccept;
  /// Returns null on success, or an error string to show inline. Async
  /// because the handoff makes a DB query + Realtime broadcast.
  final Future<String?> Function() onAcceptWithLuci;
  final VoidCallback onDecline;

  const _FullscreenIncomingCall({
    required this.call,
    required this.isDark,
    required this.isBusinessMode,
    required this.onAccept,
    required this.onAcceptWithLuci,
    required this.onDecline,
  });

  @override
  State<_FullscreenIncomingCall> createState() => _FullscreenIncomingCallState();
}

class _FullscreenIncomingCallState extends State<_FullscreenIncomingCall> with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  // Visual feedback for Luci tap: ring lights up while the handoff is in
  // flight (DB lookup + Realtime broadcast). On error, `_luciError` shows
  // an inline banner — snackbars get covered by this fullscreen overlay so
  // they're useless for surfacing failures.
  bool _luciActive = false;
  bool _luciBusy = false;
  String? _luciError;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CkColors.neutral1000,
      child: Stack(
        children: [
          // 1. Background Image with Blur
          Positioned.fill(
            child: widget.call.callerImage != null && widget.call.callerImage!.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: widget.call.callerImage!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => const _GradientPlaceholder(),
                  )
                : const _GradientPlaceholder(),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
              child: Container(color: CkColors.neutral1000.withValues(alpha: 0.4)),
            ),
          ),

          // 2. Content
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Column(
                children: [
                  const SizedBox(height: 60),
                  // Avatar with pulse
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      ScaleTransition(
                        scale: Tween(begin: 1.0, end: 1.2).animate(
                          CurvedAnimation(parent: _pulseController, curve: Curves.easeOut),
                        ),
                        child: Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: CkColors.white24, width: 2),
                          ),
                        ),
                      ),
                      Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: CkColors.black26,
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: widget.call.callerImage != null && widget.call.callerImage!.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: widget.call.callerImage!,
                                  fit: BoxFit.cover,
                                )
                              : Container(
                                  color: CkColors.primary500,
                                  child: const Icon(HugeIcons.strokeRoundedUser, color: CkColors.neutral0, size: 60),
                                ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  // Caller Info
                  Text(
                    widget.call.callerName,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: BoxDecoration(
                      color: CkColors.neutral0.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          widget.call.isVideo ? HugeIcons.strokeRoundedVideo01 : HugeIcons.strokeRoundedCall,
                          color: CkColors.white70,
                          size: 14,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          widget.call.isVideo ? 'VIDEOLLAMADA ENTRANTE' : 'LLAMADA DE AUDIO ENTRANTE',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: CkColors.white70,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  const Spacer(),

                  // Inline error banner for the Luci handoff. Snackbars get
                  // hidden behind this fullscreen overlay, so failures
                  // (no agent configured, Realtime connect timeout, …) need
                  // to live inside the overlay itself.
                  if (_luciError != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: CkColors.error500.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: CkColors.error500
                                .withValues(alpha: 0.6),
                          ),
                        ),
                        child: Text(
                          _luciError!,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: CkColors.neutral0,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),

                  // Actions
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _CallActionButton(
                        icon: HugeIcons.strokeRoundedCallEnd01,
                        label: 'Rechazar',
                        color: CkColors.error500,
                        onTap: widget.onDecline,
                      ),
                      // Luci voicemail toggle — empresario only. Gray ring by
                      // default; tapping lights up the gradient ring and
                      // hands the call off to Luci as the responder.
                      if (widget.isBusinessMode)
                        _LuciAcceptButton(
                          active: _luciActive,
                          busy: _luciBusy,
                          onTap: () async {
                            if (_luciBusy) return;
                            setState(() {
                              _luciActive = true;
                              _luciBusy = true;
                              _luciError = null;
                            });
                            final err = await widget.onAcceptWithLuci();
                            if (!mounted) return;
                            if (err != null) {
                              setState(() {
                                _luciActive = false;
                                _luciBusy = false;
                                _luciError = err;
                              });
                            }
                            // On success the parent overlay clears the
                            // incoming call, which unmounts this widget —
                            // no need to reset state here.
                          },
                        ),
                      _CallActionButton(
                        icon: widget.call.isVideo ? HugeIcons.strokeRoundedVideo01 : HugeIcons.strokeRoundedCall,
                        label: 'Contestar',
                        color: CkColors.success500,
                        onTap: widget.onAccept,
                      ),
                    ],
                  ),
                  const SizedBox(height: 60),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CallActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _CallActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.4),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Icon(icon, color: CkColors.neutral0, size: 32),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: CkColors.white70,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Luci voicemail toggle that lives between Rechazar and Contestar on the
/// incoming-call screen. Visually mirrors the Greg toggle in the chat input:
/// gray + desaturated when off, Instagram-style sweep gradient ring + full
/// colour when on. Tapping lights it up and auto-answers the call with Luci
/// as the responder.
class _LuciAcceptButton extends StatelessWidget {
  final bool active;
  final bool busy;
  final VoidCallback onTap;

  const _LuciAcceptButton({
    required this.active,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: busy ? null : onTap,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 76,
            height: 76,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: active
                  ? const SweepGradient(
                      colors: [
                        CkColors.warning500, // amber
                        CkColors.error500, // red
                        CkColors.secondary500, // pink
                        CkColors.secondary500, // purple
                        CkColors.warning500, // wrap back to amber
                      ],
                    )
                  : null,
              color: active ? null : CkColors.neutral0.withValues(alpha: 0.25),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: CkColors.secondary500.withValues(alpha: 0.45),
                        blurRadius: 20,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: CkColors.neutral0,
              ),
              padding: const EdgeInsets.all(2),
              child: ClipOval(
                child: ColorFiltered(
                  colorFilter: active
                      ? const ColorFilter.mode(
                          Colors.transparent,
                          BlendMode.dst,
                        )
                      : const ColorFilter.matrix(<double>[
                          // Standard luminance-preserving desaturation.
                          0.2126, 0.7152, 0.0722, 0, 0,
                          0.2126, 0.7152, 0.0722, 0, 0,
                          0.2126, 0.7152, 0.0722, 0, 0,
                          0,      0,      0,      1, 0,
                        ]),
                  child: Image.asset(
                    'assets/luci.jpeg',
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
          ),
              if (busy)
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: CkColors.black45,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(CkColors.neutral0),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          busy ? 'Conectando…' : 'Luci',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: CkColors.white70,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _GradientPlaceholder extends StatelessWidget {
  const _GradientPlaceholder();
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [CkColors.neutral800, CkColors.neutral900],
        ),
      ),
    );
  }
}

