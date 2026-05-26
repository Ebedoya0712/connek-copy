import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../assistant/services/assistant_stt_service.dart';
import '../../assistant/services/web_audio_meter.dart';
import '../../assistant/services/web_mic_permission.dart';
import '../services/smart_query_parser.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Result returned by [SmartConnekDialog.show].
class SmartConnekResult {
  final String query;
  final ParsedSmartQuery? parsed;
  const SmartConnekResult({required this.query, this.parsed});
}

class SmartConnekDialog extends StatefulWidget {
  /// Fired every time the user finishes a phrase. The assistant stays open
  /// after firing so the user can dictate multiple queries in a row. The
  /// dialog only closes when the user taps the overlay or the close button.
  final void Function(SmartConnekResult result)? onQuery;

  const SmartConnekDialog({super.key, this.onQuery});

  /// Opens the dialog. The optional [onQuery] callback fires for each
  /// recognised phrase. The returned future resolves to the *first* query
  /// (for legacy compatibility) or `null` if the user closed without
  /// speaking. Prefer using [onQuery] for continuous sessions.
  static Future<SmartConnekResult?> show(
    BuildContext context, {
    void Function(SmartConnekResult result)? onQuery,
  }) {
    return showGeneralDialog<SmartConnekResult?>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Smart Connek',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 320),
      useRootNavigator: true,
      pageBuilder: (_, __, ___) => SmartConnekDialog(onQuery: onQuery),
      transitionBuilder: (_, anim, __, child) {
        return FadeTransition(opacity: anim, child: child);
      },
    );
  }

  @override
  State<SmartConnekDialog> createState() => _SmartConnekDialogState();
}

enum _Stage { permission, listening, processing, received, launching, done, error }

class _SmartConnekDialogState extends State<SmartConnekDialog>
    with TickerProviderStateMixin {
  late final AssistantSttService _stt;
  late final WebAudioMeter _audioMeter;
  late final FlutterTts _tts;

  // Drives the slow flowing gradient that rises from the bottom.
  late final AnimationController _flow;

  // Drives the AI-response wave bars.
  late final AnimationController _aiWave;

  // 0..1 progress of the "received" check icon draw-in.
  late final AnimationController _checkAnim;

  // 0..1 progress of the full-screen launching expansion.
  late final AnimationController _launchAnim;

  _Stage _stage = _Stage.permission;
  String _transcript = '';
  String? _errorMsg;
  ParsedSmartQuery? _parsed;

  // Live audio metrics — fed into the painter.
  double _soundLevel = 0.0; // 0..1 smoothed
  double _speechRate = 0.0; // 0..1 smoothed (chars/sec normalised)

  int _lastTranscriptLen = 0;
  DateTime _lastTranscriptAt = DateTime.now();

  // Per-bar amplitudes for the waveform. These are driven by [_soundLevel]
  // each tick — every bar drifts towards the live level with a small random
  // jitter, so the waveform looks alive when the user actually speaks and
  // calms down when they're silent.
  static const int _barCount = 22;
  final List<double> _barLevels = List<double>.filled(_barCount, 0.08);
  final math.Random _rnd = math.Random();
  Timer? _waveTicker;
  Timer? _idleRestartTimer;

  // True between the moment we accept a final transcript and the moment we
  // restart listening. Prevents a stale onFinal from double-firing _process.
  bool _committed = false;
  bool _aiSpeaking = false;

  @override
  void initState() {
    super.initState();
    _stt = AssistantSttService();
    _audioMeter = WebAudioMeter();
    _tts = FlutterTts();
    _initTts();

    _flow = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();

    _aiWave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    _checkAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );

    _launchAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    // 50 ms tick = 20 fps for the bars. Each bar eases towards a target
    // amplitude derived from the live sound level + per-bar jitter.
    _waveTicker = Timer.periodic(const Duration(milliseconds: 50), (_) {
      _stepBars();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _waveTicker?.cancel();
    _idleRestartTimer?.cancel();
    _audioMeter.stop();
    _tts.stop();
    _flow.dispose();
    _aiWave.dispose();
    _checkAnim.dispose();
    _launchAnim.dispose();
    _stt.dispose();
    super.dispose();
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage('es-ES');
      await _tts.setSpeechRate(0.52);
      await _tts.setPitch(1.05);
      await _tts.setVolume(1.0);
      _tts.setStartHandler(() {
        if (!mounted) return;
        setState(() => _aiSpeaking = true);
      });
      _tts.setCompletionHandler(() {
        if (!mounted) return;
        setState(() => _aiSpeaking = false);
      });
      _tts.setCancelHandler(() {
        if (!mounted) return;
        setState(() => _aiSpeaking = false);
      });
    } catch (e) {
      debugPrint('TTS init failed: $e');
    }
  }

  Future<void> _speak(String text) async {
    if (text.isEmpty) return;
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (e) {
      debugPrint('TTS speak failed: $e');
    }
  }

  /// Advance each bar towards its target amplitude. When the user is silent,
  /// the bars idle at a visible baseline. When they speak, every bar's
  /// target is the live sound level with a per-bar random offset so the
  /// waveform looks naturally uneven.
  void _stepBars() {
    if (!mounted) return;
    final live = _soundLevel;
    // Idle baseline so the bars are always visible, even in total silence.
    const idleBase = 0.18;
    // AI "speaking" mode runs a soft autonomous waveform.
    final aiBase =
        _aiSpeaking ? 0.45 + math.sin(_flow.value * 6.28) * 0.25 : 0.0;

    var changed = false;
    for (var i = 0; i < _barLevels.length; i++) {
      final jitter = (_rnd.nextDouble() - 0.5) * 0.45;
      final voiceComponent = live * (1.0 + jitter);
      final target = (idleBase + voiceComponent + aiBase)
          .clamp(idleBase, 1.0)
          .toDouble();
      // Easing factor: faster catch-up on rise, slower on decay so the
      // waveform feels responsive without being twitchy.
      final factor = target > _barLevels[i] ? 0.7 : 0.22;
      final next = _barLevels[i] + (target - _barLevels[i]) * factor;
      if ((next - _barLevels[i]).abs() > 0.001) {
        _barLevels[i] = next;
        changed = true;
      }
    }
    if (changed) setState(() {});
  }

  Future<void> _start() async {
    // 1) Web-only: trigger getUserMedia so the browser shows its prompt.
    final ok = await requestWebMicPermission();
    if (!ok) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.error;
        _errorMsg =
            'Necesitamos acceso al micrófono. Habilítalo en los permisos del navegador.';
      });
      return;
    }

    // 2) Web only: spin up an AudioContext + AnalyserNode for live levels,
    //    since the speech_to_text plugin doesn't expose them on web.
    if (_audioMeter.isSupported) {
      await _audioMeter.start(
        onLevel: (level) {
          if (!mounted) return;
          // EMA smoothing so the waveform glides instead of flickering.
          _soundLevel = (_soundLevel * 0.4) + (level * 0.6);
        },
      );
    }

    // 3) Initialise the speech engine.
    final engineOk = await _stt.initialize();
    if (!engineOk) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.error;
        _errorMsg =
            'No se pudo activar el reconocimiento de voz en este dispositivo.';
      });
      return;
    }

    if (!mounted) return;
    setState(() => _stage = _Stage.listening);

    // Greet the user so they hear the assistant come online.
    unawaited(_speak('Hola, ¿qué estás buscando?'));

    await _stt.startListening(
      locale: 'es_ES',
      onPartial: (text) {
        if (!mounted) return;
        _trackSpeechRate(text);
        setState(() => _transcript = text);
      },
      onFinal: (text) {
        if (!mounted) return;
        if (_committed) return;
        _trackSpeechRate(text);
        if (text.trim().isEmpty) {
          // No speech actually captured — keep listening instead of bailing.
          _restartListening();
          return;
        }
        setState(() {
          _transcript = text;
          _stage = _Stage.processing;
        });
        _committed = true;
        _process(text);
      },
      onError: (err) {
        if (!mounted) return;
        // Transient errors (e.g. silence timeout) shouldn't kill the session.
        if (err.contains('network') ||
            err.contains('no_match') ||
            err.contains('no-speech') ||
            err.contains('aborted') ||
            err.contains('timeout')) {
          _restartListening();
          return;
        }
        setState(() {
          _stage = _Stage.error;
          _errorMsg = err;
        });
      },
      onSoundLevel: (level) {
        if (!mounted) return;
        // Plugin reports roughly -2..+10 dB on Android. Web doesn't fire it.
        // The wave ticker re-paints at 20 fps, so we don't need setState here.
        final norm = ((level + 2) / 12).clamp(0.0, 1.0);
        _soundLevel = (_soundLevel * 0.5) + (norm * 0.5);
      },
    );
  }

  void _trackSpeechRate(String text) {
    final now = DateTime.now();
    final delta = text.length - _lastTranscriptLen;
    final dtMs = now.difference(_lastTranscriptAt).inMilliseconds;
    if (dtMs > 0 && delta > 0) {
      final cps = (delta / dtMs) * 1000.0;
      final norm = (cps / 12.0).clamp(0.0, 1.0);
      _speechRate = (_speechRate * 0.5) + (norm * 0.5);
    } else if (dtMs > 600) {
      _speechRate *= 0.85;
    }
    _lastTranscriptLen = text.length;
    _lastTranscriptAt = now;
  }

  void _emitQuery(SmartConnekResult result) {
    debugPrint('🎙️ SmartConnek emit query: "${result.query}"'
        ' category=${result.parsed?.categoryName}'
        ' location=${result.parsed?.location}');
    widget.onQuery?.call(result);
  }

  /// Build a short spoken acknowledgement of what the assistant understood.
  String _buildSpokenResponse(ParsedSmartQuery parsed) {
    final cat = parsed.categoryName;
    final loc = parsed.location;
    if (cat != null && loc != null) {
      return 'Buscando $cat en $loc';
    }
    if (cat != null) {
      return 'Buscando $cat para ti';
    }
    if (parsed.cleanedQuery.isNotEmpty) {
      return 'Buscando ${parsed.cleanedQuery}';
    }
    return 'Buscando ahora';
  }

  Future<void> _process(String text) async {
    final parsed = SmartQueryParser.parse(text);
    if (!mounted) return;
    debugPrint('🎙️ SmartConnek processed: cleaned="${parsed.cleanedQuery}"');

    // Pause the recogniser while we run the visual transition. We restart
    // it at the end so the assistant keeps listening for the next query.
    await _stt.stopListening();

    // 1) "Received" beat: bars morph into a checkmark icon.
    setState(() {
      _parsed = parsed;
      _stage = _Stage.received;
    });
    _checkAnim.forward(from: 0);

    // Speak the acknowledgement (parallel to the visual transition).
    final spoken = _buildSpokenResponse(parsed);
    debugPrint('🔊 SmartConnek speaking: "$spoken"');
    unawaited(_speak(spoken));

    // Fire the query so the page behind the overlay starts loading results.
    _emitQuery(SmartConnekResult(query: parsed.cleanedQuery, parsed: parsed));

    // Hold the check briefly so the user registers the confirmation.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;

    // 2) Brief launch flash to mark the moment the search starts running.
    setState(() => _stage = _Stage.launching);
    try {
      await _launchAnim.forward(from: 0).orCancel;
    } catch (_) {}
    if (!mounted) return;

    // 3) Reset to listening — the assistant stays open and continues to
    //    accept follow-up queries until the user explicitly closes it by
    //    tapping outside the waveform.
    _launchAnim.value = 0;
    _checkAnim.value = 0;
    _committed = false;
    setState(() {
      _stage = _Stage.listening;
      _transcript = '';
      _parsed = null;
      _lastTranscriptLen = 0;
      _lastTranscriptAt = DateTime.now();
    });
    await _restartListening();
  }

  Future<void> _restartListening() async {
    if (!mounted) return;
    if (_stt.isListening) return;
    _committed = false;
    await _stt.startListening(
      locale: 'es_ES',
      onPartial: (text) {
        if (!mounted) return;
        _trackSpeechRate(text);
        setState(() => _transcript = text);
      },
      onFinal: (text) {
        if (!mounted) return;
        if (_committed) return;
        _trackSpeechRate(text);
        if (text.trim().isEmpty) {
          _restartListening();
          return;
        }
        setState(() {
          _transcript = text;
          _stage = _Stage.processing;
        });
        _committed = true;
        _process(text);
      },
      onError: (err) {
        if (!mounted) return;
        // Network / transient errors: try again instead of dying.
        if (err.contains('network') || err.contains('no_match')) {
          _restartListening();
          return;
        }
        setState(() {
          _stage = _Stage.error;
          _errorMsg = err;
        });
      },
      onSoundLevel: (level) {
        if (!mounted) return;
        final norm = ((level + 2) / 12).clamp(0.0, 1.0);
        _soundLevel = (_soundLevel * 0.5) + (norm * 0.5);
      },
    );
  }

  void _cancel() {
    _stt.stopListening();
    Navigator.of(context).maybePop();
  }

  Future<void> _retry() async {
    _committed = false;
    setState(() {
      _stage = _Stage.permission;
      _transcript = '';
      _errorMsg = null;
      _parsed = null;
      _soundLevel = 0;
      _speechRate = 0;
    });
    await _start();
  }

  @override
  Widget build(BuildContext context) {
    final isAi = _stage == _Stage.processing || _stage == _Stage.done;
    final media = MediaQuery.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        // Tap on empty area = cancel.
        behavior: HitTestBehavior.opaque,
        onTap: _cancel,
        child: SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ── Mist gradient rising from the bottom (full-screen) ───────
              IgnorePointer(
                child: AnimatedBuilder(
                  animation: _flow,
                  builder: (_, __) => CustomPaint(
                    painter: _BottomMistPainter(
                      flowProgress: _flow.value,
                      soundLevel: _soundLevel,
                      speechRate: _speechRate,
                      stage: _stage,
                      isDark: isDark,
                    ),
                  ),
                ),
              ),

              // ── AI response wave overlay (full-screen) ───────────────────
              if (isAi)
                IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _aiWave,
                    builder: (_, __) => CustomPaint(
                      painter: _AiWavePainter(progress: _aiWave.value),
                    ),
                  ),
                ),

              // ── Mic + status text — anchored low so the rising mist
              //    visually surrounds it from below ──────────────────────────
              Align(
                alignment: const Alignment(0.0, 0.45),
                child: GestureDetector(
                  // Block taps inside the central area from cancelling.
                  onTap: () {},
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_stage == _Stage.permission)
                        _buildPermissionPrompt()
                      else if (_stage == _Stage.received ||
                          _stage == _Stage.launching)
                        _buildReceivedCheck()
                      else
                        _buildMicCore(isAi: isAi),
                      const SizedBox(height: 28),
                      _buildStatusText(),
                      if (_transcript.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _buildTranscript(),
                      ],
                      if (_parsed != null) ...[
                        const SizedBox(height: 14),
                        _buildParsedChips(),
                      ],
                      if (_stage == _Stage.error) ...[
                        const SizedBox(height: 22),
                        ElevatedButton.icon(
                          onPressed: _retry,
                          icon: const Icon(HugeIcons.strokeRoundedRefresh,
                              size: 16),
                          label: const Text('Reintentar'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: CkColors.primary500,
                            foregroundColor: CkColors.neutral0,
                            elevation: 0,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // ── Bottom hint ──────────────────────────────────────────────
              if (_stage == _Stage.listening)
                Positioned(
                  bottom: media.padding.bottom + 28,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Text(
                        'Toca cualquier zona para cerrar',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: (Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? CkColors.neutral0
                                  : CkColors.neutral1000)
                              .withValues(alpha: 0.75),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          shadows: [
                            Shadow(
                              color: (Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? CkColors.neutral1000
                                      : CkColors.neutral0)
                                  .withValues(alpha: 0.4),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // ── Full-screen launch expansion (overlay above everything) ──
              if (_stage == _Stage.launching)
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _launchAnim,
                      builder: (_, __) => CustomPaint(
                        painter: _LaunchExpansionPainter(
                          progress: _launchAnim.value,
                        ),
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

  // ── UI builders ─────────────────────────────────────────────────────────

  Widget _buildPermissionPrompt() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [CkColors.info400, CkColors.info700],
            ),
            boxShadow: [
              BoxShadow(
                color: CkColors.info500.withValues(alpha: 0.45),
                blurRadius: 28,
                spreadRadius: 4,
              ),
            ],
          ),
          child: const Icon(HugeIcons.strokeRoundedMic01,
              color: CkColors.neutral0, size: 32),
        ),
        const SizedBox(height: 16),
        Text(
          'Solicitando permiso de micrófono…',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                .withValues(alpha: 0.78),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildMicCore({required bool isAi}) {
    if (_stage == _Stage.error) {
      // Error state keeps a small circular icon — no waveform.
      return Container(
        width: 64,
        height: 64,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [CkColors.error500, CkColors.error600],
          ),
        ),
        child: const Icon(
          HugeIcons.strokeRoundedAlert02,
          color: CkColors.neutral0,
          size: 28,
        ),
      );
    }

    // Unified blue palette across all stages.
    const colors = [CkColors.info400, CkColors.info700];

    return SizedBox(
      width: 280,
      height: 110,
      child: CustomPaint(
        painter: _VoiceWaveformPainter(
          barLevels: List<double>.from(_barLevels),
          colors: colors,
        ),
      ),
    );
  }

  /// Animated check icon shown the moment the assistant has captured a query.
  /// The check draws itself in with a spring-like scale + a soft halo pulse.
  Widget _buildReceivedCheck() {
    return SizedBox(
      width: 140,
      height: 140,
      child: AnimatedBuilder(
        animation: _checkAnim,
        builder: (_, __) => CustomPaint(
          painter: _ReceivedCheckPainter(progress: _checkAnim.value),
        ),
      ),
    );
  }

  Widget _buildStatusText() {
    String text;
    switch (_stage) {
      case _Stage.permission:
        text = 'Preparando…';
        break;
      case _Stage.listening:
        text = _transcript.isEmpty ? 'Escuchando…' : 'Sigue hablando…';
        break;
      case _Stage.processing:
        text = 'Pensando…';
        break;
      case _Stage.received:
        text = 'Recibido';
        break;
      case _Stage.launching:
        text = 'Buscando…';
        break;
      case _Stage.done:
        text = 'Listo, buscando ahora';
        break;
      case _Stage.error:
        text = _errorMsg ?? 'Algo salió mal';
        break;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        color: (isDark ? CkColors.neutral0 : CkColors.neutral1000).withValues(alpha: 0.92),
        fontSize: 17,
        fontWeight: FontWeight.w700,
        shadows: [
          Shadow(
            color: (isDark ? CkColors.neutral1000 : CkColors.neutral0)
                .withValues(alpha: 0.4),
            blurRadius: 10,
          ),
        ],
      ),
    );
  }

  Widget _buildTranscript() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark
        ? CkColors.white10
        : CkColors.neutral0.withValues(alpha: 0.75);
    final border = isDark
        ? CkColors.neutral0.withValues(alpha: 0.15)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: isDark ? 0.25 : 0.06),
              blurRadius: 12,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          '"$_transcript"',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: textColor.withValues(alpha: 0.85),
            fontSize: 14,
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    );
  }

  Widget _buildParsedChips() {
    final p = _parsed!;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        if (p.categoryName != null)
          _chip(p.categoryName!, CkColors.secondary500),
        if (p.location != null)
          _chip(p.location!, CkColors.info500),
        if (p.cleanedQuery.isNotEmpty)
          _chip('"${p.cleanedQuery}"', CkColors.success500),
      ],
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        text,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Painters
// ═══════════════════════════════════════════════════════════════════════════

/// Vertical bar equalizer that reacts to the live voice signal.
///
/// Each bar tracks its own per-bar amplitude (which we feed from the parent
/// via [barLevels]). The painter just lays them out; the actual reactivity
/// comes from updating those levels in step with the microphone's
/// soundLevel callbacks. This makes the waveform feel like it's listening,
/// not just running on a fixed timer.
class _VoiceWaveformPainter extends CustomPainter {
  final List<double> barLevels; // 0..1 per bar
  final List<Color> colors;

  _VoiceWaveformPainter({
    required this.barLevels,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final barCount = barLevels.length;
    final gap = 4.0;
    final barWidth =
        ((size.width - gap * (barCount - 1)) / barCount).clamp(4.0, 12.0);
    final centerY = size.height / 2;

    // Soft drop shadow under the whole waveform so it pops against any bg.
    final shadowPaint = Paint()
      ..color = CkColors.neutral1000.withValues(alpha: 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

    for (int i = 0; i < barCount; i++) {
      // Mid bars taller, edges shorter — gentle envelope.
      final dist = (i - (barCount - 1) / 2).abs() / ((barCount - 1) / 2);
      final envelope = 1.0 - math.pow(dist, 1.6).toDouble() * 0.55;

      final amp = (barLevels[i] * envelope).clamp(0.18, 1.0);
      final maxBarHeight = size.height * 0.95;
      final barHeight =
          (maxBarHeight * amp).clamp(barWidth * 1.6, maxBarHeight);

      final x = i * (barWidth + gap);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x,
          centerY - barHeight / 2,
          barWidth,
          barHeight,
        ),
        Radius.circular(barWidth),
      );

      // Shadow first.
      canvas.drawRRect(rect.shift(const Offset(0, 2)), shadowPaint);

      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            colors[0],
            Color.lerp(colors[0], colors[1], 0.5)!,
            colors[1],
          ],
        ).createShader(rect.outerRect);
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceWaveformPainter old) {
    if (old.colors != colors) return true;
    if (old.barLevels.length != barLevels.length) return true;
    for (var i = 0; i < barLevels.length; i++) {
      if (old.barLevels[i] != barLevels[i]) return true;
    }
    return false;
  }
}

/// Soft mist that climbs from the bottom of the screen. The mist is composed of
/// three overlapping radial blobs anchored just below the bottom edge — they
/// drift sideways slowly and rise/fall with the user's voice. Hue rotates
/// with [soundLevel], speed accelerates with [speechRate].
class _BottomMistPainter extends CustomPainter {
  final double flowProgress; // 0..1 looping
  final double soundLevel; // 0..1 (smoothed)
  final double speechRate; // 0..1 (smoothed)
  final _Stage stage;
  final bool isDark;

  _BottomMistPainter({
    required this.flowProgress,
    required this.soundLevel,
    required this.speechRate,
    required this.stage,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Speech rate accelerates the lateral drift up to ~3x.
    final speed = 1.0 + speechRate * 2.0;
    final t = (flowProgress * speed) % 1.0;
    final phase = t * 2 * math.pi;

    final palette = _palette(stage, soundLevel);

    // Anchor the mist BELOW the bottom edge so it really feels like it's
    // rising from outside the screen. Louder voice pushes it higher.
    final rise = 0.55 + soundLevel * 0.30;
    final baseY = size.height * (1 - rise);

    // Save layer so the final BlendMode.dstIn pass clips the mist into a
    // bottom-up vertical fade.
    canvas.saveLayer(Offset.zero & size, Paint());

    // Anchored blobs centered around the bottom of the viewport, sized to
    // overflow horizontally so the gradient looks continuous edge-to-edge.
    final blobs = <_Blob>[
      _Blob(
        cx: size.width * (0.5 + math.sin(phase) * 0.20),
        cy: size.height + size.height * 0.05,
        radius: size.width * 1.4,
        color: palette[2],
        intensity: 1.0,
      ),
      _Blob(
        cx: size.width * (0.30 + math.sin(phase * 1.3 + 1) * 0.20),
        cy: baseY + size.height * 0.45,
        radius: size.width * 1.0,
        color: palette[1],
        intensity: 0.95,
      ),
      _Blob(
        cx: size.width * (0.70 + math.sin(phase * 0.7 - 1) * 0.20),
        cy: baseY + size.height * 0.45,
        radius: size.width * 1.0,
        color: palette[0],
        intensity: 0.9,
      ),
      _Blob(
        cx: size.width * (0.5 + math.cos(phase * 1.6) * 0.18),
        cy: baseY + size.height * 0.20,
        radius: size.width * 0.95,
        color: palette[1],
        intensity: 0.7,
      ),
    ];

    for (final b in blobs) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            b.color.withValues(alpha: b.intensity),
            b.color.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 1.0],
        ).createShader(
          Rect.fromCircle(
            center: Offset(b.cx, b.cy),
            radius: b.radius,
          ),
        );
      canvas.drawRect(Offset.zero & size, paint);
    }

    // Soft horizon: vertical fade so the bottom is fully saturated and the
    // top stays transparent (the page underneath remains visible). This is
    // what creates the "rising from below" feeling.
    final horizon = Paint()
      ..blendMode = BlendMode.dstIn
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          CkColors.neutral0.withValues(alpha: 0.0),
          CkColors.white30,
          CkColors.neutral0.withValues(alpha: 0.95),
          CkColors.neutral0.withValues(alpha: 1.0),
        ],
        stops: const [0.0, 0.30, 0.55, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, horizon);

    canvas.restore();
  }

  /// Returns 3 colours [strong, mid, accent] for the current stage / level.
  List<Color> _palette(_Stage stage, double level) {
    if (stage == _Stage.error) {
      return const [
        CkColors.error300,
        CkColors.error400,
        CkColors.error500,
      ];
    }
    // Single unified palette: light sky → cobalt blue. The lightness shifts
    // a little with the user's voice level so the gradient feels alive.
    // Dark mode uses richer, more saturated blues so the mist still pops
    // against an inky background; light mode keeps it pastel-soft.
    final lift = level * 0.15;
    if (isDark) {
      return [
        _lighten(CkColors.info400, lift),
        _lighten(CkColors.info500, lift * 0.6),
        _lighten(CkColors.info900, -lift * 0.2),
      ];
    }
    return [
      _lighten(CkColors.info200, lift),
      _lighten(CkColors.info400, lift * 0.6),
      _lighten(CkColors.info600, -lift * 0.2),
    ];
  }

  Color _lighten(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    final l = (hsl.lightness + amount).clamp(0.0, 1.0);
    return hsl.withLightness(l).toColor();
  }

  @override
  bool shouldRepaint(covariant _BottomMistPainter old) =>
      old.flowProgress != flowProgress ||
      old.soundLevel != soundLevel ||
      old.speechRate != speechRate ||
      old.stage != stage ||
      old.isDark != isDark;
}

class _Blob {
  final double cx;
  final double cy;
  final double radius;
  final Color color;
  final double intensity;
  const _Blob({
    required this.cx,
    required this.cy,
    required this.radius,
    required this.color,
    required this.intensity,
  });
}

/// Sine-wave overlay painted on top while the AI is "speaking".
class _AiWavePainter extends CustomPainter {
  final double progress; // 0..1

  _AiWavePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height * 0.78;
    final paint = Paint()
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (int line = 0; line < 4; line++) {
      final path = Path();
      final amp = 14.0 + line * 6.0;
      final phaseOffset = line * math.pi / 3;
      final yOffset = (line - 1.5) * 22.0;

      for (double x = 0; x <= size.width; x += 4) {
        final phase = (x / size.width) * 4 * math.pi;
        final y = centerY +
            yOffset +
            math.sin(phase + progress * 2 * math.pi + phaseOffset) * amp;
        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        paint
          ..color = Color.lerp(
                CkColors.info500,
                CkColors.info400,
                line / 4,
              )!
              .withValues(alpha: 0.30 - line * 0.06),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AiWavePainter old) =>
      old.progress != progress;
}

/// Animated check mark that draws itself in.
///
/// [progress] 0..1: 0..0.4 = circle scales in, 0.4..1.0 = check stroke
/// draws across. A soft halo pulses out at the very end for emphasis.
class _ReceivedCheckPainter extends CustomPainter {
  final double progress;

  _ReceivedCheckPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = math.min(size.width, size.height) / 2;

    // Phase 1: circle scales in (overshoot for spring feel).
    final circleT = (progress / 0.4).clamp(0.0, 1.0);
    final spring = _easeOutBack(circleT);
    final radius = maxR * 0.55 * spring;

    // Halo behind the circle, fades out as the circle settles.
    final halo = Paint()
      ..color = CkColors.info400.withValues(alpha: 0.35 * (1 - spring))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24);
    canvas.drawCircle(center, radius * 1.4, halo);

    // Solid filled circle.
    final circle = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [CkColors.info500, CkColors.info700],
      ).createShader(
        Rect.fromCircle(center: center, radius: radius),
      );
    canvas.drawCircle(center, radius, circle);

    // Bright rim.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = CkColors.neutral0.withValues(alpha: 0.35 * spring),
    );

    // Phase 2: check stroke draws in.
    final checkT = ((progress - 0.4) / 0.6).clamp(0.0, 1.0);
    if (checkT > 0 && spring > 0.5) {
      final s = radius;
      // Three points: down-left, mid-bottom, top-right.
      final p0 = center + Offset(-s * 0.45, -s * 0.05);
      final p1 = center + Offset(-s * 0.10, s * 0.30);
      final p2 = center + Offset(s * 0.45, -s * 0.30);

      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(3, s * 0.16)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = CkColors.neutral0;

      final path = Path()..moveTo(p0.dx, p0.dy);
      // The check stroke advances in two segments.
      const segABLen = 0.45; // proportion of total length
      if (checkT <= segABLen / (segABLen + 0.55)) {
        final t = checkT / (segABLen / (segABLen + 0.55));
        final cur = Offset.lerp(p0, p1, t)!;
        path.lineTo(cur.dx, cur.dy);
      } else {
        path.lineTo(p1.dx, p1.dy);
        final t = (checkT - segABLen / (segABLen + 0.55)) /
            (1 - segABLen / (segABLen + 0.55));
        final cur = Offset.lerp(p1, p2, t)!;
        path.lineTo(cur.dx, cur.dy);
      }
      canvas.drawPath(path, stroke);
    }

    // Phase 3: outward halo pulse near the end.
    if (progress > 0.7) {
      final pulseT = ((progress - 0.7) / 0.3).clamp(0.0, 1.0);
      final pulseR = radius + (maxR * 0.55) * pulseT;
      final pulse = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = CkColors.info400.withValues(alpha: 0.5 * (1 - pulseT));
      canvas.drawCircle(center, pulseR, pulse);
    }
  }

  double _easeOutBack(double t) {
    const c1 = 1.70158;
    const c3 = c1 + 1;
    final x = t - 1;
    return 1 + c3 * x * x * x + c1 * x * x;
  }

  @override
  bool shouldRepaint(covariant _ReceivedCheckPainter old) =>
      old.progress != progress;
}

/// Full-screen blue expansion that emerges from the centre when launching
/// the actual search. The circle grows fast, then fades. While this plays
/// the underlying search page is loading; once it dismisses the user lands
/// on the freshly-rendered results.
class _LaunchExpansionPainter extends CustomPainter {
  final double progress;

  _LaunchExpansionPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.55);
    final maxR = math.sqrt(
      math.pow(size.width, 2) + math.pow(size.height, 2),
    ).toDouble();

    // The circle grows quickly across the first 60% of progress, then holds.
    final t = Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0));
    final radius = maxR * t;

    // Inner saturated core, outer soft glow.
    final core = Paint()
      ..shader = RadialGradient(
        colors: [
          CkColors.info700,
          CkColors.info500.withValues(alpha: 0.95),
          CkColors.info400.withValues(alpha: 0.6),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(
        Rect.fromCircle(center: center, radius: radius),
      );

    canvas.drawCircle(center, radius, core);

    // Bright leading edge ring for that "snapping shut" energy.
    if (progress < 0.85) {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = CkColors.neutral0.withValues(alpha: 0.55 * (1 - progress));
      canvas.drawCircle(center, radius, ring);
    }
  }

  @override
  bool shouldRepaint(covariant _LaunchExpansionPainter old) =>
      old.progress != progress;
}
