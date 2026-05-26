import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../models/assistant_state.dart';
import '../../providers/assistant_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Bottom sheet overlay shown when the assistant is active.
class AssistantOverlay extends ConsumerWidget {
  const AssistantOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(assistantProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).padding.bottom + 20),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Container(
            width: 40, height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: isDark ? CkColors.white24 : CkColors.black12,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Status indicator
          _StatusIndicator(state: state),
          const SizedBox(height: 16),

          // Transcript
          _TranscriptText(state: state, isDark: isDark),

          // Confirmation buttons
          if (state is AssistantSpeaking && state.pendingAction != null) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Chip(
                  label: 'Cancelar',
                  color: isDark ? CkColors.white12 : CkColors.black12,
                  textColor: isDark ? CkColors.white70 : CkColors.black54,
                  onTap: () {
                    ref.read(assistantProvider.notifier).cancelAction();
                    Navigator.of(context).pop();
                  },
                ),
                const SizedBox(width: 12),
                _Chip(
                  label: 'Confirmar',
                  color: CkColors.primary500,
                  textColor: CkColors.neutral0,
                  onTap: () {
                    ref.read(assistantProvider.notifier).confirmAction();
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ),
          ],

          const SizedBox(height: 20),

          // Close
          GestureDetector(
            onTap: () {
              ref.read(assistantProvider.notifier).deactivate();
              Navigator.of(context).pop();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral1000.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Cerrar',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w500,
                  color: isDark ? CkColors.white54 : CkColors.black45),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusIndicator extends StatelessWidget {
  final AssistantState state;
  const _StatusIndicator({required this.state});

  @override
  Widget build(BuildContext context) {
    if (state is AssistantListening) return const _PulsingMic();
    if (state is AssistantThinking) {
      return const SizedBox(width: 48, height: 48, child: CircularProgressIndicator(strokeWidth: 2.5));
    }
    if (state is AssistantSpeaking || state is AssistantExecuting) return const _WaveformBars();
    return const Icon(HugeIcons.strokeRoundedMic01, size: 32, color: CkColors.primary500);
  }
}

class _PulsingMic extends StatefulWidget {
  const _PulsingMic();
  @override
  State<_PulsingMic> createState() => _PulsingMicState();
}

class _PulsingMicState extends State<_PulsingMic> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  @override
  void initState() { super.initState(); _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true); }
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(animation: _c, builder: (_, child) {
      return Container(
        width: 56, height: 56,
        decoration: BoxDecoration(shape: BoxShape.circle, color: CkColors.error500.withValues(alpha: 0.3 + _c.value * 0.4)),
        child: child,
      );
    }, child: const Icon(HugeIcons.strokeRoundedMic01, color: CkColors.neutral0, size: 26));
  }
}

class _WaveformBars extends StatefulWidget {
  const _WaveformBars();
  @override
  State<_WaveformBars> createState() => _WaveformBarsState();
}

class _WaveformBarsState extends State<_WaveformBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  @override
  void initState() { super.initState(); _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800))..repeat(); }
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return SizedBox(height: 40, width: 80, child: AnimatedBuilder(animation: _c, builder: (_, __) {
      return Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center,
        children: List.generate(5, (i) {
          final h = 12.0 + sin(_c.value * 2 * pi + i * 0.8) * 14.0;
          return Container(width: 4, height: h, margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(color: CkColors.primary500, borderRadius: BorderRadius.circular(2)));
        }));
    }));
  }
}

class _TranscriptText extends StatelessWidget {
  final AssistantState state;
  final bool isDark;
  const _TranscriptText({required this.state, required this.isDark});

  @override
  Widget build(BuildContext context) {
    String text = '';
    bool isUser = false;
    if (state is AssistantListening) { text = (state as AssistantListening).partialTranscript; if (text.isEmpty) text = 'Escuchando...'; isUser = true; }
    else if (state is AssistantThinking) { text = (state as AssistantThinking).userText; isUser = true; }
    else if (state is AssistantSpeaking) { text = (state as AssistantSpeaking).responseText; }
    else if (state is AssistantExecuting) { text = (state as AssistantExecuting).description; }
    else { text = 'Di algo...'; }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(text, textAlign: TextAlign.center,
        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: isUser ? 16 : 15, fontWeight: isUser ? FontWeight.w500 : FontWeight.w400,
          color: isDark ? CkColors.neutral0 : CkColors.neutral900)),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label; final Color color; final Color textColor; final VoidCallback onTap;
  const _Chip({required this.label, required this.color, required this.textColor, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(onTap: onTap, child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(24)),
      child: Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w600, color: textColor)),
    ));
  }
}
