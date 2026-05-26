
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../../../core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class OfficeMenuWidget extends ConsumerStatefulWidget {
  final Function(int index) onTabSelected;
  final int selectedIndex;

  const OfficeMenuWidget({
    super.key,
    required this.onTabSelected,
    required this.selectedIndex,
  });

  @override
  ConsumerState<OfficeMenuWidget> createState() => _OfficeMenuWidgetState();
}

class _OfficeMenuWidgetState extends ConsumerState<OfficeMenuWidget> {
  late ScrollController _scrollController;

  static const _tabs = <({int index, IconData icon, String labelKey, String fallback})>[
    (index: 0, icon: HugeIcons.strokeRoundedDashboardSquare01, labelKey: 'office_tab_dashboard', fallback: 'Dashboard'),
    (index: 1, icon: HugeIcons.strokeRoundedBriefcase01, labelKey: 'office_tab_jobs', fallback: 'Jobs'),
    (index: 2, icon: HugeIcons.strokeRoundedFolder01, labelKey: 'office_tab_assets', fallback: 'Assets'),
    (index: 3, icon: HugeIcons.strokeRoundedRobot01, labelKey: 'office_tab_bots', fallback: 'Staff'),
    (index: 4, icon: HugeIcons.strokeRoundedStore01, labelKey: 'office_tab_marketplace', fallback: 'Marketplace'),
  ];

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  @override
  void didUpdateWidget(OfficeMenuWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _scrollToSelected();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToSelected() {
    if (!_scrollController.hasClients) return;

    // Estimate position based on index (rough calculation)
    // Most tabs are 56px, active is 120px + gaps
    const double approxTabWidth = 60.0;
    final double targetOffset = (widget.selectedIndex * approxTabWidth) - 100.0;
    final double clampedOffset = targetOffset.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );

    _scrollController.animateTo(
      clampedOffset,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    final shadTheme = ShadTheme.of(context);
    final inactiveTextColor = shadTheme.colorScheme.mutedForeground;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Center(
      child: Container(
            height: 52,
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: ShaderMask(
              shaderCallback: (Rect rect) {
                return const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    CkColors.neutral1000,
                    Colors.transparent,
                    Colors.transparent,
                    CkColors.neutral1000,
                  ],
                  stops: [0.0, 0.05, 0.95, 1.0],
                ).createShader(rect);
              },
              blendMode: BlendMode.dstOut,
              child: _DragHorizontalScroll(
                controller: _scrollController,
                builder: (controller) => SingleChildScrollView(
                  controller: controller,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: _tabs
                        .map(
                          (tab) => Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: _buildMenuOption(
                              context,
                              index: tab.index,
                              icon: tab.icon,
                              label: (t[tab.labelKey] ?? tab.fallback).toString(),
                              isActive: widget.selectedIndex == tab.index,
                              inactiveText: inactiveTextColor,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            ),
      ),
    );
  }

  Widget _buildMenuOption(
    BuildContext context, {
    required int index,
    required IconData icon,
    required String label,
    required bool isActive,
    required Color inactiveText,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: () => widget.onTabSelected(index),
      borderRadius: BorderRadius.circular(100),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(horizontal: isActive ? 16 : 10),
        decoration: BoxDecoration(
          gradient: isActive
              ? const LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700],
                )
              : null,
          color: isActive ? null : Colors.transparent,
          borderRadius: BorderRadius.circular(100),
          border: isActive ? null : null,
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: CkColors.primary500.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        constraints: BoxConstraints(minWidth: isActive ? 120 : 56),
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isActive ? CkColors.neutral0 : inactiveText,
              size: 18,
            ),
            if (isActive) ...[
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: CkColors.neutral0,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DragHorizontalScroll extends StatelessWidget {
  final Widget Function(ScrollController controller) builder;
  final ScrollController controller;

  const _DragHorizontalScroll({
    required this.builder,
    required this.controller,
  });

  void _handleDrag(DragUpdateDetails details) {
    if (!controller.hasClients) return;
    final max = controller.position.maxScrollExtent;
    final min = controller.position.minScrollExtent;
    final target = (controller.offset - details.delta.dx).clamp(min, max);
    controller.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _handleDrag,
      child: builder(controller),
    );
  }
}
