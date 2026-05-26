import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// =============================================================================
// AppDialog — Base reusable dialog that can be fired from anywhere in the app.
//
// Usage:
//   showAppDialog(
//     context: context,
//     title: 'Delete item?',
//     description: 'This action cannot be undone.',
//     okText: 'Delete',
//     cancelText: 'Keep',
//     destructive: true,
//     icon: HugeIcons.strokeRoundedDelete01,
//     okCallback: () { /* delete logic */ },
//   );
//
//   // Minimal — just a dismissible info dialog:
//   showAppDialog(
//     context: context,
//     title: 'Done!',
//     description: 'Your changes have been saved.',
//   );
// =============================================================================

/// Shows a modern base dialog.
///
/// - If [okText] is null the OK button is hidden entirely.
/// - [cancelText] defaults to `'Close'`.
/// - [cancelCallback] defaults to popping the dialog.
/// - [okCallback] is called when the OK button is tapped (dialog is closed first).
/// - [destructive] tints the OK button and icon red.
Future<void> showAppDialog({
  required BuildContext context,
  required String title,
  String? description,
  String? okText,
  String cancelText = 'Close',
  VoidCallback? okCallback,
  VoidCallback? cancelCallback,
  bool destructive = false,
  IconData? icon,
  bool barrierDismissible = true,
  Color? accentColor,
}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: cancelText,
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
    pageBuilder: (ctx, _, _) => _AppDialogBody(
      title: title,
      description: description,
      okText: okText,
      cancelText: cancelText,
      okCallback: okCallback,
      cancelCallback: cancelCallback,
      destructive: destructive,
      icon: icon,
      accentColor: accentColor,
    ),
  );
}

class _AppDialogBody extends StatelessWidget {
  const _AppDialogBody({
    required this.title,
    this.description,
    this.okText,
    required this.cancelText,
    this.okCallback,
    this.cancelCallback,
    required this.destructive,
    this.icon,
    this.accentColor,
  });

  final String title;
  final String? description;
  final String? okText;
  final String cancelText;
  final VoidCallback? okCallback;
  final VoidCallback? cancelCallback;
  final bool destructive;
  final IconData? icon;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.surface(context);
    final resolvedAccent = accentColor ??
        (destructive ? CkColors.error500 : CkColors.info600);

    final resolvedIcon = icon ??
        (destructive
            ? HugeIcons.strokeRoundedAlert01
            : HugeIcons.strokeRoundedInformationCircle);

    final showOk = okText != null;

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
                        color: CkColors.neutral1000
                            .withValues(alpha: isDark ? 0.4 : 0.12),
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
                        // ── Icon ────────────────────────────────────────
                        _IconBadge(
                          icon: resolvedIcon,
                          color: resolvedAccent,
                          isDark: isDark,
                        ),
                        const SizedBox(height: AppSpacing.px20),

                        // ── Title ───────────────────────────────────────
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

                        // ── Description ─────────────────────────────────
                        if (description != null) ...[
                          const SizedBox(height: AppSpacing.px8),
                          Text(
                            description!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppTypography.fontBody,
                              fontSize: AppTypography.textMd,
                              fontWeight: AppTypography.regular,
                              color: AppColors.muted(context),
                              height: AppTypography.leadingRelaxed,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.px28),

                        // ── Actions ─────────────────────────────────────
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (showOk) ...[
                              _ActionButton(
                                label: okText!,
                                color: resolvedAccent,
                                filled: true,
                                isDark: isDark,
                                onTap: () {
                                  Navigator.of(context).pop();
                                  okCallback?.call();
                                },
                              ),
                              const SizedBox(height: AppSpacing.px8),
                            ],
                            _ActionButton(
                              label: cancelText,
                              filled: false,
                              isDark: isDark,
                              onTap: () {
                                Navigator.of(context).pop();
                                cancelCallback?.call();
                              },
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

// ── Sub-widgets ──────────────────────────────────────────────────────────────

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

class _ActionButton extends StatefulWidget {
  const _ActionButton({
    required this.label,
    required this.filled,
    required this.isDark,
    required this.onTap,
    this.color,
  });

  final String label;
  final bool filled;
  final bool isDark;
  final VoidCallback onTap;
  final Color? color;

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    if (widget.filled) {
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
                  color: (widget.color ?? Colors.transparent)
                      .withValues(alpha: 0.3),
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

    // Ghost / cancel style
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

// =============================================================================
// showAppAsyncDialog — Shows a loading dialog that awaits a future, then
// transitions to success or failure in-place.
// =============================================================================

Future<bool> showAppAsyncDialog({
  required BuildContext context,
  required String loadingTitle,
  String? loadingDescription,
  required Future<bool> Function() future,
  String successTitle = 'Success',
  String? successDescription,
  String failTitle = 'Something went wrong',
  String? failDescription,
}) async {
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Processing',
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
    pageBuilder: (ctx, _, _) => _AsyncDialogBody(
      loadingTitle: loadingTitle,
      loadingDescription: loadingDescription,
      future: future,
      successTitle: successTitle,
      successDescription: successDescription,
      failTitle: failTitle,
      failDescription: failDescription,
    ),
  );
  return result ?? false;
}

enum _AsyncPhase { loading, success, failure }

class _AsyncDialogBody extends StatefulWidget {
  const _AsyncDialogBody({
    required this.loadingTitle,
    this.loadingDescription,
    required this.future,
    required this.successTitle,
    this.successDescription,
    required this.failTitle,
    this.failDescription,
  });

  final String loadingTitle;
  final String? loadingDescription;
  final Future<bool> Function() future;
  final String successTitle;
  final String? successDescription;
  final String failTitle;
  final String? failDescription;

  @override
  State<_AsyncDialogBody> createState() => _AsyncDialogBodyState();
}

class _AsyncDialogBodyState extends State<_AsyncDialogBody> {
  _AsyncPhase _phase = _AsyncPhase.loading;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final ok = await widget.future();
      if (mounted) setState(() => _phase = ok ? _AsyncPhase.success : _AsyncPhase.failure);
    } catch (e) {
      debugPrint('[AsyncDialog] Error: $e');
      if (mounted) setState(() => _phase = _AsyncPhase.failure);
    }
  }

  String get _title {
    switch (_phase) {
      case _AsyncPhase.loading:
        return widget.loadingTitle;
      case _AsyncPhase.success:
        return widget.successTitle;
      case _AsyncPhase.failure:
        return widget.failTitle;
    }
  }

  String? get _description {
    switch (_phase) {
      case _AsyncPhase.loading:
        return widget.loadingDescription;
      case _AsyncPhase.success:
        return widget.successDescription;
      case _AsyncPhase.failure:
        return widget.failDescription;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = AppColors.surface(context);

    final Color accentColor;
    final IconData icon;

    switch (_phase) {
      case _AsyncPhase.loading:
        accentColor = AppColors.primary(context);
        icon = HugeIcons.strokeRoundedLoading03;
      case _AsyncPhase.success:
        accentColor = CkColors.success400;
        icon = HugeIcons.strokeRoundedCheckmarkCircle01;
      case _AsyncPhase.failure:
        accentColor = CkColors.error500;
        icon = HugeIcons.strokeRoundedAlert01;
    }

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
                    child: AnimatedSize(
                      duration: AppDurations.medium,
                      curve: AppCurves.standard,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Icon / spinner
                          if (_phase == _AsyncPhase.loading)
                            SizedBox(
                              width: 56,
                              height: 56,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: accentColor,
                              ),
                            )
                          else
                            _IconBadge(icon: icon, color: accentColor, isDark: isDark),

                          const SizedBox(height: AppSpacing.px20),

                          // Title
                          Text(
                            _title,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppTypography.fontDisplay,
                              fontSize: AppTypography.textXl,
                              fontWeight: AppTypography.bold,
                              color: AppColors.primary(context),
                              height: AppTypography.leadingSnug,
                            ),
                          ),

                          // Description
                          if (_description != null) ...[
                            const SizedBox(height: AppSpacing.px8),
                            Text(
                              _description!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AppTypography.fontBody,
                                fontSize: AppTypography.textMd,
                                fontWeight: AppTypography.regular,
                                color: AppColors.muted(context),
                                height: AppTypography.leadingRelaxed,
                              ),
                            ),
                          ],

                          // Close button (only after result)
                          if (_phase != _AsyncPhase.loading) ...[
                            const SizedBox(height: AppSpacing.px28),
                            _ActionButton(
                              label: 'Close',
                              filled: false,
                              isDark: isDark,
                              onTap: () => Navigator.of(context).pop(_phase == _AsyncPhase.success),
                            ),
                          ] else
                            const SizedBox(height: AppSpacing.px8),
                        ],
                      ),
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
