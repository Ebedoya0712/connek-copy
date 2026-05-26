import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// SpeedDialOption
// ─────────────────────────────────────────────────────────────────────────────

class SpeedDialOption {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const SpeedDialOption({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// BusinessSpeedDialFab
// ─────────────────────────────────────────────────────────────────────────────

class BusinessSpeedDialFab extends StatefulWidget {
  final List<SpeedDialOption> options;
  final double? bottomOffset;
  final double rightOffset;

  const BusinessSpeedDialFab({
    required this.options,
    this.bottomOffset,
    this.rightOffset = 20,
    super.key,
  });

  @override
  State<BusinessSpeedDialFab> createState() => _BusinessSpeedDialFabState();
}

class _BusinessSpeedDialFabState extends State<BusinessSpeedDialFab>
    with TickerProviderStateMixin {
  bool _isOpen = false;

  late final AnimationController _ctrl;
  late final AnimationController _shimmer;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  static const _kGradStart = CkColors.primary500;
  static const _kGradEnd = CkColors.secondary500;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _shimmer = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();

    _fade = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _shimmer.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _isOpen = !_isOpen);
    _isOpen ? _ctrl.forward() : _ctrl.reverse();
  }

  void _close() {
    if (!_isOpen) return;
    setState(() => _isOpen = false);
    _ctrl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final fabBottom = widget.bottomOffset ?? (84.0 + bottomPad + 16.0);

    return Stack(
      children: [
        // ── Blur backdrop ──────────────────────────────────────────────────
        AnimatedBuilder(
          animation: _fade,
          builder: (_, __) {
            if (_fade.value == 0) return const SizedBox.shrink();
            return Positioned.fill(
              child: GestureDetector(
                onTap: _close,
                behavior: HitTestBehavior.opaque,
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: 14 * _fade.value,
                    sigmaY: 14 * _fade.value,
                  ),
                  child: Container(
                    color: CkColors.neutral1000.withValues(alpha: 0.4 * _fade.value),
                  ),
                ),
              ),
            );
          },
        ),

        // ── Full-width glass panel (bottom sheet style) ───────────────────
        AnimatedBuilder(
          animation: _ctrl,
          builder: (_, __) {
            if (_ctrl.value == 0) return const SizedBox.shrink();
            return Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: FadeTransition(
                opacity: _fade,
                child: SlideTransition(
                  position: _slide,
                  child: _GlassPanel(
                    options: widget.options,
                    shimmer: _shimmer,
                    isDark: isDark,
                    bottomPad: bottomPad,
                    onClose: _close,
                    onAction: (opt) {
                      _close();
                      opt.onTap();
                    },
                  ),
                ),
              ),
            );
          },
        ),

        // ── FAB ────────────────────────────────────────────────────────────
        Positioned(
          right: widget.rightOffset,
          bottom: fabBottom,
          child: GestureDetector(
            onTap: _toggle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_kGradStart, _kGradEnd],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: _kGradStart.withValues(
                      alpha: _isOpen ? 0.65 : 0.35,
                    ),
                    blurRadius: _isOpen ? 32 : 16,
                    spreadRadius: _isOpen ? 2 : 0,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: AnimatedRotation(
                turns: _isOpen ? 0.125 : 0,
                duration: const Duration(milliseconds: 220),
                child: const Icon(
                  HugeIcons.strokeRoundedAdd01,
                  color: CkColors.neutral0,
                  size: 30,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _GlassPanel — full-width bottom sheet with liquid glass
// ─────────────────────────────────────────────────────────────────────────────

class _GlassPanel extends StatelessWidget {
  final List<SpeedDialOption> options;
  final Animation<double> shimmer;
  final bool isDark;
  final double bottomPad;
  final VoidCallback onClose;
  final void Function(SpeedDialOption) onAction;

  const _GlassPanel({
    required this.options,
    required this.shimmer,
    required this.isDark,
    required this.bottomPad,
    required this.onClose,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 52, sigmaY: 52),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.07)
                : CkColors.neutral0.withValues(alpha: 0.68),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border(
              top: BorderSide(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.14)
                    : CkColors.neutral0.withValues(alpha: 0.9),
                width: 1.2,
              ),
              left: BorderSide(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.08)
                    : CkColors.neutral0.withValues(alpha: 0.6),
              ),
              right: BorderSide(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.08)
                    : CkColors.neutral0.withValues(alpha: 0.6),
              ),
            ),
          ),
          child: Stack(
            children: [
              // Water shimmer
              AnimatedBuilder(
                animation: shimmer,
                builder: (_, __) {
                  final t = shimmer.value * 2 * pi;
                  return Positioned.fill(
                    child: ClipRRect(
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(32)),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment(cos(t) * 2, sin(t) * 0.8),
                            end: Alignment(-cos(t) * 2, -sin(t) * 0.8),
                            colors: [
                              CkColors.neutral0.withValues(alpha: 0),
                              CkColors.neutral0.withValues(
                                alpha: isDark ? 0.04 : 0.2,
                              ),
                              CkColors.neutral0.withValues(
                                alpha: isDark ? 0.01 : 0.06,
                              ),
                              CkColors.neutral0.withValues(alpha: 0),
                            ],
                            stops: const [0.0, 0.3, 0.65, 1.0],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),

              // Content
              Padding(
                padding: EdgeInsets.fromLTRB(
                  24, 16, 24, bottomPad + 28,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Drag handle
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.2)
                              : CkColors.black12,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Header: title + close button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Acciones rápidas',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                          ),
                        ),
                        GestureDetector(
                          onTap: onClose,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.1)
                                  : CkColors.neutral1000.withValues(alpha: 0.07),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              HugeIcons.strokeRoundedCancel01,
                              size: 17,
                              color: isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.7)
                                  : CkColors.neutral1000.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),

                    // Grid — 3 columns
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 20,
                        crossAxisSpacing: 16,
                        childAspectRatio: 0.82,
                      ),
                      itemCount: options.length,
                      itemBuilder: (_, i) => _ActionTile(
                        option: options[i],
                        isDark: isDark,
                        onTap: () => onAction(options[i]),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ActionTile — iOS app-icon style tile (no card, just icon + label)
// ─────────────────────────────────────────────────────────────────────────────

class _ActionTile extends StatefulWidget {
  final SpeedDialOption option;
  final bool isDark;
  final VoidCallback onTap;

  const _ActionTile({
    required this.option,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_ActionTile> createState() => _ActionTileState();
}

class _ActionTileState extends State<_ActionTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.88 : 1.0,
        duration: const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // iOS app icon: rounded square, solid color, white icon
            Expanded(
              child: AspectRatio(
                aspectRatio: 1,
                child: Container(
                  decoration: BoxDecoration(
                    color: widget.option.color,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: widget.option.color.withValues(alpha: 0.38),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(
                      widget.option.icon,
                      color: CkColors.neutral0,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.option.label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: widget.isDark
                    ? CkColors.neutral0.withValues(alpha: 0.85)
                    : CkColors.neutral1000.withValues(alpha: 0.75),
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
