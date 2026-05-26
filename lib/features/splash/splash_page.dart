import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> with TickerProviderStateMixin {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  late AnimationController _bgAnim;
  late AnimationController _enterAnim;
  late Animation<double> _fade;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: Brightness.dark,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    _bgAnim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();

    _enterAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _fade = CurvedAnimation(parent: _enterAnim, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _enterAnim, curve: Curves.easeOutCubic));

    _enterAnim.forward();

    // Auto-advance to page 2 after 4 seconds
    Future.delayed(const Duration(milliseconds: 4000), () {
      if (mounted && _currentPage == 0) _goTo(1);
    });
  }

  @override
  void dispose() {
    _bgAnim.dispose();
    _enterAnim.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 800),
      curve: Curves.fastOutSlowIn,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationProvider).valueOrNull ?? const {};

    return Scaffold(
      backgroundColor: CkColors.neutral1000,
      body: PageView(
        controller: _pageController,
        onPageChanged: (i) => setState(() => _currentPage = i),
        children: [_buildIntroPage(t), _buildSplitPage(t)],
      ),
    );
  }

  // ── Screen 1 — Intro ───────────────────────────────────────────────────────

  Widget _buildIntroPage(Map<String, String> t) {
    return Stack(
      children: [
        _buildDynamicBg(),
        // 1. Extra Depth Gradient
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  CkColors.neutral1000.withValues(alpha: 0.8),
                  Colors.transparent,
                  CkColors.neutral1000.withValues(alpha: 0.9),
                ],
              ),
            ),
          ),
        ),

        FadeTransition(
          opacity: _fade,
          child: SlideTransition(
            position: _slide,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Column(
                  children: [
                    const Spacer(flex: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        t['splash_headline'] ?? 'CONNECT.\nDISCOVER.\nLEARN.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: CkColors.neutral0,
                          fontSize: 68,
                          fontWeight: FontWeight.w900,
                          height: 0.85,
                          letterSpacing: -2.0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    Text(
                      t['splash_subtitle'] ?? 'The platform that connects the best\nprofessionals with local clients.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0.withValues(alpha: 0.4),
                        fontSize: 16,
                        height: 1.5,
                      ),
                    ),
                    const Spacer(flex: 3),
                    _Dots(current: _currentPage, count: 2),
                    const SizedBox(height: 32),
                    _PrimaryButton(
                      text: t['splash_start'] ?? 'Get started',
                      onTap: () => _goTo(1),
                    ),
                    const SizedBox(height: 48),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Screen 2 — Split ───────────────────────────────────────────────────────

  Widget _buildSplitPage(Map<String, String> t) {
    final mq = MediaQuery.of(context);
    final isWide = mq.size.width >= 600;
    // Match sell-mode palette: indigo → violet → purple → pink
    const kIndigo = CkColors.primary600; // indigo-600
    const kViolet = CkColors.secondary600; // violet-600 (primary)
    // Max width for the content column on wide screens
    const maxW = 520.0;

    return Stack(
      children: [
        _buildDynamicBg(),
        SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isWide ? maxW : double.infinity),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    const Spacer(flex: 3),
                    // Logo pill centered
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                          decoration: BoxDecoration(
                            color: CkColors.neutral0.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: CkColors.neutral0.withOpacity(0.2), width: 1.2),
                          ),
                          child: Image.asset(
                            'assets/images/conneck_logo_white.png',
                            height: 22,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Text(
                              'CONNEK',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: CkColors.neutral0, fontSize: 11,
                                fontWeight: FontWeight.w900, letterSpacing: 6.0,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    // Two stacked cards — slightly bigger
                    _GlassPanelCompact(
                      icon: HugeIcons.strokeRoundedUserSearch01,
                      iconColor: kIndigo,
                      title: t['splash_find_book'] ?? 'Find & Book',
                      subtitle: t['splash_find_book_sub'] ??
                          'Discover expert professionals and book quality services in seconds.',
                    ),
                    const SizedBox(height: 16),
                    _GlassPanelCompact(
                      icon: HugeIcons.strokeRoundedChartIncrease,
                      iconColor: kViolet,
                      title: t['splash_grow_business'] ?? 'Grow Your Business',
                      subtitle: t['splash_grow_business_sub'] ??
                          'Take your business to the next level with advanced digital tools.',
                    ),
                    const Spacer(flex: 2),
                    // ── Buttons ──
                    _Dots(current: _currentPage, count: 2),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: _SecondaryButton(
                            text: t['splash_sign_in'] ?? 'Sign in',
                            onTap: () => context.push('/login'),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _PrimaryButton(
                            text: t['splash_sign_up'] ?? 'Get started',
                            onTap: () => context.push('/register'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: () => context.go('/'),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            t['splash_explore'] ?? 'Explore without an account',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: CkColors.neutral0.withValues(alpha: 0.45),
                              fontSize: 13, fontWeight: FontWeight.w500, letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(HugeIcons.strokeRoundedArrowRight01,
                            size: 14, color: CkColors.neutral0.withValues(alpha: 0.45)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDynamicBg() {
    final mq = MediaQuery.of(context);
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _bgAnim,
        builder: (context, _) {
          return Stack(
            children: [
              Container(color: CkColors.neutral1000),
              // Sell-mode palette blobs: indigo → violet → purple → pink
              _PositionedBlob(
                color: CkColors.primary600.withOpacity(0.55),
                size: mq.size.width * 1.8,
                top: -mq.size.height * 0.4 + 180 * sin(_bgAnim.value * 2 * pi),
                left: -mq.size.width * 0.5 + 120 * cos(_bgAnim.value * pi),
              ),
              _PositionedBlob(
                color: CkColors.secondary600.withOpacity(0.55),
                size: mq.size.width * 1.5,
                bottom:
                    -mq.size.height * 0.3 + 220 * cos(_bgAnim.value * 2 * pi),
                right: -mq.size.width * 0.4 + 140 * sin(_bgAnim.value * pi),
              ),
              _PositionedBlob(
                color: CkColors.secondary600.withOpacity(0.45),
                size: mq.size.width * 1.2,
                top: mq.size.height * 0.2 + 250 * sin(_bgAnim.value * pi * 0.5),
                left: -mq.size.width * 0.6 + 200 * cos(_bgAnim.value * pi),
              ),
              _PositionedBlob(
                color: CkColors.secondary500.withOpacity(0.28),
                size: mq.size.width * 0.9,
                bottom: mq.size.height * 0.1,
                left: mq.size.width * 0.3,
              ),
              // Glass-style overlay to tie it together
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        CkColors.neutral1000.withOpacity(0.85),
                        CkColors.neutral1000.withOpacity(0.35),
                        CkColors.neutral1000.withOpacity(0.95),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ── UI Components ───────────────────────────────────────────────────────────
//  (removed unused _SplashImageCarousel)

class _GlassPanelCompact extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  const _GlassPanelCompact({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: CkColors.neutral0.withOpacity(0.05),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: CkColors.neutral0.withOpacity(0.12)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: iconColor.withOpacity(0.35),
                      blurRadius: 20,
                      spreadRadius: -4,
                    ),
                  ],
                ),
                child: Icon(icon, color: CkColors.neutral0, size: 26),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0.withOpacity(0.5),
                        fontSize: 14,
                        height: 1.45,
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

class _PositionedBlob extends StatelessWidget {
  final Color color;
  final double size;
  final double? top;
  final double? left;
  final double? right;
  final double? bottom;

  const _PositionedBlob({
    required this.color,
    required this.size,
    this.top,
    this.left,
    this.right,
    this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top,
      left: left,
      right: right,
      bottom: bottom,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withOpacity(0)],
            stops: const [0.3, 1.0],
          ),
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _PrimaryButton({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [CkColors.primary500, CkColors.primary700],
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.primary500.withOpacity(0.4),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Center(
            child: Text(
              text,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _SecondaryButton({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: CkColors.neutral0.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CkColors.neutral0.withOpacity(0.15)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Center(
            child: Text(
              text,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  final int current;
  final int count;

  const _Dots({required this.current, required this.count});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        final active = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutExpo,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          width: active ? 28 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: active ? CkColors.neutral0 : CkColors.neutral0.withOpacity(0.2),
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}
