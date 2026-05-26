import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// =============================================================================
// ConfirmDialog — Reusable confirmation dialog with modern 2026 startup style.
//
// Usage:
//   final confirmed = await showConfirmDialog(
//     context: context,
//     title: '¿Cancelar Reserva?',
//     description: 'Esta acción no se puede deshacer.',
//     confirmLabel: 'Confirmar',
//     destructive: true,
//     icon: HugeIcons.strokeRoundedCancel01,
//   );
//   if (confirmed == true) { /* proceed */ }
// =============================================================================

/// Shows a modern confirmation dialog and returns `true` if the user confirms,
/// or `null`/`false` if they dismiss or cancel.
Future<bool?> showConfirmDialog({
  required BuildContext context,
  required String title,
  required String description,
  String confirmLabel = 'Confirmar',
  String cancelLabel = 'Volver',
  bool destructive = false,
  IconData? icon,
}) {
  return showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: cancelLabel,
    barrierColor: CkColors.neutral1000.withValues(alpha: 0.5),
    transitionDuration: AppDurations.medium,
    transitionBuilder: (ctx, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppCurves.entrance,
        reverseCurve: AppCurves.exit,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (ctx, _, _) => _ConfirmDialog(
      title: title,
      description: description,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
      icon: icon,
    ),
  );
}

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.title,
    required this.description,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.destructive,
    this.icon,
  });

  final String title;
  final String description;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.surface(context);
    final actionColor = destructive ? CkColors.error500 : AppColors.primary(context);

    final resolvedIcon = icon ??
        (destructive ? HugeIcons.strokeRoundedAlert01 : HugeIcons.strokeRoundedInformationCircle);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: AppRadius.panelAll,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: AppRadius.panelAll,
                    border: Border.all(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.08)
                          : CkColors.neutral1000.withValues(alpha: 0.06),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: CkColors.neutral1000.withValues(alpha: isDark ? 0.4 : 0.12),
                        blurRadius: 40,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.px24,
                      AppSpacing.px28,
                      AppSpacing.px24,
                      AppSpacing.px20,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // ── Icon circle ──────────────────────────────────
                        _IconBadge(
                          icon: resolvedIcon,
                          color: actionColor,
                          isDark: isDark,
                        ),
                        const SizedBox(height: AppSpacing.px20),

                        // ── Title ────────────────────────────────────────
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppTypography.fontDisplay,
                            fontSize: AppTypography.textXl,
                            fontWeight: AppTypography.bold,
                            color: AppColors.primary(context),
                            height: AppTypography.leadingSnug,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.px8),

                        // ── Description ──────────────────────────────────
                        Text(
                          description,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AppTypography.fontBody,
                            fontSize: AppTypography.textMd,
                            fontWeight: AppTypography.regular,
                            color: AppColors.muted(context),
                            height: AppTypography.leadingRelaxed,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.px28),

                        // ── Actions ──────────────────────────────────────
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Confirm button
                            _ConfirmButton(
                              label: confirmLabel,
                              color: actionColor,
                              onTap: () => Navigator.of(context).pop(true),
                            ),
                            const SizedBox(height: AppSpacing.px8),
                            // Cancel button (ghost)
                            _CancelButton(
                              label: cancelLabel,
                              onTap: () => Navigator.of(context).pop(false),
                              isDark: isDark,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Sub-widgets ───────────────────────────────────────────────────────────────

class _IconBadge extends StatelessWidget {
  const _IconBadge({
    required this.icon,
    required this.color,
    required this.isDark,
  });

  final IconData icon;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: color.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Icon(icon, color: color, size: 26),
    );
  }
}

class _ConfirmButton extends StatefulWidget {
  const _ConfirmButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  State<_ConfirmButton> createState() => _ConfirmButtonState();
}

class _ConfirmButtonState extends State<_ConfirmButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: AppDurations.fast,
        curve: AppCurves.standard,
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: widget.color,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: const TextStyle(
              fontFamily: AppTypography.fontBody,
              fontSize: AppTypography.textMd,
              fontWeight: AppTypography.semibold,
              color: CkColors.neutral0,
              letterSpacing: AppTypography.trackingWide,
            ),
          ),
        ),
      ),
    );
  }
}

class _CancelButton extends StatefulWidget {
  const _CancelButton({
    required this.label,
    required this.onTap,
    required this.isDark,
  });

  final String label;
  final VoidCallback onTap;
  final bool isDark;

  @override
  State<_CancelButton> createState() => _CancelButtonState();
}

class _CancelButtonState extends State<_CancelButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedOpacity(
        opacity: _pressed ? 0.6 : 1.0,
        duration: AppDurations.fast,
        child: Container(
          height: 44,
          decoration: BoxDecoration(
            color: (widget.isDark ? CkColors.neutral0 : CkColors.neutral1000)
                .withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: TextStyle(
              fontFamily: AppTypography.fontBody,
              fontSize: AppTypography.textMd,
              fontWeight: AppTypography.medium,
              color: AppColors.muted(context),
            ),
          ),
        ),
      ),
    );
  }
}
