import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/utils/display_name.dart';

import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/layout_provider.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ═══════════════════════════════════════════════════════════════════════════════
// SideMenu — left-side navigation drawer (burger mode)
//
// Slides in from the bottom and hides upward, driven by navbarVisibilityProvider.
// ═══════════════════════════════════════════════════════════════════════════════

class SideMenu extends ConsumerStatefulWidget {
  const SideMenu({super.key});

  @override
  ConsumerState<SideMenu> createState() => _SideMenuState();
}

class _SideMenuState extends ConsumerState<SideMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    // Slide: starts off-screen below (Offset(0, 1)), ends at origin.
    // When hiding, reverses → slides upward (Offset(0, -0.3)) for that
    // "swallowed by the top" futuristic feel.
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 1),   // enter from bottom
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ));

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      reverseCurve: const Interval(0.4, 1.0, curve: Curves.easeIn),
    ));

    // Play the intro on first build.
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isVisible = ref.watch(navbarVisibilityProvider);

    // Drive the animation based on navbar visibility.
    if (isVisible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profileAsync = ref.watch(profileProvider);
    final screenWidth = MediaQuery.of(context).size.width;

    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.08);

    return SlideTransition(
      position: _slideAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: SizedBox(
          width: screenWidth * 0.6,
          child: Column(
            children: [
              const SizedBox(height: 60),

              // ── Profile at top ──────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: profileAsync.when(
                  data: (user) {
                    // Centralised resolver — never returns "Guest"
                    // when a Supabase session exists. Falls through:
                    // firstName lastName → profile email local-part →
                    // auth email local-part → user metadata name →
                    // 'Tú'. See core/utils/display_name.dart.
                    final displayName = resolveDisplayName(profile: user);
                    final avatarUrl = user?.photoId;
                    final initials = resolveDisplayInitial(profile: user);

                    return Column(
                      children: [
                        _ProfileAvatar(
                          url: avatarUrl,
                          initials: initials,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                          ),
                        ),
                      ],
                    );
                  },
                  loading: () => const SizedBox(height: 60),
                  error: (_, __) => const SizedBox(height: 60),
                ),
              ),

              const SizedBox(height: 28),

              // ── Menu sections ───────────────────────────────────────
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _MenuSection(
                        title: 'Buy',
                        isDark: isDark,
                        borderColor: borderColor,
                        items: const [
                          _MenuItem(
                            icon: HugeIcons.strokeRoundedCalendar01,
                            label: 'Booking',
                          ),
                          _MenuItem(
                            icon: HugeIcons.strokeRoundedTask01,
                            label: 'Oportunidades',
                          ),
                          _MenuItem(
                            icon: HugeIcons.strokeRoundedReceiptDollar,
                            label: 'Receipts',
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _MenuSection(
                        title: 'Sell',
                        isDark: isDark,
                        borderColor: borderColor,
                        items: const [
                          _MenuItem(
                            icon: HugeIcons.strokeRoundedPenTool01,
                            label: 'Services',
                          ),
                          _MenuItem(
                            icon: HugeIcons.strokeRoundedUserSearch01,
                            label: 'Leads',
                          ),
                          _MenuItem(
                            icon: HugeIcons.strokeRoundedUserGroup,
                            label: 'Clients',
                          ),
                          _MenuItem(
                            icon: HugeIcons.strokeRoundedInvoice01,
                            label: 'Invoices',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Menu section — title + horizontal grid of square buttons
// ═══════════════════════════════════════════════════════════════════════════════

class _MenuSection extends StatelessWidget {
  final String title;
  final bool isDark;
  final Color borderColor;
  final List<_MenuItem> items;

  const _MenuSection({
    required this.title,
    required this.isDark,
    required this.borderColor,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final titleColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.4)
        : CkColors.neutral1000.withValues(alpha: 0.35);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: titleColor,
            ),
          ),
        ),
        // Horizontal wrap of square tiles
        Wrap(
          spacing: 0,
          runSpacing: 0,
          children: [
            for (int i = 0; i < items.length; i++)
              _MenuTile(
                icon: items[i].icon,
                label: items[i].label,
                isDark: isDark,
                borderColor: borderColor,
                onTap: items[i].onTap,
              ),
          ],
        ),
      ],
    );
  }
}

class _MenuItem {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _MenuItem({
    required this.icon,
    required this.label,
    this.onTap,
  });
}

// ═══════════════════════════════════════════════════════════════════════════════
// Menu tile — square button with icon + label, no background, border only
// ═══════════════════════════════════════════════════════════════════════════════

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final Color borderColor;
  final VoidCallback? onTap;

  const _MenuTile({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.7)
        : CkColors.neutral1000.withValues(alpha: 0.55);
    final labelColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.85)
        : CkColors.neutral1000.withValues(alpha: 0.75);

    // Calculate tile size: fill half the available width per row
    final menuWidth = MediaQuery.of(context).size.width * 0.6 - 32; // 16px padding each side
    final tileSize = menuWidth / 3;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: tileSize,
        height: tileSize,
        decoration: BoxDecoration(
          border: Border.all(color: borderColor, width: 0.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(height: 5),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: labelColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Profile avatar
// ═══════════════════════════════════════════════════════════════════════════════

class _ProfileAvatar extends StatelessWidget {
  final String? url;
  final String initials;
  final bool isDark;

  const _ProfileAvatar({
    required this.url,
    required this.initials,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    const size = 36.0;

    if (url != null && url!.isNotEmpty) {
      return ClipOval(
        child: CachedNetworkImage(
          imageUrl: url!,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorWidget: (_, _, _) => _initialsCircle(size),
        ),
      );
    }
    return _initialsCircle(size);
  }

  Widget _initialsCircle(double size) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [AppColors.color1, AppColors.color2],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: CkColors.neutral0,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
