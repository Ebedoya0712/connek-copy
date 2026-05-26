
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Cantidad máxima de tabs visibles a la vez. Si hay más, aparecen chevrons.
const int _kMaxVisibleTabs = 3;

class PillMenuWidget extends ConsumerStatefulWidget {
  final Function(int index) onTabSelected;
  final int selectedIndex;
  final bool asAppBarExtension;
  final List<Map<String, dynamic>> items;

  const PillMenuWidget({
    super.key,
    required this.items,
    required this.onTabSelected,
    required this.selectedIndex,
    this.asAppBarExtension = false,
  });

  @override
  ConsumerState<PillMenuWidget> createState() => _PillMenuWidgetState();
}

class _PillMenuWidgetState extends ConsumerState<PillMenuWidget> {
  late final ScrollController _scrollController;
  bool _canScrollLeft = false;
  bool _canScrollRight = false;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_updateChevrons);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateChevrons();
      _scrollToSelected();
    });
  }

  @override
  void didUpdateWidget(covariant PillMenuWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
    }
  }

  void _updateChevrons() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final left = pos.pixels > 4;
    final right = pos.pixels < pos.maxScrollExtent - 4;

    // Microruido al llegar a los límites (rebote)
    if ((_canScrollLeft && !left) || (_canScrollRight && !right)) {
      HapticFeedback.lightImpact();
    }

    if (left != _canScrollLeft || right != _canScrollRight) {
      setState(() {
        _canScrollLeft = left;
        _canScrollRight = right;
      });
    }
  }

  /// Auto-scroll hacia el tab activo cuando cambia, para que siempre esté
  /// visible.
  void _scrollToSelected() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= 0) return;
    final ratio = widget.items.length <= 1
        ? 0.0
        : widget.selectedIndex / (widget.items.length - 1);
    final target = pos.maxScrollExtent * ratio.clamp(0.0, 1.0);
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateChevrons);
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollBy(double delta) {
    if (!_scrollController.hasClients) return;
    HapticFeedback.lightImpact();
    final target = (_scrollController.offset + delta).clamp(
      _scrollController.position.minScrollExtent,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final list = LayoutBuilder(
      builder: (ctx, constraints) {
        // Ancho de cada item para que entren exactamente _kMaxVisibleTabs
        // a la vez (en pantallas anchas se ven 4-5 si caben).
        final itemWidth = constraints.maxWidth / _kMaxVisibleTabs;

        final scrollList = AnimatedBuilder(
          animation: _scrollController,
          builder: (context, child) {
            double leftOpacity = 1.0;
            double rightOpacity = 1.0;
            if (_scrollController.hasClients) {
              final pos = _scrollController.position;
              leftOpacity = (pos.pixels / 20).clamp(0.0, 1.0);
              rightOpacity = ((pos.maxScrollExtent - pos.pixels) / 20).clamp(
                0.0,
                1.0,
              );
            }
            return ShaderMask(
              shaderCallback: (Rect bounds) {
                return LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    CkColors.neutral0.withValues(alpha: 1.0 - leftOpacity),
                    CkColors.neutral0,
                    CkColors.neutral0,
                    CkColors.neutral0.withValues(alpha: 1.0 - rightOpacity),
                  ],
                  stops: const [0.0, 0.05, 0.95, 1.0],
                ).createShader(bounds);
              },
              blendMode: BlendMode.dstIn,
              child: child,
            );
          },
          child: ListView.builder(
            controller: _scrollController,
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            itemCount: widget.items.length,
            itemBuilder: (context, index) {
              final tab = widget.items[index];
              final isActive = widget.selectedIndex == index;
              final IconData? iconData = tab['icon'] as IconData?;
              final String label = tab['label'] as String? ?? '';
              return SizedBox(
                width: itemWidth,
                child: _PillItem(
                  isActive: isActive,
                  iconData: iconData,
                  label: label,
                  isDark: isDark,
                  index: index,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onTabSelected(index);
                  },
                ),
              );
            },
          ),
        );

        // En desktop / web habilitar:
        //  - Drag con click (click izquierdo arrastra para scrollear)
        //  - Rueda del mouse vertical → scroll horizontal
        return ScrollConfiguration(
          behavior: const _DraggableScrollBehavior(),
          child: Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent && _scrollController.hasClients) {
                final pos = _scrollController.position;
                final newOffset =
                    (_scrollController.offset + event.scrollDelta.dy).clamp(
                      pos.minScrollExtent,
                      pos.maxScrollExtent,
                    );
                _scrollController.jumpTo(newOffset);
              }
            },
            child: scrollList,
          ),
        );
      },
    );

    final content = Stack(
      children: [
        Positioned.fill(child: list),
        // Chevron izquierdo (solo si se puede scrollear hacia la izquierda)
        if (_canScrollLeft)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: _ScrollChevron(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              isDark: isDark,
              onTap: () => _scrollBy(-160),
            ),
          ),
        // Chevron derecho
        if (_canScrollRight)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            child: _ScrollChevron(
              icon: HugeIcons.strokeRoundedArrowRight01,
              isDark: isDark,
              onTap: () => _scrollBy(160),
            ),
          ),
      ],
    );

    if (widget.asAppBarExtension) {
      return SizedBox(
        height: AppComponents.appBarMenuHeight,
        width: double.infinity,
        child: content,
      );
    }

    return SizedBox(
      height: AppComponents.appBarMenuHeight,
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: content,
      ),
    );
  }
}

/// ScrollBehavior que permite arrastrar el scroll con el click izquierdo en
/// web/desktop (por defecto Flutter solo deja arrastrar con touch). Esto hace
/// que los tabs sean fáciles de "rotar" con el mouse en PC.
class _DraggableScrollBehavior extends MaterialScrollBehavior {
  const _DraggableScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    // Sin scrollbar — los chevrons grises ya indican que se puede scrollear.
    return child;
  }
}

/// Indicador gris que aparece en los bordes cuando hay más tabs por scrollear.
class _ScrollChevron extends StatefulWidget {
  final IconData icon;
  final bool isDark;
  final VoidCallback onTap;

  const _ScrollChevron({
    required this.icon,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_ScrollChevron> createState() => _ScrollChevronState();
}

class _ScrollChevronState extends State<_ScrollChevron> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final iconColor = widget.isDark
        ? CkColors.neutral0.withValues(alpha: _isHovered ? 1.0 : 0.6)
        : CkColors.neutral1000.withValues(alpha: _isHovered ? 1.0 : 0.4);

    final isLeft = widget.icon == HugeIcons.strokeRoundedArrowLeft01;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: _isHovered ? 1.15 : 1.0,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          child: Container(
            width: 48,
            alignment: isLeft ? Alignment.centerLeft : Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Icon(widget.icon, size: 20, color: iconColor),
          ),
        ),
      ),
    );
  }
}

class _PillItem extends StatefulWidget {
  final bool isActive;
  final IconData? iconData;
  final String label;
  final bool isDark;
  final VoidCallback onTap;
  final int index;

  const _PillItem({
    required this.isActive,
    required this.iconData,
    required this.label,
    required this.isDark,
    required this.onTap,
    required this.index,
  });

  @override
  State<_PillItem> createState() => _PillItemState();
}

class _PillItemState extends State<_PillItem> {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _hasAppeared = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 50 + (60 * widget.index)), () {
      if (mounted) setState(() => _hasAppeared = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    const duration = Duration(milliseconds: 250);
    const curve = Curves.easeOutBack;

    final activeBg = widget.isDark
        ? CkColors.white12
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final hoverBg = widget.isDark
        ? CkColors.neutral0.withValues(alpha: 0.05)
        : CkColors.neutral1000.withValues(alpha: 0.03);

    final activeColor = widget.isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final inactiveColor = widget.isDark
        ? CkColors.neutral0.withValues(alpha: 0.45)
        : CkColors.black38;

    final scale = _isPressed ? 0.94 : (_isHovered ? 1.03 : 1.0);

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 400),
      opacity: _hasAppeared ? 1.0 : 0.0,
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        offset: _hasAppeared ? Offset.zero : const Offset(0, 0.3),
        child: MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: GestureDetector(
            onTapDown: (_) {
              setState(() => _isPressed = true);
            },
            onTapUp: (_) {
              setState(() => _isPressed = false);
              widget.onTap();
            },
            onTapCancel: () => setState(() => _isPressed = false),
            behavior: HitTestBehavior.opaque,
            child: AnimatedScale(
              scale: scale,
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              child: AnimatedContainer(
                duration: duration,
                curve: curve,
                height: 44,
                margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: widget.isActive
                      ? activeBg
                      : (_isHovered ? hoverBg : Colors.transparent),
                  borderRadius: BorderRadius.circular(24),
                  border: widget.isActive
                      ? Border.all(
                          color: widget.isDark
                              ? CkColors.neutral0.withValues(alpha: 0.08)
                              : CkColors.neutral1000.withValues(alpha: 0.04),
                        )
                      : Border.all(color: Colors.transparent),
                  boxShadow: widget.isActive && !widget.isDark
                      ? [
                          BoxShadow(
                            color: CkColors.neutral1000.withValues(alpha: 0.03),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.iconData != null) ...[
                      AnimatedSwitcher(
                        duration: duration,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: animation,
                            child: child,
                          ),
                        ),
                        child: Icon(
                          widget.iconData,
                          key: ValueKey(widget.isActive),
                          size: 17,
                          color: widget.isActive ? activeColor : inactiveColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (widget.label.isNotEmpty)
                      // Each pill has a fixed slot width (1/_kMaxVisibleTabs
                      // of the bar) — wrapping in Flexible+FittedBox keeps
                      // the label inside the active pill background and
                      // shrinks it if needed instead of overflowing the
                      // rounded rect.
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: AnimatedDefaultTextStyle(
                            duration: duration,
                            curve: curve,
                            style: TextStyle(
                              color: widget.isActive
                                  ? activeColor
                                  : inactiveColor,
                              fontWeight: widget.isActive
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              fontSize: 14,
                              letterSpacing: 0.1,
                            ),
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DragHorizontalScroll extends StatefulWidget {
  final Widget Function(ScrollController controller) builder;
  const _DragHorizontalScroll({required this.builder});

  @override
  State<_DragHorizontalScroll> createState() => _DragHorizontalScrollState();
}

class _DragHorizontalScrollState extends State<_DragHorizontalScroll> {
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ScrollController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleDrag(DragUpdateDetails details) {
    if (!_controller.hasClients) return;
    final max = _controller.position.maxScrollExtent;
    final min = _controller.position.minScrollExtent;
    final target = (_controller.offset - details.delta.dx).clamp(min, max);
    _controller.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _handleDrag,
      child: widget.builder(_controller),
    );
  }
}
