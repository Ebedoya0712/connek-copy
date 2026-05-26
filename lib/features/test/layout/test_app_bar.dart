import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class TestAppBar extends StatelessWidget {
  final String title;
  final List<TestMenuItem> menuItems;
  final int selectedIndex;
  final ValueChanged<int>? onMenuTap;

  const TestAppBar({
    super.key,
    this.title = '',
    this.menuItems = const [],
    this.selectedIndex = 0,
    this.onMenuTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: _GlassContainer(
          isDark: isDark,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 44,
                child: Row(
                  children: [
                    _Logo(isDark: isDark),
                    const Spacer(),
                    if (title.isNotEmpty) _Title(title: title, isDark: isDark),
                    const Spacer(),
                    const SizedBox(width: 24),
                  ],
                ),
              ),
              if (menuItems.isNotEmpty)
                _Menu(
                  items: menuItems,
                  selectedIndex: selectedIndex,
                  onTap: onMenuTap,
                  isDark: isDark,
                ),
            ],
          ),
        ),
      );
  }
}

// ── Data ────────────────────────────────────────────────────────────────────

class TestMenuItem {
  final IconData icon;
  final String label;
  const TestMenuItem({required this.icon, required this.label});
}

// ── Components ──────────────────────────────────────────────────────────────

class _GlassContainer extends StatelessWidget {
  final bool isDark;
  final Widget child;
  const _GlassContainer({required this.isDark, required this.child});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isDark
                ? CkBnk.bnk1.withValues(alpha: 0.14)
                : CkColors.neutral0.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: CkColors.neutral0.withValues(alpha: 0.2),
              width: 0.5,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  final bool isDark;
  const _Logo({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: Image.asset(
        isDark
            ? 'assets/images/conneck_logo_white.png'
            : 'assets/images/conneck_logo_dark.png',
        fit: BoxFit.contain,
      ),
    );
  }
}

class _Title extends StatelessWidget {
  final String title;
  final bool isDark;
  const _Title({required this.title, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
      ),
    );
  }
}

class _Menu extends StatelessWidget {
  final List<TestMenuItem> items;
  final int selectedIndex;
  final ValueChanged<int>? onTap;
  final bool isDark;

  const _Menu({
    required this.items,
    required this.selectedIndex,
    required this.onTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 4),
        itemBuilder: (context, i) {
          final item = items[i];
          final isActive = i == selectedIndex;
          return _MenuChip(
            icon: item.icon,
            label: item.label,
            isActive: isActive,
            isDark: isDark,
            onTap: () => onTap?.call(i),
          );
        },
      ),
    );
  }
}

class _MenuChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final bool isDark;
  final VoidCallback onTap;

  const _MenuChip({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final inactiveColor = isDark ? CkColors.white38 : CkColors.black38;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: isActive
              ? (isDark ? CkColors.white12 : CkColors.neutral1000.withValues(alpha: 0.06))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: isActive ? activeColor : inactiveColor),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                color: isActive ? activeColor : inactiveColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
