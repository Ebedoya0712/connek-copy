import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

/// Shared shell for all business creation wizard steps.
/// Dark theme, progress bar, title/subtitle, bottom actions.
class WizardShell extends StatelessWidget {
  final int step;
  final String title;
  final String subtitle;
  final bool canContinue;
  final bool isLastStep;
  final bool loading;
  final VoidCallback onNext;
  final VoidCallback onBack;
  final Widget child;

  const WizardShell({
    super.key,
    required this.step,
    required this.title,
    required this.subtitle,
    required this.canContinue,
    this.isLastStep = false,
    this.loading = false,
    required this.onNext,
    required this.onBack,
    required this.child,
  });

  static const _totalSteps = 7;
  static const _purple = CkColors.primary500;
  static const _bg = CkColors.neutral900;
  static const _card = CkColors.neutral900;
  static const _border = CkColors.neutral900;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            // ── Back button ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  _CircleBtn(icon: Icons.chevron_left, onTap: onBack),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Progress bar ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: List.generate(_totalSteps, (i) => Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 400),
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: i < step ? _purple : _border,
                          borderRadius: BorderRadius.circular(3),
                          boxShadow: i < step
                              ? [BoxShadow(color: _purple.withOpacity(0.4), blurRadius: 8)]
                              : null,
                        ),
                      ),
                    )),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'PASO $step DE $_totalSteps',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: CkColors.primary400,
                      letterSpacing: 2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ── Title ── re-keyed by step so it re-animates between steps
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: CkAnimatedTabSwitcher(
                key: const ValueKey('wizard-title-switcher'),
                direction: 1,
                duration: const Duration(milliseconds: 320),
                child: Column(
                  key: ValueKey('wizard-title-$step'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 28, fontWeight: FontWeight.w700, color: CkColors.neutral0)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // ── Content ── slide+fade across step changes
            Expanded(
              child: CkAnimatedTabSwitcher(
                direction: 1,
                duration: const Duration(milliseconds: 340),
                child: SingleChildScrollView(
                  key: ValueKey('wizard-content-$step'),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: child,
                ),
              ),
            ),

            // ── Bottom actions ──
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _CircleBtn(icon: Icons.chevron_left, onTap: onBack, muted: true),
                  const SizedBox(width: 16),
                  CkPressable(
                    onTap: canContinue && !loading ? onNext : null,
                    pressedScale: 0.96,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(50),
                        color: canContinue ? _purple : _border,
                        boxShadow: canContinue
                            ? [BoxShadow(color: _purple.withOpacity(0.3), blurRadius: 20, offset: const Offset(0, 8))]
                            : null,
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        child: loading
                            ? const SizedBox(key: ValueKey('spin'), width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0))
                            : Row(
                                key: ValueKey(isLastStep ? 'last' : 'next'),
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    isLastStep ? 'Lanzar Negocio' : 'Continuar',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w700, color: canContinue ? CkColors.neutral0 : CkColors.neutral600),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(isLastStep ? Icons.check : Icons.chevron_right, size: 18, color: canContinue ? CkColors.neutral0 : CkColors.neutral600),
                                ],
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool muted;
  const _CircleBtn({required this.icon, required this.onTap, this.muted = false});

  @override
  Widget build(BuildContext context) {
    return CkPressable(
      onTap: onTap,
      pressedScale: 0.88,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: CkBnk.bnk1,
          border: muted ? Border.all(color: CkColors.neutral900) : null,
        ),
        child: Icon(icon, color: muted ? CkColors.neutral500 : CkColors.neutral0, size: 20),
      ),
    );
  }
}

/// Reusable dark input field for wizard steps.
class WizardInput extends StatelessWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final TextInputType? keyboard;
  final int? maxLength;
  final int maxLines;
  final ValueChanged<String>? onChanged;

  const WizardInput({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    this.keyboard,
    this.maxLength,
    this.maxLines = 1,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w800, color: CkColors.neutral600, letterSpacing: 1.5),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboard,
          maxLength: maxLength,
          maxLines: maxLines,
          onChanged: onChanged,
          style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 15),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: CkColors.neutral800),
            counterText: '',
            filled: true,
            fillColor: CkColors.neutral900,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: CkColors.neutral900, width: 2)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: CkColors.neutral900, width: 2)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: CkColors.primary500, width: 2)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          ),
        ),
      ],
    );
  }
}
