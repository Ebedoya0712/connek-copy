import 'dart:ui';
import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Data classes
// ─────────────────────────────────────────────────────────────────────────────

class QuickAction {
  final String label;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  const QuickAction({
    required this.label,
    required this.icon,
    required this.colors,
    required this.onTap,
  });
}

class QuickSection {
  final String title;
  final List<QuickAction> actions;

  const QuickSection({required this.title, required this.actions});
}

// ─────────────────────────────────────────────────────────────────────────────
// QuickActionsSheet — full-screen, glassmorphism background
// ─────────────────────────────────────────────────────────────────────────────

class QuickActionsSheet extends StatelessWidget {
  final String heading;
  final List<QuickSection> sections;

  const QuickActionsSheet({
    super.key,
    required this.heading,
    required this.sections,
  });

  static Future<void> show(
    BuildContext context, {
    required String heading,
    required List<QuickSection> sections,
  }) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'QuickActions',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 360),
      pageBuilder: (_, __, ___) =>
          QuickActionsSheet(heading: heading, sections: sections),
      transitionBuilder: (ctx, anim, _, child) {
        final curve = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: Tween<double>(begin: 0, end: 1).animate(curve),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.03),
              end: Offset.zero,
            ).animate(curve),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    // ── Glass backdrop on the SHEET, not on tiles ──────────────────────────
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
      child: Container(
        color: isDark
            ? CkColors.neutral1000.withValues(alpha: 0.55)
            : CkColors.white60,
        child: Column(
          children: [
            SizedBox(height: topPad + 12),
            _TopChrome(heading: heading, isDark: isDark),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(18, 4, 18, bottomPad + 28),
                children: [
                  for (final section in sections) ...[
                    _Section(section: section, isDark: isDark),
                    const SizedBox(height: 28),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Top chrome
// ─────────────────────────────────────────────────────────────────────────────

class _TopChrome extends StatelessWidget {
  final String heading;
  final bool isDark;

  const _TopChrome({required this.heading, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Close button — right aligned, easy thumb reach
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isDark
                      ? CkColors.white12
                      : CkColors.neutral1000.withValues(alpha: 0.07),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? CkColors.white10
                        : CkColors.neutral1000.withValues(alpha: 0.05),
                    width: 0.7,
                  ),
                ),
                child: Icon(
                  HugeIcons.strokeRoundedCancel01,
                  size: 17,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.55)
                      : CkColors.black45,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Heading below the close button
          Text(
            heading,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.95)
                  : CkColors.neutral1000.withValues(alpha: 0.88),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section
// ─────────────────────────────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  final QuickSection section;
  final bool isDark;

  const _Section({required this.section, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              section.title.toUpperCase(),
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.1,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.35)
                    : CkColors.neutral1000.withValues(alpha: 0.28),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                height: 0.5,
                color: isDark
                    ? CkColors.white10
                    : CkColors.neutral1000.withValues(alpha: 0.08),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisSpacing: 16,
            crossAxisSpacing: 12,
            childAspectRatio: 0.72,
          ),
          itemCount: section.actions.length,
          itemBuilder: (_, i) => _ActionTile(
            action: section.actions[i],
            isDark: isDark,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Action tile — iOS app-icon style, solid gradient, no glass on tiles
// ─────────────────────────────────────────────────────────────────────────────

class _ActionTile extends StatefulWidget {
  final QuickAction action;
  final bool isDark;

  const _ActionTile({required this.action, required this.isDark});

  @override
  State<_ActionTile> createState() => _ActionTileState();
}

class _ActionTileState extends State<_ActionTile> {
  bool _pressed = false;
  bool _hovered = false;

  bool get _active => _pressed || _hovered;

  @override
  Widget build(BuildContext context) {
    final colors = widget.action.colors;
    final isDark = widget.isDark;
    final active = _pressed || _hovered;

    final decoration = BoxDecoration(
      shape: BoxShape.circle,
      color: active
          ? null
          : (isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral0.withValues(alpha: 0.55)),
      gradient: active
          ? LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            )
          : null,
      border: Border.all(
        color: active
            ? CkColors.white30
            : isDark
                ? CkColors.neutral0.withValues(alpha: 0.09)
                : CkColors.neutral0.withValues(alpha: 0.90),
        width: 0.7,
      ),
      boxShadow: active
          ? [
              BoxShadow(
                color: colors.first.withValues(alpha: 0.45),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ]
          : [
              BoxShadow(
                color: CkColors.neutral1000.withValues(alpha: isDark ? 0.15 : 0.05),
                blurRadius: 5,
                offset: const Offset(0, 2),
              ),
            ],
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.action.onTap,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.91 : 1.0,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 170),
                      child: ClipOval(
                        key: ValueKey(active),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                          child: Container(
                            decoration: decoration,
                            child: Center(
                              child: Icon(
                                widget.action.icon,
                                color: active
                                    ? CkColors.neutral0
                                    : isDark
                                        ? CkColors.neutral0.withValues(alpha: 0.65)
                                        : CkColors.black45,
                                size: 32,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.action.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10.5,
                  height: 1.25,
                  fontWeight: FontWeight.w500,
                  color: isDark
                      ? CkColors.white70
                      : CkColors.neutral1000.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
