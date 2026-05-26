import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' show Helper;
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../../core/utils/audio/pcm_player.dart';
import '../../../../core/utils/mic/mic_stream.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Pantalla de llamada cuando Luci atiende como asistente del negocio.
///
/// Diseñada para que el cliente externo NO sepa (o sepa con discreción)
/// que está hablando con una IA. El avatar grande es el del negocio,
/// el nombre es el del negocio, un badge sutil "Asistente" lo declara
/// honestamente sin romper la inmersión. La voz que escucha es Luci
/// vía ElevenLabs ConvAI; el system_prompt está afinado en el backend
/// (`sync_agent_to_elevenlabs`) para sonar humana.
///
/// Pipeline:
///   1. Recibe `signedUrl` ya minteado por el backend en
///      `/calls/start` (cuando el receiver business tiene
///      `auto_answer_with_luci=TRUE`).
///   2. Conecta WebSocketChannel a ElevenLabs.
///   3. Mic 16 kHz PCM → WS; agent audio PCM → speaker via PcmPlayer.
///   4. ElevenLabs decide cuándo colgar — el prompt le enseña a usar
///      `end_call` después de despedirse. La WS responde
///      `conversation_ended` y este widget se auto-pop'ea.
///
/// Distinta de `LuciTestCallPage`: aquella es la pantalla "test" del
/// empresario en la oficina. Esta es para el cliente externo.
class LuciCallPage extends ConsumerStatefulWidget {
  const LuciCallPage({
    super.key,
    required this.callId,
    required this.signedUrl,
    required this.businessName,
    this.businessAvatar,
    this.agentName,
    this.sessionId,
    this.conversationId,
    this.isVideo = false,
  });

  final String callId;
  final String signedUrl;
  final String businessName;
  final String? businessAvatar;
  final String? agentName;
  final int? sessionId;
  final int? conversationId;
  final bool isVideo;

  @override
  ConsumerState<LuciCallPage> createState() => _LuciCallPageState();
}

enum _LuciCallStatus { connecting, active, ending, ended }

class _LuciCallPageState extends ConsumerState<LuciCallPage>
    with TickerProviderStateMixin {
  _LuciCallStatus _status = _LuciCallStatus.connecting;
  WebSocketChannel? _channel;
  StreamSubscription? _wsSub;

  StreamSubscription<Uint8List>? _micSub;
  bool _isMicMuted = false;
  bool _isSpeakerOn = true;

  final PcmPlayer _pcmPlayer = PcmPlayer();
  Timer? _speakingDebounce;
  bool _isAgentSpeaking = false;
  int _skipMicChunks = 0;

  Timer? _elapsedTimer;
  int _elapsedSeconds = 0;
  bool _endedByUser = false;
  bool _pendingEndAfterAudio = false;

  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (widget.signedUrl.isEmpty) {
      debugPrint('❌ [LuciCallPage] signedUrl vacío — back-end devolvió '
          'handoff sin URL. Abort.');
      _showError('No se pudo obtener la URL de conexión.');
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    debugPrint('➡️ [LuciCallPage] _start business=${widget.businessName} '
        'callId=${widget.callId} hasSigned=${widget.signedUrl.isNotEmpty}');
    try {
      // Order matters on iOS:
      //   1. hasMicPermission triggers flutter_sound to set
      //      AVAudioSession to .playAndRecord, otherwise the
      //      PcmPlayer's openStream below would set .playback only
      //      and the mic wouldn't capture later.
      //   2. openStream the PcmPlayer with the session already at
      //      playAndRecord (no reconfig race).
      //   3. Connect WS (synchronous handshake; no audio yet).
      //   4. Start mic stream — flutter_sound starts recording into
      //      the same session.
      //   5. Re-apply speaker routing AFTER mic starts. flutter_sound
      //      can flip the speaker route to earpiece on iOS when it
      //      opens the recorder; without re-apply you get silent
      //      output even though Luci is sending audio.
      debugPrint('➡️ [LuciCallPage] start step 1: mic permission');
      final hasMic = await hasMicPermission();
      if (!hasMic) {
        _showError('Permiso de micrófono requerido.');
        if (mounted) Navigator.of(context).maybePop();
        return;
      }
      debugPrint('➡️ [LuciCallPage] start step 2: open PCM player');
      await _pcmPlayer.openStream(sampleRate: 16000);
      debugPrint('➡️ [LuciCallPage] start step 3: connect WS');
      await _connectWebSocket(widget.signedUrl);
      debugPrint('➡️ [LuciCallPage] start step 4: start mic');
      await _startMicStream();
      // flutter_sound reconfigures the iOS session when it opens —
      // wait for the reconfig to settle, then put the route back to
      // speaker so the user can hear Luci.
      Future.delayed(const Duration(milliseconds: 300), () async {
        try {
          if (!kIsWeb) await Helper.setSpeakerphoneOn(_isSpeakerOn);
          debugPrint('✅ [LuciCallPage] speaker route applied: $_isSpeakerOn');
        } catch (e) {
          debugPrint('⚠️ [LuciCallPage] speaker apply failed: $e');
        }
      });
      if (!mounted) return;
      setState(() => _status = _LuciCallStatus.active);
      _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _elapsedSeconds++);
      });
      debugPrint('✅ [LuciCallPage] all started');
    } catch (e, st) {
      debugPrint('❌ [LuciCallPage] start failed: $e\n$st');
      _showError('No se pudo conectar con la asistente: $e');
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  Future<void> _connectWebSocket(String url) async {
    final finalUrl = url.contains('?')
        ? '$url&agent_output_audio_format=pcm_16000'
        : '$url?agent_output_audio_format=pcm_16000';
    _channel = WebSocketChannel.connect(Uri.parse(finalUrl));
    _wsSub = _channel!.stream.listen(
      _handleWsMessage,
      onError: (e) {
        debugPrint('❌ [LuciCallPage WS] error: $e');
        if (!_endedByUser && mounted) _endCall();
      },
      onDone: () {
        debugPrint('⚠️ [LuciCallPage WS] closed (endedByUser=$_endedByUser)');
        if (!_endedByUser && mounted) _endCall();
      },
    );
    debugPrint('✅ [LuciCallPage] WS connected to ElevenLabs');
    // Override audio formats. The agent's prompt + first message come
    // from the synced ElevenLabs config (see luci.py sync_agent_to_
    // elevenlabs) so we don't override them here — that would lose
    // the business-specific training.
    final handshake = {
      'type': 'conversation_initiation_client_data',
      'conversation_config_override': {
        'asr': {'user_input_audio_format': 'pcm_16000'},
        'tts': {'agent_output_audio_format': 'pcm_16000'},
      },
    };
    _channel!.sink.add(json.encode(handshake));
  }

  Future<void> _startMicStream() async {
    final micStream = getMicStream(sampleRate: 16000);
    _micSub = micStream.listen((chunk) {
      // Echo prevention: silence mic while agent talks (and a brief
      // tail after) so the agent doesn't transcribe its own voice.
      final isSpeaking = _isAgentSpeaking || _speakingDebounce?.isActive == true;
      if (isSpeaking) return;
      if (_skipMicChunks > 0) {
        _skipMicChunks--;
        return;
      }
      if (_isMicMuted || _channel == null || _status != _LuciCallStatus.active) {
        return;
      }
      try {
        final b64 = base64.encode(chunk);
        _channel!.sink.add(json.encode({
          'type': 'user_audio_chunk',
          'user_audio_chunk': b64,
        }));
      } catch (e) {
        debugPrint('❌ [LuciCallPage] mic send failed: $e');
      }
    });
  }

  Future<void> _handleWsMessage(dynamic raw) async {
    if (_status == _LuciCallStatus.ending ||
        _status == _LuciCallStatus.ended) {
      return;
    }
    try {
      final data = json.decode(raw as String) as Map<String, dynamic>;
      final type = data['type'] as String?;
      switch (type) {
        case 'audio':
          final b64 = data['audio_event']?['audio_base_64'] as String?;
          if (b64 != null && _pcmPlayer.isOpen) {
            // Defensive speaker reapply (rate-limited inside).
            // ignore: discarded_futures
            _ensureSpeakerRoute();
            await _pcmPlayer.feed(base64.decode(b64));
            if (!_isAgentSpeaking) {
              if (mounted) setState(() => _isAgentSpeaking = true);
            }
            // Tail timer: when agent stops streaming for ~1.8 s on
            // speaker (reflections take longer to die out) or 500 ms
            // on earpiece, we consider the agent done speaking and
            // re-enable the mic.
            final debounceMs = _isSpeakerOn ? 1800 : 500;
            _speakingDebounce?.cancel();
            _speakingDebounce = Timer(
              Duration(milliseconds: debounceMs),
              _onAgentDone,
            );
          }
          break;
        case 'interruption':
          // The agent is paying attention to the client — flush its
          // own pending audio so it doesn't keep talking over them.
          _speakingDebounce?.cancel();
          if (_pcmPlayer.isOpen) {
            try {
              await _pcmPlayer.flushQueue();
            } catch (_) {}
          }
          if (mounted) setState(() => _isAgentSpeaking = false);
          _skipMicChunks = _isSpeakerOn ? 20 : 8;
          break;
        case 'conversation_ended':
          // Agent decided to hang up (after saying goodbye). Wait
          // for the goodbye audio to finish before tearing down so
          // the last word doesn't get cut off.
          if (_isAgentSpeaking || _speakingDebounce?.isActive == true) {
            _pendingEndAfterAudio = true;
          } else {
            Future.delayed(
              const Duration(milliseconds: 400),
              () {
                if (mounted && _status == _LuciCallStatus.active) _endCall();
              },
            );
          }
          break;
        case 'ping':
          final eventId = (data['ping_event'] as Map?)?['event_id'];
          final pong = <String, dynamic>{'type': 'pong'};
          if (eventId != null) pong['event_id'] = eventId;
          _channel?.sink.add(json.encode(pong));
          break;
      }
    } catch (e) {
      debugPrint('⚠️ [LuciCallPage] ws parse failed: $e');
    }
  }

  void _onAgentDone() {
    if (!mounted) return;
    setState(() => _isAgentSpeaking = false);
    if (_pendingEndAfterAudio && _status == _LuciCallStatus.active) {
      _pendingEndAfterAudio = false;
      _endCall();
    }
  }

  Future<void> _toggleMic() async {
    setState(() => _isMicMuted = !_isMicMuted);
  }

  Future<void> _toggleSpeaker() async {
    setState(() => _isSpeakerOn = !_isSpeakerOn);
    try {
      if (!kIsWeb) await Helper.setSpeakerphoneOn(_isSpeakerOn);
    } catch (_) {}
  }

  /// Defensive: iOS resets the audio route in a few situations
  /// (proximity sensor, AirPods plug/unplug, another audio app
  /// stealing focus). On every WS audio chunk we re-assert the
  /// speaker preference if more than 2 s passed since last apply.
  /// Cheap (one platform call) and prevents the silent-Luci bug
  /// where audio is flowing but routed to a disabled output.
  DateTime? _lastSpeakerApply;
  Future<void> _ensureSpeakerRoute() async {
    if (kIsWeb) return;
    final now = DateTime.now();
    if (_lastSpeakerApply != null &&
        now.difference(_lastSpeakerApply!).inMilliseconds < 2000) {
      return;
    }
    _lastSpeakerApply = now;
    try {
      await Helper.setSpeakerphoneOn(_isSpeakerOn);
    } catch (_) {}
  }

  Future<void> _endCall() async {
    if (_status == _LuciCallStatus.ending ||
        _status == _LuciCallStatus.ended) {
      return;
    }
    _endedByUser = true;
    setState(() => _status = _LuciCallStatus.ending);
    try {
      _channel?.sink.close();
    } catch (_) {}
    try {
      await _wsSub?.cancel();
    } catch (_) {}
    try {
      await _micSub?.cancel();
    } catch (_) {}
    try {
      await _pcmPlayer.closeStream();
    } catch (_) {}
    _elapsedTimer?.cancel();
    if (!mounted) return;
    setState(() => _status = _LuciCallStatus.ended);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/chats');
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: CkColors.error500,
      ),
    );
  }

  @override
  void dispose() {
    _channel?.sink.close();
    _wsSub?.cancel();
    _micSub?.cancel();
    _speakingDebounce?.cancel();
    _elapsedTimer?.cancel();
    _pulseController.dispose();
    // ignore: discarded_futures
    _pcmPlayer.closeStream();
    super.dispose();
  }

  String _formatDuration(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final ss = (s % 60).toString().padLeft(2, '0');
    return '$m:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final hasAvatar = (widget.businessAvatar ?? '').isNotEmpty;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Background: blurred business avatar or gradient ─────
          if (hasAvatar)
            Positioned.fill(
              child: ColorFiltered(
                colorFilter: const ColorFilter.mode(
                  CkColors.black54,
                  BlendMode.darken,
                ),
                child: CachedNetworkImage(
                  imageUrl: widget.businessAvatar!,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => const _Gradient(),
                ),
              ),
            )
          else
            const _Gradient(),
          Positioned.fill(
            child: BackdropFilter(
              filter: ColorFilter.mode(
                CkColors.neutral1000.withValues(alpha: 0.55),
                BlendMode.srcOver,
              ),
              child: Container(),
            ),
          ),
          // ── Content ─────────────────────────────────────────────
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  const SizedBox(height: 16),
                  // Top: estado + duración
                  Row(
                    children: [
                      _buildStatusBadge(),
                      const Spacer(),
                      if (_status == _LuciCallStatus.active)
                        Text(
                          _formatDuration(_elapsedSeconds),
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: CkColors.white70,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  // Avatar + nombre del negocio
                  _buildAvatarBlock(hasAvatar),
                  const SizedBox(height: 24),
                  Text(
                    widget.businessName,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  // Badge "Asistente": honestidad sin romper inmersión.
                  // El cliente sabe que habla con la asistente del
                  // negocio (no con el dueño) pero se siente atendido.
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.white10,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          HugeIcons.strokeRoundedSparkles,
                          color: CkColors.white70,
                          size: 14,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Asistente · ${widget.agentName ?? "Luci"}',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: CkColors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  _buildControls(),
                  const SizedBox(height: 36),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge() {
    final (label, color) = switch (_status) {
      _LuciCallStatus.connecting => ('Conectando…', CkColors.warning400),
      _LuciCallStatus.active => ('En llamada', CkColors.success500),
      _LuciCallStatus.ending => ('Finalizando…', CkColors.white60),
      _LuciCallStatus.ended => ('Finalizada', CkColors.white60),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: CkColors.neutral0,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatarBlock(bool hasAvatar) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Pulse ring while the agent is speaking — visible cue that
        // the AI is talking, similar to Siri / Google Assistant.
        if (_isAgentSpeaking)
          ScaleTransition(
            scale: Tween(begin: 1.0, end: 1.18).animate(
              CurvedAnimation(
                parent: _pulseController,
                curve: Curves.easeInOut,
              ),
            ),
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: CkColors.success500.withValues(alpha: 0.55),
                  width: 3,
                ),
              ),
            ),
          ),
        Container(
          width: 160,
          height: 160,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: CkColors.neutral1000.withValues(alpha: 0.4),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: ClipOval(
            child: hasAvatar
                ? CachedNetworkImage(
                    imageUrl: widget.businessAvatar!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => _AvatarFallback(
                      name: widget.businessName,
                    ),
                  )
                : _AvatarFallback(name: widget.businessName),
          ),
        ),
      ],
    );
  }

  Widget _buildControls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _circleButton(
          icon: _isMicMuted ? Icons.mic_off : Icons.mic,
          label: _isMicMuted ? 'Activar' : 'Silenciar',
          color: _isMicMuted
              ? CkColors.neutral0.withValues(alpha: 0.3)
              : CkColors.neutral0.withValues(alpha: 0.18),
          onTap: _toggleMic,
        ),
        _circleButton(
          icon: Icons.call_end,
          label: 'Colgar',
          color: CkColors.error500,
          onTap: _endCall,
          big: true,
        ),
        _circleButton(
          icon: _isSpeakerOn ? Icons.volume_up : Icons.hearing,
          label: 'Altavoz',
          color: _isSpeakerOn
              ? CkColors.neutral0.withValues(alpha: 0.3)
              : CkColors.neutral0.withValues(alpha: 0.18),
          onTap: _toggleSpeaker,
        ),
      ],
    );
  }

  Widget _circleButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    bool big = false,
  }) {
    final size = big ? 76.0 : 60.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: big
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.45),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : null,
            ),
            child: Icon(icon, color: CkColors.neutral0, size: big ? 32 : 24),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: CkColors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _Gradient extends StatelessWidget {
  const _Gradient();
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [CkColors.neutral800, CkColors.neutral900],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }
}

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback({required this.name});
  final String name;
  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      color: CkColors.primary500,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: CkColors.neutral0,
          fontSize: 64,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
