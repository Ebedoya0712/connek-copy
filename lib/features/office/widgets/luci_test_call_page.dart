import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:proximity_sensor/proximity_sensor.dart';
import '../../../core/utils/mic/mic_stream.dart';
import '../../../core/utils/audio/pcm_player.dart';
import '../../../core/ui/componentes/widgets/pdf_preview_page.dart';
import '../../../core/push/local_notifications.dart';
import '../../call/presentation/providers/active_call_provider.dart'
    show luciTakeoverInProgress;
import '../providers/luci_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LuciTestCallPage extends ConsumerStatefulWidget {
  final int agentId;
  final int businessId;
  final int? clientId;
  /// True when this page is opened via the incoming-call Luci takeover.
  /// We auto-start the call instead of showing the "Toca Llamar" idle
  /// screen — the empresario already delegated by tapping the Luci avatar
  /// on the incoming-call overlay; an extra "Llamar" tap on the client's
  /// side would be redundant and confusing.
  final bool autoStart;
  /// Conversation id to land on after the takeover Luci call ends. Set by
  /// the caller's takeover navigation (active_call_provider) so we can
  /// return the user to the exact chat thread they were on, instead of
  /// dumping them on the generic /chats list.
  final int? returnConversationId;

  const LuciTestCallPage({
    super.key,
    required this.agentId,
    required this.businessId,
    this.clientId,
    this.autoStart = false,
    this.returnConversationId,
  });

  @override
  ConsumerState<LuciTestCallPage> createState() => _LuciTestCallPageState();
}

class _LuciTestCallPageState extends ConsumerState<LuciTestCallPage>
    with TickerProviderStateMixin {
  // Session
  int? _sessionId;
  String? _elevenlabsSessionId;
  int _agentSampleRate = 16000;

  // Call state. When autoStart is true (incoming-call takeover) we open
  // straight in `connecting` so the idle "Toca Llamar" screen never
  // flashes between the route swap and the post-frame _startCall trigger.
  late _CallStatus _status =
      widget.autoStart ? _CallStatus.connecting : _CallStatus.idle;
  final List<Map<String, dynamic>> _transcript = [];
  int _elapsedSeconds = 0;
  Timer? _timer;
  Map<String, dynamic>? _summary;

  // WebSocket
  WebSocketChannel? _channel;
  StreamSubscription? _wsSub;
  bool _callEndedByUser = false;
  bool _pendingEndAfterAudio = false; // bot said goodbye — hang up once audio finishes

  // Mic
  StreamSubscription<Uint8List>? _micSub;
  bool _isMicMuted = false;
  bool _isSpeakerOn = true;
  StreamSubscription<int>? _proximitySub;
  bool _isNear = false;
  bool _isBluetoothConnected = false;

  // Audio playback — custom PCM player via platform channel (no flutter_sound FeedThread)
  final PcmPlayer _pcmPlayer = PcmPlayer();
  Timer? _speakingDebounce; // Fires 350 ms after last PCM chunk → mic re-enable
  bool _isAgentSpeaking = false;
  double _micLevel = 0.0;
  int _skipMicChunks = 0;
  DateTime? _lastInterruptionTime;

  // Animations
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;
  late AnimationController _waveController;
  late AnimationController _micPulseController;

  // ── Init / Dispose ───────────────────────────────────────────────────────── //

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _pulseAnim = Tween<double>(begin: 0.88, end: 1.12).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _micPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    // When opened via incoming-call takeover, kick off the call as soon as
    // the first frame has rendered. Running it inside initState directly
    // would race with `setState` during build; the post-frame callback
    // sidesteps that. We initialise `_status = connecting` synchronously
    // above, so the first frame already shows the connecting UI — no
    // "Toca Llamar" flash between mount and the call kicking off.
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        debugPrint('➡️ [LuciTestCallPage] autoStart=true → triggering _startCall()');
        _startCall();
      });
    }
  }

  /// Opens the native PCM player (Android AudioTrack via platform channel).
  Future<void> _openPcmPlayer() async {
    try {
      await _pcmPlayer.openStream(sampleRate: 16000);
      debugPrint('✅ [Player] Native PCM player opened at 16000 Hz');
    } catch (e) {
      debugPrint('❌ [Player] openPcmPlayer error: $e');
    }
  }

  /// Routes audio to speaker (bocina) or earpiece (auricular).
  /// flutter_webrtc's Helper calls the native routing API directly:
  ///   Android → AudioManager.setSpeakerphoneOn()
  ///   iOS     → AVAudioSession.overrideOutputAudioPort()  ← non-destructive
  Future<void> _applySpeakerSetting() async {
    try {
      // If user is "near" (phone at ear), we ALWAYS use earpiece (speaker OFF).
      // If user is "far", we respect the manual _isSpeakerOn toggle.
      final shouldBeOn = _isNear ? false : _isSpeakerOn;
      await Helper.setSpeakerphoneOn(shouldBeOn);
      debugPrint('✅ [Speaker] → ${shouldBeOn ? "bocina" : "auricular"} (Near: $_isNear, ManualOn: $_isSpeakerOn)');
    } catch (e) {
      debugPrint('⚠️ [Speaker] $e');
    }
  }

  @override
  void dispose() {
    _proximitySub?.cancel();
    _timer?.cancel();
    _speakingDebounce?.cancel();
    _wsSub?.cancel();
    _channel?.sink.close();
    _micSub?.cancel();
    stopMicStream();
    // Fire-and-forget close — dispose() is synchronous
    if (_pcmPlayer.isOpen) _pcmPlayer.closeStream();
    _pulseController.dispose();
    _waveController.dispose();
    _micPulseController.dispose();
    super.dispose();
  }

  // ── Actions ─────────────────────────────────────────────────────────────── //

  Future<void> _startCall() async {
    debugPrint('➡️ [LuciTestCallPage] _startCall init. Checking mic...');
    final hasPermission = await hasMicPermission();
    if (!hasPermission) {
      debugPrint('❌ [LuciTestCallPage] Mic permission denied!');
      _showError('Se necesita acceso al micrófono para llamar a Luci.');
      return;
    }
    debugPrint('✅ [LuciTestCallPage] Mic permission granted.');

    setState(() => _status = _CallStatus.connecting);
    _callEndedByUser = false;

    try {
      final svc = ref.read(luciServiceProvider);

      debugPrint('➡️ [LuciTestCallPage] Fetching agent for businessId: ${widget.businessId}');
      final loadedAgent = await svc.getAgent(widget.businessId);
      if (loadedAgent == null) {
        debugPrint('❌ [LuciTestCallPage] configure Luci before test call.');
        _showError('Configura Luci antes de hacer la llamada de prueba.');
        setState(() => _status = _CallStatus.idle);
        return;
      }

      int resolvedAgentId = widget.agentId != 0 ? widget.agentId : loadedAgent.id;
      debugPrint('ℹ️ [LuciTestCallPage] resolvedAgentId: $resolvedAgentId');

      if ((loadedAgent.elevenlabsAgentId ?? '').trim().isEmpty) {
        debugPrint('⚠️ [LuciTestCallPage] Agent not synced, forcing sync...');
        final synced = await svc.syncToElevenLabs(resolvedAgentId);
        if (!synced) {
          debugPrint('❌ [LuciTestCallPage] Sync failed.');
          _showError(
            'No se pudo preparar la voz de Luci. Revisa la configuración e intenta de nuevo.',
          );
          setState(() => _status = _CallStatus.idle);
          return;
        }

        debugPrint('ℹ️ [LuciTestCallPage] Fetching agent again after sync...');
        final refreshed = await svc.getAgent(widget.businessId);
        if (refreshed != null) {
          resolvedAgentId = refreshed.id;
          if ((refreshed.elevenlabsAgentId ?? '').trim().isEmpty) {
            debugPrint('❌ [LuciTestCallPage] ElevenLabs ID still empty after sync!');
            _showError('No se pudo activar la voz de Luci. Intenta publicar la configuración nuevamente.');
            setState(() => _status = _CallStatus.idle);
            return;
          }
        }
      }

      debugPrint('➡️ [LuciTestCallPage] Starting session via backend...');
      final data = await svc.startSession(
        luciAgentId: resolvedAgentId,
        businessId: widget.businessId,
        clientId: widget.clientId,
        initiatedBy: widget.clientId != null ? 'client' : 'business_test',
      );

      if (data == null) {
        debugPrint('❌ [LuciTestCallPage] startSession returned null.');
        _showError(
            'No se pudo iniciar la sesión. Asegúrate de sincronizar Luci primero.');
        setState(() => _status = _CallStatus.idle);
        return;
      }

      _sessionId = data['session_id'] as int?;
      final signedUrl = data['signed_url'] as String?;
      debugPrint('✅ [LuciTestCallPage] startSession success. Session ID: $_sessionId, Got signed URL: ${signedUrl != null}');

      if (signedUrl == null) {
        debugPrint('❌ [LuciTestCallPage] signedUrl is null.');
        _showError('No se pudo iniciar la llamada. Publica la configuración de voz e intenta de nuevo.');
        setState(() => _status = _CallStatus.idle);
        return;
      }

      debugPrint('➡️ [LuciTestCallPage] Opening native PCM player...');
      await _openPcmPlayer();

      debugPrint('➡️ [LuciTestCallPage] Checking mic permission...');
      final hasPerm = await hasMicPermission();
      if (!hasPerm) {
        debugPrint('❌ [LuciTestCallPage] Mic permission denied.');
        _showError('No se concedieron permisos de micrófono.');
        setState(() => _status = _CallStatus.idle);
        return;
      }

      debugPrint('➡️ [LuciTestCallPage] Connecting to WebSocket...');
      await _connectWebSocket(signedUrl);

      debugPrint('➡️ [LuciTestCallPage] Starting mic stream...');
      await _startMicStream();

      setState(() => _status = _CallStatus.active);
      _pulseController.repeat(reverse: true);
      _startTimer();
      try {
        _isBluetoothConnected = await _pcmPlayer.isBluetoothConnected();
      } catch (e) {
        debugPrint('⚠️ [LuciTestCallPage] Plugin for isBluetoothConnected missing: $e');
        _isBluetoothConnected = false;
      }
      await _applySpeakerSetting();
      _startProximitySensor();
      debugPrint('✅ [LuciTestCallPage] Call active and started fully.');
    } catch (e) {
      debugPrint('❌ [LuciTestCallPage] _startCall error: $e');
      _showError('Error al conectar: $e');
      setState(() => _status = _CallStatus.idle);
    }
  }

  Future<void> _startProximitySensor() async {
    if (kIsWeb) return;
    try {
      _proximitySub?.cancel();
      _proximitySub = ProximitySensor.events.listen((int event) {
        // event == 1 means near (face close to phone), 0 means far
        final isNearNow = event > 0;
        if (isNearNow != _isNear) {
          debugPrint('🎧 [Proximity] → ${isNearNow ? "NEAR (Earpiece)" : "FAR (Speaker)"}');
          _isNear = isNearNow;
          // When near, we force earpiece regardless of _isSpeakerOn toggle?
          // Usually, if user is "near", they want to use the earpiece.
          // If they are "far", we respect their manual _isSpeakerOn setting or default to speaker.
          _applySpeakerSetting();
        }
      });
    } catch (e) {
      debugPrint('⚠️ [Proximity] Error: $e');
    }
  }

  Future<void> _connectWebSocket(String url) async {
    debugPrint('➡️ [LuciTestCallPage] Connecting via WebSocketChannel.connect...');
    final finalUrl = url.contains('?')
        ? '$url&agent_output_audio_format=pcm_16000'
        : '$url?agent_output_audio_format=pcm_16000';

    _channel = WebSocketChannel.connect(Uri.parse(finalUrl));

    _wsSub = _channel!.stream.listen(
      _handleWsMessage,
      onError: (e) {
        debugPrint('❌ [LuciTestCallPage WS] error: $e');
        _showError('Error de conexión con Luci: $e');
        if (_status == _CallStatus.active || _status == _CallStatus.connecting) {
          if (mounted) setState(() => _status = _CallStatus.idle);
        }
      },
      onDone: () {
        debugPrint('⚠️ [LuciTestCallPage WS] closed. userEnded=$_callEndedByUser');
        if (!_callEndedByUser && _status == _CallStatus.active) {
          _endCall();
        }
      },
    );

    // Only override the audio formats — let the ElevenLabs agent config control
    // first_message, language and prompt so the business's setup is respected.
    final handshakeMsg = {
      'type': 'conversation_initiation_client_data',
      'conversation_config_override': {
        'asr': {'user_input_audio_format': 'pcm_16000'},
        'tts': {'agent_output_audio_format': 'pcm_16000'},
      },
    };
    debugPrint('➡️ [Handshake] $handshakeMsg');
    try {
      if (_channel != null) {
        _channel!.sink.add(json.encode(handshakeMsg));
      }
    } catch (e) {
      debugPrint('❌ [Handshake] Failed to send: $e');
    }
  }

  Future<void> _startMicStream() async {
    final micStream = getMicStream(sampleRate: 16000);

    // flutter_sound (iOS) reconfigures AVAudioSession when it opens the recorder.
    // Re-apply speaker routing after a short delay so both mic and speaker work.
    Future.delayed(const Duration(milliseconds: 300), _applySpeakerSetting);

    int chunkCount = 0;
    _micSub = micStream.listen((chunk) {
      // ENHANCED ECHO PREVENTION:
      // Block if agent is speaking OR if we are in the grace period post-speaking.
      final isSpeaking = _isAgentSpeaking || _speakingDebounce?.isActive == true;
      if (isSpeaking) return;

      if (_skipMicChunks > 0) {
        _skipMicChunks--;
        return;
      }

      if (!_isMicMuted && _channel != null && _status == _CallStatus.active) {
        chunkCount++;
        if (chunkCount % 100 == 0) {
          debugPrint('🎙️ [MIC ACTIVE] Chunks sent: $chunkCount. Level: ${(_micLevel * 100).toStringAsFixed(1)}%');
        }
        try {
          // Calculate a simple peak level for visualization
          if (chunk.isNotEmpty) {
            double sum = 0;
            for (int i = 0; i < chunk.length; i += 2) {
              if (i + 1 < chunk.length) {
                final sample = (chunk[i] | (chunk[i + 1] << 8)).toSigned(16);
                sum += (sample.abs() / 32768.0);
              }
            }
            if (mounted) {
              // Even bigger multiplier for sensitivity
              setState(() => _micLevel = (sum * 20.0 / (chunk.length / 2)).clamp(0, 1.0));
            }
          }

          if (_status == _CallStatus.active && _channel != null) {
            final b64 = base64.encode(chunk);
            _channel!.sink.add(json.encode({
              'type': 'user_audio_chunk',
              'user_audio_chunk': b64,
            }));
            if (chunkCount < 10) {
              debugPrint('🎙️ [AUDIO SENT] First chunks: $chunkCount, size: ${chunk.length}');
            }
          }
        } catch (e) {
          debugPrint('❌ [LuciTestCallPage] Error sending mic chunk: $e');
        }
      }
    }, onError: (e) {
      debugPrint('❌ [LuciTestCallPage] Mic stream error: $e');
      _showError('No se pudo acceder al micrófono. Verifica los permisos e intenta de nuevo.');
    });
  }

  void _handleWsMessage(dynamic raw) async {
    if (_status != _CallStatus.active && _status != _CallStatus.connecting) {
      // Ignore messages if we are ending or already completed/idle
      return;
    }
    try {
      final data = json.decode(raw as String) as Map<String, dynamic>;
      final type = data['type'] as String?;

      if (type != 'audio' && type != 'ping') {
        debugPrint('🗣️ [WS EVENT] $type: $data');
      }

      switch (type) {
        case 'conversation_initiation_metadata':
          final metadata = data['conversation_initiation_metadata_event'] as Map<String, dynamic>?;
          _elevenlabsSessionId = metadata?['conversation_id'] as String?;
          final format = metadata?['agent_output_audio_format'] as String?;
          if (format != null && format.startsWith('pcm_')) {
            _agentSampleRate = int.tryParse(format.substring(4)) ?? 44100;
          }
          debugPrint('✅ [LuciTestCallPage WS] _elevenlabsSessionId stored: $_elevenlabsSessionId, sampleRate: $_agentSampleRate');
          // Re-apply speaker setting when session starts to be sure
          await _applySpeakerSetting();
          break;

        case 'audio':
          final audioB64 = data['audio_event']?['audio_base_64'] as String?;
          if (audioB64 != null && _pcmPlayer.isOpen) {
            try {
              await _pcmPlayer.feed(base64.decode(audioB64));

              // Update speaking state
              if (!_isAgentSpeaking) {
                if (mounted) setState(() { _isAgentSpeaking = true; _micLevel = 0; });
                if (!_waveController.isAnimating) _waveController.repeat(reverse: true);
              }

              // Debounce: 400ms after last audio chunk from agent.
              // We no longer restart the mic so this can be shorter.
              final debounceMs = (_isSpeakerOn && !_isNear) ? 1800 : 500;
              _speakingDebounce?.cancel();
              _speakingDebounce = Timer(
                Duration(milliseconds: debounceMs),
                _onAgentDoneSpeaking,
              );
            } catch (e) {
              debugPrint('❌ [Audio] feedFromStream error: $e');
            }
          } else if (audioB64 != null) {
            debugPrint('⚠️ [Audio] audio_event received but player is NOT OPEN');
          }
          break;

        case 'agent_response':
          final text =
              data['agent_response_event']?['agent_response'] as String? ?? '';
          if (text.isNotEmpty) {
            debugPrint('🤖 [LuciTestCallPage WS] Agent: $text');
            if (_transcript.isEmpty || _transcript.last['text'] != text) {
              if (mounted) {
                setState(() => _transcript.add({
                      'role': 'agent',
                      'text': text,
                      'timestamp': DateTime.now().toIso8601String(),
                    }));
              }
            }
          }
          break;

        case 'user_transcript':
          final text =
              data['user_transcription_event']?['user_transcript'] as String? ??
                  '';
          if (text.isNotEmpty) {
            debugPrint('👤 [LuciTestCallPage WS] User: $text');
            if (mounted) {
              setState(() => _transcript.add({
                    'role': 'client',
                    'text': text,
                    'timestamp': DateTime.now().toIso8601String(),
                  }));
            }
          }
          break;

        case 'interruption':
          final now = DateTime.now();
          if (_lastInterruptionTime != null && 
              now.difference(_lastInterruptionTime!).inMilliseconds < 1500) {
            debugPrint('⚠️ [LuciTestCallPage WS] Interruption ignored (too frequent)');
            break;
          }
          _lastInterruptionTime = now;
          debugPrint('⚠️ [LuciTestCallPage WS] Interruption — flushing PCM queue.');
          _speakingDebounce?.cancel();
          // Flush the queue only — no close/reopen avoids the underrun that
          // comes from starting a fresh AudioTrack with an empty buffer.
          if (_pcmPlayer.isOpen) {
            try {
              await _pcmPlayer.flushQueue();
            } catch (e) {
              debugPrint('❌ [LuciTestCallPage WS] Failed to flush PCM queue: $e\n'
                  '   This may indicate the native audio plugin needs rebuilding.\n'
                  '   Try: flutter clean && flutter pub get && flutter run');
            }
          }
          if (mounted) setState(() { _isAgentSpeaking = false; _micLevel = 0; });
          _waveController.stop();
          _skipMicChunks = (_isSpeakerOn && !_isNear) ? 20 : 8;
          break;

        case 'conversation_ended':
          debugPrint('✅ [LuciTestCallPage WS] conversation_ended received from ElevenLabs.');
          if (_status == _CallStatus.active) {
            if (_isAgentSpeaking || _speakingDebounce?.isActive == true) {
              // Goodbye audio still playing — hang up once it finishes
              _pendingEndAfterAudio = true;
              debugPrint('⏳ [LuciTestCallPage] Waiting for goodbye audio to finish...');
            } else {
              // No audio playing — hang up after brief pause
              Future.delayed(const Duration(milliseconds: 500), () {
                if (mounted && _status == _CallStatus.active) _endCall();
              });
            }
          }
          break;

        case 'ping':
          if (_channel != null && _status == _CallStatus.active) {
            try {
              final pingEvent = data['ping_event'] as Map<String, dynamic>?;
              final eventId = pingEvent?['event_id'];
              final pong = <String, dynamic>{'type': 'pong'};
              if (eventId != null) {
                pong['event_id'] = eventId;
              }
              _channel!.sink.add(json.encode(pong));
              debugPrint('🏓 [WS] Pong sent (event_id: $eventId)');
            } catch (e) {
              debugPrint('⚠️ [LuciTestCallPage WS] Pong failed: $e');
            }
          }
          break;

        case 'client_tool_call':
          final toolCall = data['client_tool_call'] as Map<String, dynamic>?;
          if (toolCall != null) _handleToolCall(toolCall);
          break;

        default:
          debugPrint('ℹ️ [LuciTestCallPage WS] Unhandled event type: $type');
      }
    } catch (e) {
      debugPrint('❌ [LuciTestCallPage WS] WS parse error: $e, raw data: $raw');
    }
  }

  /// Called 600-1000 ms after the last PCM chunk — agent has finished speaking.
  /// We do NOT restart the mic — keeping the AudioRecord always open prevents
  /// ElevenLabs from closing the WebSocket due to a gap in audio input.
  /// The echo is handled purely in software by _skipMicChunks + _isAgentSpeaking.
  Future<void> _onAgentDoneSpeaking() async {
    if (!_isAgentSpeaking) return;
    _isAgentSpeaking = false; // Set immediately so concurrent timer callbacks bail out
    debugPrint('🔇 [Agent] Done speaking — unblocking mic (no restart needed)');
    if (mounted) setState(() {});
    _waveController.stop();
    // Discard a few extra chunks to clear whatever residual audio is in the buffer
    _skipMicChunks = (_isSpeakerOn && !_isNear) ? 20 : 8;
    // No mic restart — the stream stays alive to keep the WS connection live

    // Auto-hangup if bot finished its goodbye message
    if (_pendingEndAfterAudio && _status == _CallStatus.active) {
      _pendingEndAfterAudio = false;
      debugPrint('📴 [Agent] Goodbye done — hanging up automatically');
      await Future.delayed(const Duration(milliseconds: 400));
      if (mounted && _status == _CallStatus.active) _endCall();
    }
  }

  /// Restart the microphone stream.
  /// On Android, the `audioplayers` package steals audio focus when it plays,
  /// which causes the `record` package to stop capturing silently.
  /// On iOS, `mixWithOthers` handles coexistence — restarting the mic there
  /// interrupts the active audio session and drops the call.
  Future<void> _restartMicStream() async {
    if (_status != _CallStatus.active || _isMicMuted) return;
    if (defaultTargetPlatform == TargetPlatform.iOS) return;
    try {
      await _micSub?.cancel();
      _micSub = null;
      await stopMicStream();
      // Short delay so Android AudioRecord releases before re-opening.
      await Future.delayed(const Duration(milliseconds: 150));
      _skipMicChunks = 6; // Discard first few chunks to avoid transient noise
      await _startMicStream();
      debugPrint('🎙️ [MIC] Mic stream restarted successfully (skipping 6 chunks).');
      // Re-apply speaker routing — Android AudioManager may reset on mic restart
      await _applySpeakerSetting();
    } catch (e) {
      debugPrint('❌ [MIC] Failed to restart mic stream: $e');
    }
  }

  void _startTimer() {
    _elapsedSeconds = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsedSeconds++);
    });
  }

  Future<void> _endCall() async {
    debugPrint('➡️ [LuciTestCallPage] _endCall() triggered. Status was: $_status');
    if (_status != _CallStatus.active && _status != _CallStatus.connecting) {
      return;
    }
    setState(() => _status = _CallStatus.ending);
    _callEndedByUser = true;
    _timer?.cancel();
    _pulseController.stop();
    _waveController.stop();
    _micPulseController.stop();

    _speakingDebounce?.cancel();
    debugPrint('➡️ [LuciTestCallPage] Stopping Mic & Audio...');
    await _micSub?.cancel();
    _micSub = null;
    await stopMicStream();
    if (_pcmPlayer.isOpen) await _pcmPlayer.closeStream();
    _proximitySub?.cancel();
    _proximitySub = null;
    _isAgentSpeaking = false;

    debugPrint('➡️ [LuciTestCallPage] Closing WS channels...');
    await _wsSub?.cancel();
    _wsSub = null;
    await _channel?.sink.close();
    _channel = null;

    if (_sessionId == null) {
      debugPrint('⚠️ [LuciTestCallPage] No _sessionId exists, just returning idle.');
      setState(() => _status = _CallStatus.idle);
      return;
    }

    try {
      if (!mounted) {
        debugPrint('⚠️ [LuciTestCallPage] Widget disposed, skipping endSession API call.');
        setState(() => _status = _CallStatus.idle);
        return;
      }
      
      debugPrint('➡️ [LuciTestCallPage] Sending endSession to API for session $_sessionId...');
      final svc = ref.read(luciServiceProvider);
      final result = await svc.endSession(
        sessionId: _sessionId!,
        transcript: _transcript,
        extractedData: {},
        questionsStatus: {},
        durationSeconds: _elapsedSeconds,
        elevenlabsSessionId: _elevenlabsSessionId,
        createLead: false,
      );
      debugPrint('✅ [LuciTestCallPage] endSession successful.');
      if (mounted) {
        setState(() {
          _summary = result;
          _status = _CallStatus.completed;
        });
        // Local notification to business device
        _sendCallEndedNotification(result);
      }
    } catch (e) {
      debugPrint('❌ [LuciTestCallPage] endCall error: $e');
      if (mounted) setState(() => _status = _CallStatus.completed);
    }
    // Takeover flow: this page was opened via the empresario's "Luci"
    // button on the incoming-call screen — the client never asked to see
    // the post-call summary screen, they just want the call to end. We
    // navigate ABSOLUTELY to /chats with `context.go` instead of popping,
    // because the original CallPage is still in the stack underneath
    // (pushReplacement on web go_router doesn't always evict the
    // underlying route). A plain Navigator.pop() lands the user back on
    // that orphan CallPage, whose initState immediately re-arms
    // `notifier.start()` and restarts the call — that's where the ghost
    // "Conectando…" was coming from after Luci hangup.
    if (widget.autoStart && mounted) {
      // Tiny delay so any final WS cleanup / setState completes first.
      await Future<void>.delayed(const Duration(milliseconds: 150));
      if (!mounted) return;
      // Re-arm the takeover guard while go_router reconciles its route
      // stack. Without this, navigating to /chats/$convId briefly
      // re-mounts the orphan CallPage that's still sitting on the root
      // navigator from the original outgoing-call push, its initState
      // hits notifier.start() and arms a brand-new "Conectando…"
      // outgoing call — exactly what the caller is reporting after
      // hanging up Luci. CallPage's initState reads this flag and
      // bails out of start() while it's set.
      luciTakeoverInProgress.value = true;
      final convId = widget.returnConversationId;
      context.go(convId != null ? '/chats/$convId' : '/chats');
      // Hold the guard long enough that any straggler re-mounts get
      // suppressed, then release it so future calls work normally.
      Future.delayed(const Duration(milliseconds: 1200), () {
        luciTakeoverInProgress.value = false;
      });
    }
  }

  void _sendCallEndedNotification(Map<String, dynamic>? data) {
    try {
      final actionTaken = data?['action_taken'] as String? ?? 'none';
      final summary = data?['summary'] as String? ?? '';
      final duration = _formatTime(_elapsedSeconds);

      String title = 'Luci completó una llamada ($duration)';
      String body;
      if (actionTaken == 'lead_created') {
        final s = summary.length > 80 ? '${summary.substring(0, 80)}…' : summary;
        body = 'Lead creado. $s';
      } else if (actionTaken == 'booking_created') {
        final s = summary.length > 80 ? '${summary.substring(0, 80)}…' : summary;
        body = 'Cita agendada. $s';
      } else if (summary.isNotEmpty) {
        body = summary.length > 100 ? '${summary.substring(0, 100)}…' : summary;
      } else {
        body = 'Revisa el resumen de la llamada.';
      }

      NotificationService().showNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: title,
        body: body,
        payload: 'luci_call_summary',
      );
    } catch (e) {
      debugPrint('⚠️ [Notif] Failed to send call notification: $e');
    }
  }

  void _toggleMute() {
    setState(() => _isMicMuted = !_isMicMuted);
    if (_isMicMuted) {
      _micPulseController.stop();
    } else {
      _micPulseController.repeat(reverse: true);
    }
  }

  Future<void> _toggleSpeaker() async {
    // Refresh bluetooth state on toggle
    _isBluetoothConnected = await _pcmPlayer.isBluetoothConnected();
    setState(() => _isSpeakerOn = !_isSpeakerOn);
    // If user manually toggles speaker, and they are NOT near, it applies immediately.
    // If they ARE near, the proximity sensor logic usually overrides it to earpiece
    // for standard calling behavior, but here we can let _applySpeakerSetting handle the logic.
    await _applySpeakerSetting();
  }

  Widget _buildSpeakerButton() {
    IconData icon;
    String label;
    Color color;

    if (_isBluetoothConnected && !_isNear) {
      icon = HugeIcons.strokeRoundedBluetooth;
      label = 'Bluetooth';
      color = CkColors.primary600.withValues(alpha: 0.85);
    } else if (_isSpeakerOn && !_isNear) {
      icon = HugeIcons.strokeRoundedVolumeHigh;
      label = 'Bocina';
      color = CkColors.primary600.withValues(alpha: 0.85);
    } else {
      icon = _isNear ? HugeIcons.strokeRoundedHeadphones : HugeIcons.strokeRoundedCall;
      label = 'Auricular';
      color = CkColors.white12;
    }

    return _ControlButton(
      icon: icon,
      label: label,
      color: color,
      onTap: _toggleSpeaker,
    );
  }

  // ── Tool Call Handler ────────────────────────────────────────────────────── //

  void _handleToolCall(Map<String, dynamic> toolCall) {
    final toolCallId = toolCall['tool_call_id'] as String? ?? '';
    final toolName = toolCall['tool_name'] as String? ?? '';
    final params = Map<String, dynamic>.from(
        (toolCall['parameters'] as Map?)?.cast<String, dynamic>() ?? {});

    debugPrint('🛠️ [TOOL CALL] $toolName — params: $params');

    // end_call: bot hangs up directly — no confirmation sheet needed
    if (toolName == 'end_call') {
      _sendToolResult(toolCallId, 'Call ended', false);
      _pendingEndAfterAudio = true; // hang up once current audio finishes
      return;
    }

    // Silent READ tools — execute immediately without showing confirmation sheet
    if (toolName == 'lookup_client' || toolName == 'get_client_history') {
      _executeSilentTool(toolCallId, toolName, params);
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ToolConfirmSheet(
        toolName: toolName,
        params: params,
        businessId: widget.businessId,
        onResult: (success, message) {
          _sendToolResult(toolCallId, message, !success);
        },
      ),
    );
  }

  /// Executes read-only tools silently (no confirmation UI) and sends the result back.
  Future<void> _executeSilentTool(
      String toolCallId, String toolName, Map<String, dynamic> params) async {
    try {
      final db = Supabase.instance.client;
      String result;

      if (toolName == 'lookup_client') {
        final name = (params['name'] as String? ?? '').trim().toLowerCase();
        final phone = (params['phone'] as String? ?? '').trim();

        // Fetch all business_clients with their client info
        final rows = await db
            .from('business_clients')
            .select('id, company, notes, client(id, first_name, last_name, phone, email, city)')
            .eq('business_id', widget.businessId);

        final matches = (rows as List).where((r) {
          final c = r['client'] as Map<String, dynamic>?;
          if (c == null) return false;
          final fullName =
              '${c['first_name'] ?? ''} ${c['last_name'] ?? ''}'.toLowerCase();
          final nameHit = name.isNotEmpty && fullName.contains(name);
          final phoneHit = phone.isNotEmpty &&
              (c['phone'] ?? '').toString().contains(phone);
          return nameHit || phoneHit;
        }).toList();

        if (matches.isEmpty) {
          result =
              'No encontré ningún cliente con el nombre "${ params['name'] }" en el sistema.';
        } else {
          final sb = StringBuffer();
          sb.writeln('Encontré ${matches.length} cliente(s):');
          for (final r in matches.take(3)) {
            final c = r['client'] as Map<String, dynamic>;
            final fullName =
                '${c['first_name'] ?? ''} ${c['last_name'] ?? ''}'.trim();
            sb.writeln('• $fullName');
            if ((c['phone'] ?? '').toString().isNotEmpty)
              sb.writeln('  Tel: ${c['phone']}');
            if ((c['email'] ?? '').toString().isNotEmpty)
              sb.writeln('  Email: ${c['email']}');
            if ((c['city'] ?? '').toString().isNotEmpty)
              sb.writeln('  Ciudad: ${c['city']}');
            if ((r['company'] ?? '').toString().isNotEmpty)
              sb.writeln('  Empresa: ${r['company']}');
            if ((r['notes'] ?? '').toString().isNotEmpty)
              sb.writeln('  Notas: ${r['notes']}');
          }
          result = sb.toString().trim();
        }
      } else if (toolName == 'get_client_history') {
        final clientName =
            (params['client_name'] as String? ?? '').trim().toLowerCase();

        // Find matching client in this business
        final rows = await db
            .from('business_clients')
            .select('id, company, notes, client(id, first_name, last_name, phone, email)')
            .eq('business_id', widget.businessId);

        final matched = (rows as List).where((r) {
          final c = r['client'] as Map<String, dynamic>?;
          if (c == null) return false;
          final fullName =
              '${c['first_name'] ?? ''} ${c['last_name'] ?? ''}'.toLowerCase();
          return fullName.contains(clientName);
        }).toList();

        if (matched.isEmpty) {
          result =
              'No encontré historial para el cliente "${ params['client_name'] }".';
        } else {
          final bc = matched.first;
          final c = bc['client'] as Map<String, dynamic>;
          final clientId = (c['id'] as num).toInt();
          final fullName =
              '${c['first_name'] ?? ''} ${c['last_name'] ?? ''}'.trim();

          // Fetch bookings
          final bookings = await db
              .from('bookings')
              .select('start_time_utc, status, notes')
              .eq('business_id', widget.businessId)
              .eq('client_id', clientId)
              .order('start_time_utc', ascending: false)
              .limit(5);

          // Fetch leads via requests
          final leads = await db
              .from('leads')
              .select('status, created_at, requests(description)')
              .eq('business_id', widget.businessId)
              .order('created_at', ascending: false)
              .limit(5);

          final sb = StringBuffer();
          sb.writeln('Cliente: $fullName');
          if ((c['phone'] ?? '').toString().isNotEmpty)
            sb.writeln('Tel: ${c['phone']}');
          if ((c['email'] ?? '').toString().isNotEmpty)
            sb.writeln('Email: ${c['email']}');
          if ((bc['company'] ?? '').toString().isNotEmpty)
            sb.writeln('Empresa: ${bc['company']}');
          if ((bc['notes'] ?? '').toString().isNotEmpty)
            sb.writeln('Notas: ${bc['notes']}');

          if ((bookings as List).isNotEmpty) {
            sb.writeln('\nCitas (${bookings.length}):');
            for (final b in bookings) {
              final date =
                  (b['start_time_utc'] as String?)?.substring(0, 10) ?? 'N/A';
              final notes = b['notes'] != null ? ' — ${b['notes']}' : '';
              sb.writeln('  • $date — ${b['status']}$notes');
            }
          } else {
            sb.writeln('\nSin citas registradas.');
          }

          if ((leads as List).isNotEmpty) {
            sb.writeln('\nLeads (${leads.length}):');
            for (final l in leads) {
              final req = l['requests'] as Map<String, dynamic>?;
              final desc = req?['description'] ?? 'Sin descripción';
              sb.writeln('  • ${l['status']} — $desc');
            }
          }

          result = sb.toString().trim();
        }
      } else {
        result = 'Herramienta no reconocida: $toolName';
      }

      _sendToolResult(toolCallId, result, false);
    } catch (e) {
      debugPrint('❌ [SilentTool] Error executing $toolName: $e');
      _sendToolResult(toolCallId, 'Error consultando información: $e', true);
    }
  }

  void _sendToolResult(String toolCallId, String result, bool isError) {
    if (_channel == null || _status != _CallStatus.active) return;
    try {
      _channel!.sink.add(json.encode({
        'type': 'client_tool_result',
        'tool_call_id': toolCallId,
        'result': result,
        'is_error': isError,
      }));
      debugPrint('✅ [TOOL RESULT] toolCallId=$toolCallId isError=$isError result=$result');
    } catch (e) {
      debugPrint('❌ [TOOL RESULT] Failed to send: $e');
    }
  }

  // ── PDF Generation ───────────────────────────────────────────────────────── //

  Future<void> _generateCallPdf() async {
    final summary = _summary?['summary'] as String? ?? 'Sin resumen disponible.';
    final extracted = (_summary?['extracted_data'] as Map?)?.cast<String, dynamic>() ?? {};
    final qStatus = (_summary?['questions_status'] as Map?)?.cast<String, String>() ?? {};
    final duration = _formatTime(_elapsedSeconds);
    final date = DateTime.now();
    
    // Helper to sanitize text for PDF (StandardFonts.helvetica has limited support)
    String sanitize(String? text) {
      if (text == null) return '';
      // Replace non-ASCII and problematic characters with equivalents or spaces
      return text
          .replaceAll('—', '-')
          .replaceAll('·', '-')
          .replaceAll('📞', '[Tel]')
          .replaceAll(RegExp(r'[^\x00-\x7F]'), ''); // Remove all non-ASCII
    }

    final pdf = pw.Document();

    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (ctx) => [
        // Header
        pw.Container(
          padding: const pw.EdgeInsets.all(16),
          decoration: pw.BoxDecoration(
            color: const PdfColor.fromInt(0xFF0284C7),
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(sanitize('Reporte de Llamada - Luci'),
                      style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 18,
                          fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '${date.day}/${date.month}/${date.year}  |  Duración: $duration',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 20),

        // Summary
        _pdfSection(sanitize('Resumen de la Llamada'), [
          pw.Text(sanitize(summary),
              style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey800)),
        ]),

        // NEW: Detailed Q&A Section (Parameters + AI Processed Answer)
        if (extracted.isNotEmpty || qStatus.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          _pdfSection(sanitize('Resumen Detallado (Q&A)'), [
            ...qStatus.entries.map((e) {
              final question = sanitize(e.key);
              final status = e.value;
              
              // Try to find a matching extracted value for this "question" area
              // This is a heuristic: if question contains "nombre" and extraction has "nombre"
              final matchingKey = extracted.keys.firstWhere(
                (k) => question.toLowerCase().contains(k.toLowerCase()) || k.toLowerCase().contains(question.toLowerCase()),
                orElse: () => '',
              );
              final answer = matchingKey.isNotEmpty ? extracted[matchingKey]?.toString() : null;

              return pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 10),
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Pregunta/Parametro: $question',
                        style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 4),
                    pw.Row(children: [
                      pw.Text('Respuesta Procesada: ', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                      pw.Expanded(
                        child: pw.Text(sanitize(answer ?? (status == 'answered' ? 'Respondida (ver detalle)' : 'No proporcionada')),
                            style: pw.TextStyle(fontSize: 10, color: answer != null ? PdfColors.blue800 : PdfColors.grey600)),
                      ),
                    ]),
                  ],
                ),
              );
            }),
          ]),
        ],

        if (extracted.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          _pdfSection(sanitize('Datos Recopilados'), [
            pw.TableHelper.fromTextArray(
              headers: [sanitize('Campo'), sanitize('Valor')],
              data: extracted.entries
                  .map((e) => [sanitize(e.key), sanitize(e.value?.toString())])
                  .toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
              cellStyle: const pw.TextStyle(fontSize: 11),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blue100),
              cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerLeft},
              columnWidths: {0: const pw.FlexColumnWidth(1), 1: const pw.FlexColumnWidth(2)},
            ),
          ]),
        ],

        // History at the end
        if (_transcript.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          _pdfSection(sanitize('Historial de Conversacion'), [
            ..._transcript.map((msg) {
              final isAgent = msg['role'] == 'agent';
              final text = sanitize(msg['text'] as String?);
              return pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 6),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Container(
                      width: 55,
                      child: pw.Text(
                        isAgent ? 'Luci:' : 'Cliente:',
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: isAgent ? const PdfColor.fromInt(0xFF0284C7) : PdfColors.grey700,
                        ),
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Text(text,
                          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
                    ),
                  ],
                ),
              );
            }),
          ]),
        ],

        pw.SizedBox(height: 24),
        pw.Divider(),
        pw.Text(sanitize('Generado por Luci - CONNEK'),
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey400)),
      ],
    ));

    final bytes = await pdf.save();
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PdfPreviewPage(
        pdfBytes: bytes,
        title: 'Reporte de Llamada',
      ),
    ));
  }

  pw.Widget _pdfSection(String title, List<pw.Widget> children) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(title,
            style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                color: const PdfColor.fromInt(0xFF0F172A))),
        pw.SizedBox(height: 6),
        pw.Container(
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: PdfColors.grey100,
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ],
    );
  }

  void _showError(String msg) {
    if (!mounted) return;
    ShadToaster.of(context).show(ShadToast(description: Text(msg)));
  }

  // ── Build ────────────────────────────────────────────────────────────────── //

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: _status == _CallStatus.completed
          ? CkColors.neutral50
          : CkColors.neutral1000,
      body: SafeArea(
        child: _status == _CallStatus.completed
            ? _buildSummaryView(theme)
            : _buildCallView(theme),
      ),
    );
  }

  // ── Call View ────────────────────────────────────────────────────────────── //

  Widget _buildCallView(ThemeData theme) {
    return Column(
      children: [
        // ── Top bar ──────────────────────────────────────────────────── //
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 16, 0),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(HugeIcons.strokeRoundedArrowLeft01, color: CkColors.white70),
                onPressed: () {
                  if (_status == _CallStatus.active) _endCall();
                  context.pop();
                },
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Luci',
                      style: TextStyle(
                        color: CkColors.neutral0,
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    if (_status == _CallStatus.active)
                      Text(
                        _isMicMuted
                            ? 'Silenciado'
                            : _isAgentSpeaking
                                ? 'Luci hablando...'
                                : 'Escuchando...',
                        style: TextStyle(
                          color: _isMicMuted
                              ? CkColors.error300
                              : _isAgentSpeaking
                                  ? CkColors.primary400
                                  : CkColors.success500,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
              if (_status == _CallStatus.active) _buildTimerChip(),
            ],
          ),
        ),

        // ── Avatar area ──────────────────────────────────────────────── //
        Expanded(
          flex: 3,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 20),
                _buildAvatar(),
                const SizedBox(height: 24),
                // Agent speaking waveform
                if (_status == _CallStatus.active)
                  _buildWaveform(),
                const SizedBox(height: 16),
                Text(
                  _statusLabel,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: CkColors.white54,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                if (_status == _CallStatus.active)
                  _buildMicIndicator(),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),

        // ── Transcripción en vivo ────────────────────────────────────── //
        if (_status == _CallStatus.active && _transcript.isNotEmpty)
          Flexible(child: _buildLiveTranscript()),

        const SizedBox(height: 16),

        // ── Controles ────────────────────────────────────────────────── //
        _buildControls(),

        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildMicIndicator() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 48),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                HugeIcons.strokeRoundedMic01,
                size: 14,
                color: _isMicMuted ? CkColors.error500 : CkColors.success500.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    // Even more multiplier for visibility in the bar
                    value: _isMicMuted ? 0 : (_micLevel * 10.0).clamp(0, 1.0),
                    backgroundColor: CkColors.white10,
                    valueColor: AlwaysStoppedAnimation(
                      _micLevel > 0.02 ? CkColors.success500 : CkColors.success500.withValues(alpha: 0.3),
                    ),
                    minHeight: 2,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar() {
    final isActive = _status == _CallStatus.active;
    final isConnecting = _status == _CallStatus.connecting;

    return Stack(
      alignment: Alignment.center,
      children: [
        // Outer glow when agent speaking
        if (isActive && _isAgentSpeaking)
          AnimatedBuilder(
            animation: _waveController,
            builder: (context2, snap) => Container(
              width: 170 + (_waveController.value * 30),
              height: 170 + (_waveController.value * 30),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    CkColors.secondary600.withValues(alpha: 0.4 * _waveController.value),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          )
        else if (isActive)
          ScaleTransition(
            scale: _pulseAnim,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    CkColors.primary600.withValues(alpha: 0.18),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

        // Main circle with bot image
        AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          width: 130,
          height: 130,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isActive && _isAgentSpeaking 
                  ? CkColors.secondary500 
                  : isConnecting ? CkColors.neutral600 : CkColors.primary600.withValues(alpha: 0.5),
              width: isActive && _isAgentSpeaking ? 4 : 2,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: (_isAgentSpeaking
                              ? CkColors.secondary500
                              : CkColors.secondary600)
                          .withValues(alpha: 0.6),
                      blurRadius: 40,
                      spreadRadius: 4,
                    )
                  ]
                : [],
          ),
          child: ClipOval(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // LUCI Image
                Image.asset(
                  'assets/luci.jpeg',
                  fit: BoxFit.cover,
                  color: isConnecting ? CkColors.black54 : null, // Darken if connecting
                  colorBlendMode: isConnecting ? BlendMode.darken : null,
                  // Placeholder for when image loads
                  errorBuilder: (ctx, err, stack) => Icon(
                    HugeIcons.strokeRoundedSparkles, 
                    color: CkColors.neutral0.withValues(alpha: 0.6), 
                    size: 48,
                  ),
                ),
                // Overlay for connecting state
                if (isConnecting)
                  const Center(
                    child: CircularProgressIndicator(
                      color: CkColors.neutral0, 
                      strokeWidth: 2.5,
                    ),
                  ),
              ],
            ),
          ),
        ),

        // Floating icon badge showing mic/audio status
        if (isActive)
          Positioned(
            bottom: 4,
            right: 4,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _isMicMuted
                      ? [CkColors.error700, CkColors.error500]
                      : _isAgentSpeaking
                          ? [CkColors.secondary600, CkColors.secondary500]
                          : [CkColors.primary600, CkColors.primary400],
                ),
                shape: BoxShape.circle,
                border: Border.all(color: CkColors.neutral1000, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.5),
                    blurRadius: 8,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Icon(
                _isMicMuted 
                    ? HugeIcons.strokeRoundedMicOff01 
                    : _isAgentSpeaking 
                        ? HugeIcons.strokeRoundedVolumeHigh 
                        : HugeIcons.strokeRoundedMic01,
                color: CkColors.neutral0,
                size: 16,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildWaveform() {
    return AnimatedBuilder(
      animation: _waveController,
      builder: (context2, snap) {
        final isActive = _isAgentSpeaking;
        return SizedBox(
          height: 48,
          width: 140,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(8, (i) {
              final phase = (i / 8) * math.pi * 2;
              final animValue = isActive
                  ? (math.sin(_waveController.value * math.pi * 2 + phase) + 1) / 2
                  : 0.15;
              final barHeight = 6 + (animValue * 40);
              return AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                width: 5,
                height: barHeight,
                decoration: BoxDecoration(
                  color: isActive
                      ? Color.lerp(CkColors.primary400, CkColors.secondary500, animValue)!
                      : CkColors.white24,
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
          ),
        );
      },
    );
  }

  Widget _buildTimerChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.1)),
      ),
      child: Text(
        _formatTime(_elapsedSeconds),
        style: const TextStyle(
          color: CkColors.primary400,
          fontWeight: FontWeight.w700,
          fontSize: 13,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _buildLiveTranscript() {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 130),
      child: _buildLiveTranscriptContent(),
    );
  }

  Widget _buildLiveTranscriptContent() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.07)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          reverse: true,
          itemCount: _transcript.length,
          itemBuilder: (ctx, i) {
            final msg = _transcript[_transcript.length - 1 - i];
            final isAgent = msg['role'] == 'agent';
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(right: 8, top: 2),
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: isAgent
                          ? CkColors.primary600.withValues(alpha: 0.3)
                          : CkColors.neutral0.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isAgent ? HugeIcons.strokeRoundedSparkles : HugeIcons.strokeRoundedUser,
                      size: 11,
                      color: isAgent ? CkColors.primary400 : CkColors.white60,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      msg['text'] as String? ?? '',
                      style: TextStyle(
                        color: isAgent ? CkColors.neutral0 : CkColors.white70,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildControls() {
    final isIdle = _status == _CallStatus.idle;
    final isActive = _status == _CallStatus.active;
    final isConnecting = _status == _CallStatus.connecting;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: Column(
        children: [
          // Secondary controls row (only active)
          if (isActive)
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  // Mute mic
                  _ControlButton(
                    icon: _isMicMuted
                        ? HugeIcons.strokeRoundedMicOff01
                        : HugeIcons.strokeRoundedMic01,
                    label: _isMicMuted ? 'Silenciado' : 'Silenciar',
                    color: _isMicMuted
                        ? CkColors.error700
                        : CkColors.white12,
                    onTap: _toggleMute,
                  ),

                  // Speaker toggle (bocina ↔ auricular)
                  _buildSpeakerButton(),

                  // Sessions
                  _ControlButton(
                    icon: HugeIcons.strokeRoundedTime03,
                    label: 'Sesiones',
                    color: CkColors.white12,
                    onTap: () =>
                        context.push('/luci/sessions/${widget.businessId}'),
                  ),
                ],
              ),
            ),

          // Main call button
          _ControlButton(
            icon: isIdle ? HugeIcons.strokeRoundedCall : HugeIcons.strokeRoundedCallEnd01,
            label: isIdle ? 'Llamar' : 'Colgar',
            color: isIdle
                ? CkColors.success500
                : isConnecting
                    ? CkColors.neutral700
                    : CkColors.error600,
            size: 76,
            onTap: isConnecting
                ? null
                : isIdle
                    ? _startCall
                    : _endCall,
          ),
        ],
      ),
    );
  }

  // ── Summary View ─────────────────────────────────────────────────────────── //

  Widget _buildSummaryView(ThemeData theme) {
    final summary     = _summary?['summary'] as String? ?? 'Llamada completada.';
    final extracted   = (_summary?['extracted_data'] as Map?)?.cast<String, dynamic>() ?? {};
    final qStatus     = (_summary?['questions_status'] as Map?)?.cast<String, dynamic>() ?? {};
    final actionTaken = _summary?['action_taken'] as String? ?? 'none';

    // Accent color based on action taken
    const accentColor = CkColors.info600;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top bar ──────────────────────────────────────────────────── //
          Row(
            children: [
              IconButton(
                icon: const Icon(HugeIcons.strokeRoundedArrowLeft01, color: CkColors.neutral800),
                onPressed: () => context.pop(),
              ),
              const Expanded(
                child: Text(
                  'Resumen de llamada',
                  style: TextStyle(
                      color: CkColors.neutral900, fontWeight: FontWeight.w700,
                      fontSize: 18, letterSpacing: -0.5),
                ),
              ),
              TextButton.icon(
                icon: const Icon(HugeIcons.strokeRoundedTime03, color: accentColor, size: 18),
                label: const Text('Sesiones', style: TextStyle(color: accentColor)),
                onPressed: () => context.push('/luci/sessions/${widget.businessId}'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // ── Ficha principal (tipo factura) ───────────────────────────── //
          Container(
            decoration: BoxDecoration(
              color: CkColors.neutral0,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: CkColors.neutral200),
              boxShadow: [
                BoxShadow(
                  color: CkColors.neutral900.withValues(alpha: 0.05),
                  blurRadius: 16, offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                // Header degradado
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [CkColors.info600, CkColors.info700],
                    ),
                    borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
                  ),
                  child: Row(
                    children: [
                      const Icon(HugeIcons.strokeRoundedCall, color: CkColors.neutral0, size: 28),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Luci — Llamada completada',
                                style: TextStyle(color: CkColors.neutral0, fontWeight: FontWeight.w800, fontSize: 16)),
                            const SizedBox(height: 3),
                            Text(
                              'Duración: ${_formatTime(_elapsedSeconds)}  ·  ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
                              style: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.85), fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      if (actionTaken == 'lead_created' || actionTaken == 'booking_created')
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: CkColors.neutral0.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                actionTaken == 'booking_created'
                                    ? HugeIcons.strokeRoundedCalendar01
                                    : HugeIcons.strokeRoundedUserAdd01,
                                size: 13, color: CkColors.neutral0,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                actionTaken == 'booking_created' ? 'Cita agendada' : 'Lead creado',
                                style: const TextStyle(color: CkColors.neutral0, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                // Datos extraídos — visibles directamente, sin expandir
                if (extracted.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                    child: Row(
                      children: [
                        Container(
                          width: 3, height: 16,
                          decoration: BoxDecoration(
                            color: accentColor,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text('Datos del cliente',
                            style: TextStyle(
                                color: CkColors.neutral900, fontWeight: FontWeight.w700, fontSize: 14)),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                    child: Column(
                      children: extracted.entries.map((e) {
                        final hasValue = e.value != null && e.value.toString().trim().isNotEmpty;
                        final label = e.key
                            .replaceAll('_', ' ')
                            .split(' ')
                            .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
                            .join(' ');
                        return Container(
                          margin: const EdgeInsets.only(bottom: 1),
                          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
                          decoration: BoxDecoration(
                            color: hasValue ? CkColors.neutral50 : CkColors.error50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: hasValue ? CkColors.neutral200 : CkColors.error100,
                            ),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 130,
                                child: Text(label,
                                    style: const TextStyle(
                                        color: CkColors.neutral500,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  hasValue ? e.value.toString() : 'No proporcionado',
                                  style: TextStyle(
                                    color: hasValue ? CkColors.neutral900 : CkColors.error600,
                                    fontWeight: hasValue ? FontWeight.w600 : FontWeight.normal,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              Icon(
                                hasValue ? HugeIcons.strokeRoundedCheckmarkCircle01 : HugeIcons.strokeRoundedCircle,
                                size: 16,
                                color: hasValue ? CkColors.success500 : CkColors.error600,
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 16),
                ],

                // Resumen en texto
                if (summary.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                    child: Row(
                      children: [
                        Container(
                          width: 3, height: 16,
                          decoration: BoxDecoration(
                            color: CkColors.secondary600,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text('Resumen de la conversación',
                            style: TextStyle(color: CkColors.neutral900, fontWeight: FontWeight.w700, fontSize: 14)),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                    child: Text(
                      summary,
                      style: const TextStyle(color: CkColors.neutral700, height: 1.6, fontSize: 14.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Preguntas clave (si las hay) ─────────────────────────────── //
          if (qStatus.isNotEmpty) ...[
            Container(
              decoration: BoxDecoration(
                color: CkColors.neutral0,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: CkColors.neutral200),
              ),
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 3, height: 16,
                        decoration: BoxDecoration(
                          color: CkColors.warning500,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text('Preguntas clave',
                          style: TextStyle(color: CkColors.neutral900, fontWeight: FontWeight.w700, fontSize: 14)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...qStatus.entries.map((e) {
                    final question = e.key;
                    final status = e.value as String? ?? 'not_asked';
                    final matchingKey = extracted.keys.firstWhere(
                      (k) => question.toLowerCase().contains(k.toLowerCase()) ||
                             k.toLowerCase().contains(question.toLowerCase()),
                      orElse: () => '',
                    );
                    final answer = matchingKey.isNotEmpty ? extracted[matchingKey]?.toString() : null;

                    final statusColor = status == 'answered'
                        ? CkColors.success500
                        : status == 'evaded'
                            ? CkColors.warning500
                            : CkColors.neutral400;
                    final statusIcon = status == 'answered'
                        ? HugeIcons.strokeRoundedCheckmarkCircle01
                        : status == 'evaded'
                            ? HugeIcons.strokeRoundedAlert01
                            : HugeIcons.strokeRoundedRemoveCircle;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: CkColors.neutral50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: CkColors.neutral200),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(statusIcon, size: 18, color: statusColor),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(question,
                                    style: const TextStyle(
                                        color: CkColors.neutral700, fontWeight: FontWeight.w600, fontSize: 13)),
                                if (answer != null) ...[
                                  const SizedBox(height: 4),
                                  Text(answer,
                                      style: const TextStyle(
                                          color: CkColors.info600, fontWeight: FontWeight.w500, fontSize: 13)),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // ── Botones ──────────────────────────────────────────────────── //
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(HugeIcons.strokeRoundedFile01, size: 18),
                  label: const Text('PDF', style: TextStyle(fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: accentColor),
                    foregroundColor: accentColor,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _generateCallPdf,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ShadButton(
                  size: ShadButtonSize.lg,
                  onPressed: () => setState(() {
                    _status = _CallStatus.idle;
                    _transcript.clear();
                    _summary = null;
                    _elapsedSeconds = 0;
                    _sessionId = null;
                    _elevenlabsSessionId = null;
                  }),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(HugeIcons.strokeRoundedCall, size: 18),
                      SizedBox(width: 6),
                      Text('Nueva llamada', style: TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────── //

  String get _statusLabel {
    switch (_status) {
      case _CallStatus.idle:
        return 'Toca "Llamar" para hablar con Luci';
      case _CallStatus.connecting:
        return 'Conectando con Luci...';
      case _CallStatus.active:
        return 'En llamada';
      case _CallStatus.ending:
        return 'Generando resumen...';
      case _CallStatus.completed:
        return 'Llamada completada';
    }
  }

  String _formatTime(int s) {
    final m = s ~/ 60;
    final sec = s % 60;
    return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }
}

// ─────────────────────────────────────────────────────────────────────────────

enum _CallStatus { idle, connecting, active, ending, completed }

// ─── Control Button ──────────────────────────────────────────────────────────

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final double size;
  final VoidCallback? onTap;

  const _ControlButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.size = 58,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: onTap == null
                  ? []
                  : [
                      BoxShadow(
                        color: color.withValues(alpha: 0.35),
                        blurRadius: 18,
                        spreadRadius: 2,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Icon(icon, color: CkColors.neutral0, size: size * 0.44),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: const TextStyle(
              color: CkColors.white54,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Tool Confirm Sheet ───────────────────────────────────────────────────────

class _ToolConfirmSheet extends StatefulWidget {
  final String toolName;
  final Map<String, dynamic> params;
  final int businessId;
  final void Function(bool success, String message) onResult;

  const _ToolConfirmSheet({
    required this.toolName,
    required this.params,
    required this.businessId,
    required this.onResult,
  });

  @override
  State<_ToolConfirmSheet> createState() => _ToolConfirmSheetState();
}

class _ToolConfirmSheetState extends State<_ToolConfirmSheet> {
  bool _loading = false;

  String get _title {
    if (widget.toolName == 'create_lead') return 'Crear Lead';
    if (widget.toolName == 'create_booking') return 'Agendar Cita';
    if (widget.toolName == 'create_crm_client') return 'Registrar Cliente';
    return widget.toolName;
  }

  IconData get _icon {
    if (widget.toolName == 'create_lead') return HugeIcons.strokeRoundedUserAdd01;
    if (widget.toolName == 'create_booking') return HugeIcons.strokeRoundedCalendar01;
    if (widget.toolName == 'create_crm_client') return HugeIcons.strokeRoundedAddressBook;
    return HugeIcons.strokeRoundedPenTool01;
  }

  Future<void> _confirm() async {
    setState(() => _loading = true);
    try {
      final db = Supabase.instance.client;
      String resultMsg;

      if (widget.toolName == 'create_lead') {
        final name = (widget.params['name'] as String? ?? '').trim();
        final parts = name.split(' ');
        final firstName = parts.first;
        final lastName = parts.length > 1 ? parts.skip(1).join(' ') : '';

        // 1. Create client
        final clientRes = await db.from('client').insert({
          'first_name': firstName,
          if (lastName.isNotEmpty) 'last_name': lastName,
          if ((widget.params['phone'] as String?)?.isNotEmpty == true)
            'phone': widget.params['phone'],
          if ((widget.params['email'] as String?)?.isNotEmpty == true)
            'email': widget.params['email'],
        }).select().single();
        final clientId = clientRes['id'] as int;

        // 2. Create request
        final reqRes = await db.from('requests').insert({
          'client_id': clientId,
          'is_direct': true,
          'obo_business_id': widget.businessId,
          'description': widget.params['notes'] ?? widget.params['service_interest'] ?? 'Contacto vía Luci',
          'status': 'pending',
        }).select().single();

        // 3. Create lead
        await db.from('leads').insert({
          'business_id': widget.businessId,
          'request_id': reqRes['id'] as int,
          'status': 'pending',
        });

        resultMsg = 'Lead creado exitosamente para $name.';

      } else if (widget.toolName == 'create_booking') {
        final clientName = (widget.params['client_name'] as String? ?? '').trim();
        final preferredDate = widget.params['preferred_date'] as String? ?? '';
        final preferredTime = widget.params['preferred_time'] as String? ?? '09:00';
        final parts = clientName.split(' ');
        final firstName = parts.first;
        final lastName = parts.length > 1 ? parts.skip(1).join(' ') : '';

        // Find or create client
        List<dynamic> existing = [];
        if ((widget.params['phone'] as String?)?.isNotEmpty == true) {
          existing = await db.from('client')
              .select('id')
              .eq('phone', widget.params['phone'])
              .limit(1);
        }

        int clientId;
        if (existing.isNotEmpty) {
          clientId = (existing.first['id'] as num).toInt();
        } else {
          final clientRes = await db.from('client').insert({
            'first_name': firstName,
            if (lastName.isNotEmpty) 'last_name': lastName,
            if ((widget.params['phone'] as String?)?.isNotEmpty == true)
              'phone': widget.params['phone'],
            if ((widget.params['email'] as String?)?.isNotEmpty == true)
              'email': widget.params['email'],
          }).select().single();
          clientId = clientRes['id'] as int;
        }

        // Parse date and time
        final dateParts = preferredDate.split('-');
        final timeParts = preferredTime.split(':');
        final startTime = DateTime(
          int.tryParse(dateParts.elementAtOrNull(0) ?? '') ?? DateTime.now().year,
          int.tryParse(dateParts.elementAtOrNull(1) ?? '') ?? DateTime.now().month,
          int.tryParse(dateParts.elementAtOrNull(2) ?? '') ?? DateTime.now().day,
          int.tryParse(timeParts.elementAtOrNull(0) ?? '') ?? 9,
          int.tryParse(timeParts.elementAtOrNull(1) ?? '') ?? 0,
        ).toUtc();

        await db.from('bookings').insert({
          'business_id': widget.businessId,
          'client_id': clientId,
          'start_time_utc': startTime.toIso8601String(),
          'status': 'pending',
          if ((widget.params['notes'] as String?)?.isNotEmpty == true)
            'notes': widget.params['notes'],
        });

        resultMsg = 'Cita agendada para $clientName el $preferredDate a las $preferredTime.';

      } else if (widget.toolName == 'create_crm_client') {
        final firstName = (widget.params['first_name'] as String? ?? '').trim();
        final lastName = (widget.params['last_name'] as String? ?? '').trim();

        // 1. Create client record
        final clientRes = await db.from('client').insert({
          'first_name': firstName,
          if (lastName.isNotEmpty) 'last_name': lastName,
          if ((widget.params['phone'] as String?)?.isNotEmpty == true)
            'phone': widget.params['phone'],
          if ((widget.params['email'] as String?)?.isNotEmpty == true)
            'email': widget.params['email'],
        }).select().single();
        final clientId = clientRes['id'] as int;

        // 2. Create business_clients CRM record
        await db.from('business_clients').insert({
          'business_id': widget.businessId,
          'client_id': clientId,
          if ((widget.params['company'] as String?)?.isNotEmpty == true)
            'company': widget.params['company'],
          if ((widget.params['notes'] as String?)?.isNotEmpty == true)
            'notes': widget.params['notes'],
          'social_links': '[]',
          'custom_fields': '[]',
        });

        final displayName =
            [firstName, if (lastName.isNotEmpty) lastName].join(' ');
        resultMsg = 'Cliente "$displayName" registrado exitosamente en el CRM.';

      } else {
        resultMsg = 'Herramienta no reconocida.';
      }

      if (mounted) Navigator.pop(context);
      widget.onResult(true, resultMsg);
    } catch (e) {
      debugPrint('❌ [ToolConfirm] Error: $e');
      if (mounted) Navigator.pop(context);
      widget.onResult(false, 'Error al ejecutar la acción: $e');
    }
  }

  void _deny() {
    Navigator.pop(context);
    widget.onResult(false, 'El usuario rechazó la acción.');
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.params.entries
        .where((e) => e.value != null && e.value.toString().isNotEmpty)
        .toList();

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      decoration: BoxDecoration(
        color: CkBnk.bnk1,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.1)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: CkColors.secondary600.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(_icon, color: CkColors.primary400, size: 20),
              ),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Luci quiere: $_title',
                    style: const TextStyle(
                        color: CkColors.neutral0, fontWeight: FontWeight.w700, fontSize: 16)),
                const Text('¿Confirmas esta acción?',
                    style: TextStyle(color: CkColors.white54, fontSize: 12)),
              ]),
            ]),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: CkColors.neutral0.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: entries.map((e) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    Text('${e.key}: ',
                        style: const TextStyle(color: CkColors.white54, fontSize: 12)),
                    Expanded(
                      child: Text(e.value.toString(),
                          style: const TextStyle(color: CkColors.neutral0, fontSize: 12,
                              fontWeight: FontWeight.w500)),
                    ),
                  ]),
                )).toList(),
              ),
            ),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _loading ? null : _deny,
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: CkColors.neutral0.withValues(alpha: 0.2)),
                    foregroundColor: CkColors.white54,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Rechazar'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _loading ? null : _confirm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CkColors.secondary600,
                    foregroundColor: CkColors.neutral0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _loading
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0))
                      : const Text('Confirmar', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

// ─── Summary Card ─────────────────────────────────────────────────────────────

