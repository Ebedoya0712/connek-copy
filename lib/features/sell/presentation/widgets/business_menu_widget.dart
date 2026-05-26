import 'package:animate_do/animate_do.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/ck_pressable.dart';
import '../../../../core/theme/locale_provider.dart';

class BusinessMenuWidget extends ConsumerWidget {
  final Function(int index) onTabSelected;
  final int selectedIndex;
  final bool asAppBarExtension;

  const BusinessMenuWidget({
    super.key,
    required this.onTabSelected,
    required this.selectedIndex,
    this.asAppBarExtension = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Theme Colors
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final inactiveTextColor = theme.textTheme.bodyMedium?.color ?? CkColors.neutral500;

    final t = ref.watch(translationProvider).value ?? {};

    final tabs = [
      {'icon': HugeIcons.strokeRoundedDashboardSquare01, 'label': t['biz_menu_overview'] ?? 'Overview'},
      {'icon': HugeIcons.strokeRoundedUserGroup, 'label': t['biz_menu_clients'] ?? 'Clients'},
      {'icon': HugeIcons.strokeRoundedReceiptDollar, 'label': t['biz_menu_sales'] ?? 'Sales'},
      {'icon': HugeIcons.strokeRoundedFile01, 'label': t['biz_menu_quotes'] ?? 'Quotes'},
      {'icon': HugeIcons.strokeRoundedPenTool01, 'label': t['biz_menu_services'] ?? 'Services'},
      {'icon': HugeIcons.strokeRoundedIdentityCard, 'label': t['biz_menu_team'] ?? 'Team'},
      {'icon': HugeIcons.strokeRoundedMegaphone01, 'label': t['biz_menu_marketing'] ?? 'Marketing'},
    ];

    final list = _DragHorizontalScroll(
      builder: (controller) => ListView.separated(
        controller: controller,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: tabs.length,
        shrinkWrap: true,
        separatorBuilder: (context, index) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final tab = tabs[index];
          final isActive = selectedIndex == index;

          return FadeInRight(
            duration: const Duration(milliseconds: 380),
            delay: Duration(milliseconds: 40 * index),
            from: 24,
            child: CkPressable(
              onTap: () => onTabSelected(index),
              pressedScale: 0.92,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: isActive
                      ? (isDark ? CkColors.neutral0 : CkColors.neutral1000)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(100),
                  boxShadow: isActive && !asAppBarExtension
                      ? [
                          BoxShadow(
                            color: CkColors.black12,
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                constraints: BoxConstraints(minWidth: isActive ? 120 : 56),
                child: Row(
                  children: [
                    AnimatedScale(
                      scale: isActive ? 1.05 : 1.0,
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutBack,
                      child: Icon(
                        tab['icon'] as IconData,
                        size: 20,
                        color: isActive
                            ? (isDark ? CkColors.neutral1000 : CkColors.neutral0)
                            : inactiveTextColor,
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      child: isActive
                          ? Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                child: Text(
                                  tab['label'] as String,
                                  key: ValueKey(tab['label']),
                                  style: TextStyle(
                                    color: isDark
                                        ? CkColors.neutral1000
                                        : CkColors.neutral0,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    final menuContainer = Container(
      height: 56,
      width: double.infinity,
      margin: EdgeInsets.symmetric(horizontal: asAppBarExtension ? 0 : 16),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: asAppBarExtension
            ? Colors.transparent
            : Theme.of(context).cardColor.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(100),
        border: asAppBarExtension
            ? null
            : Border.all(
                color: Theme.of(context).dividerColor.withValues(alpha: 0.12),
              ),
        boxShadow: asAppBarExtension
            ? null
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: list,
    );

    if (!asAppBarExtension) {
      return Center(child: menuContainer);
    }

    // When rendered as part of the primary header (AppLayout), the blur/border
    // should come from the parent glass container so everything reads as one.
    return Center(child: menuContainer);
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
