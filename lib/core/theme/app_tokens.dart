import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

// =============================================================================
// APP TOKENS — Single source of truth for the entire design system.
//
// Think of this as tailwind.config.js for Flutter.
// Every color, font size, radius, shadow, spacing and duration used in the app
// should be defined here first and referenced everywhere else.
//
// Usage:
//   color: AppColors.primary(context)           ← theme-aware semantic color
//   color: AppPalette.blue500                   ← raw palette value
//   fontSize: AppTypography.textLg              ← 16px
//   borderRadius: AppRadius.card                ← 16px
//   duration: AppDurations.normal               ← 200ms
// =============================================================================

class AppComponents {
  AppComponents._();

  static const double bottomNavBarHeight = 80;
  static const double appBarHeaderHeight = 60;
  static const double appBarMenuHeight = 48;
  static const double appHorizontalPadding = 20;
  static const double bottomSheetHeightFactor = 0.88;
}

// ─────────────────────────────────────────────────────────────────────────────
// PALETTE — Raw color values (no semantic meaning yet)
// Like Tailwind's full color palette (zinc, blue, purple, etc.)
// ─────────────────────────────────────────────────────────────────────────────

class AppPalette {
  AppPalette._();

  // Neutrals
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color neutral50 = Color(0xFFF9F9F9);
  static const Color neutral100 = Color(0xFFF5F5F5); // scaffold light
  static const Color neutral200 = Color(0xFFE5E5E5);
  static const Color neutral300 = Color(0xFFD4D4D4);
  static const Color neutral400 = Color(0xFFA3A3A3);
  static const Color neutral500 = Color(0xFF737373);
  static const Color neutral600 = Color(0xFF525252);
  static const Color neutral700 = Color(0xFF404040);
  static const Color neutral800 = Color(0xFF1E1E1E); // surface dark
  static const Color neutral900 = Color(0xFF121212); // scaffold dark

  // Blue
  static const Color blue50 = Color(0xFFEFF6FF);
  static const Color blue100 = Color(0xFFDBEAFE);
  static const Color blue400 = Color(0xFF60A5FA);
  static const Color blue500 = Color(0xFF3B82F6);
  static const Color blue600 = Color(0xFF2563EB);
  static const Color blueAccent = Color(0xFF448AFF);

  // Brand Indigo / Navy (buy-side, client)
  static const Color navy950 = Color(0xFF080A10);
  static const Color navy900 = Color(0xFF0A1628);
  static const Color navy800 = Color(0xFF1A3A5C);
  static const Color navy700 = Color(0xFF2C5282);

  // Brand Purple (sell-side, business)
  static const Color purple950 = Color(0xFF14082E);
  static const Color purple900 = Color(0xFF2D1858);
  static const Color purple800 = Color(0xFF44337A);
  static const Color purple600 = Color(0xFF7C3AED);

  // Status colors
  static const Color green400 = Color(0xFF4ADE80);
  static const Color green500 = Color(0xFF22C55E);
  static const Color green600 = Color(0xFF16A34A);
  static const Color red400 = Color(0xFFF87171);
  static const Color red500 = Color(0xFFEF4444);
  static const Color amber400 = Color(0xFFFBBF24);
  static const Color amber500 = Color(0xFFF59E0B);
}

// ─────────────────────────────────────────────────────────────────────────────
// SEMANTIC COLORS — Map palette values to roles.
// Use these throughout the app, not raw palette values.
// Like Tailwind's CSS variables (--background, --primary, etc.)
// ─────────────────────────────────────────────────────────────────────────────

class AppColors {
  AppColors._();

  // ── Backgrounds — UNIFICADO: misma cosa en TODA la app por modo. ─────
  // Cualquier Scaffold que necesite override debe usar estos. No inventes.
  // Dark = `CkBnk.bnk1` (#26262B) — paleta brand-neutral oficial.
  // Light = `CkColors.neutral50` — slate más claro.
  static const Color darkBackground = CkBnk.bnk1;          // #26262B
  static const Color lightBackground = Color(0xFFF8FAFC);  // = CkColors.neutral50

  // ── Light mode tokens ────────────────────────────────────────────────────
  static const Color primaryLight = AppPalette.black;
  static const Color onPrimaryLight = AppPalette.white;
  static const Color secondaryLight = AppPalette.blueAccent;
  static const Color surfaceLight = AppPalette.white;
  static const Color scaffoldLight = AppPalette.neutral100;
  static const Color outlineLight = AppPalette.neutral300;
  static const Color mutedLight = AppPalette.neutral500;

  // ── Dark mode tokens ─────────────────────────────────────────────────────
  // Backed por la escala oficial `CkBnk` (#26262B family). Esto unifica
  // todo el dark mode con el hero del home — sin saltos de slate ni
  // grises distintos entre pantallas.
  static const Color primaryDark = AppPalette.white;
  static const Color onPrimaryDark = CkBnk.bnk1;       // texto/icono sobre CTA blanco
  static const Color secondaryDark = AppPalette.blueAccent;
  static const Color surfaceDark = CkBnk.bnk2;         // cards/sheets elevadas
  static const Color scaffoldDark = CkBnk.bnk1;        // scaffold = #26262B
  static const Color outlineDark = CkBnk.bnk3;         // divider/border sutil
  static const Color mutedDark = AppPalette.neutral400;

  // ── Theme-aware getters (use when you have a BuildContext) ──────────────
  static Color primary(BuildContext context) =>
      _isDark(context) ? primaryDark : primaryLight;

  static Color onPrimary(BuildContext context) =>
      _isDark(context) ? onPrimaryDark : onPrimaryLight;

  static Color secondary(BuildContext context) =>
      _isDark(context) ? secondaryDark : secondaryLight;

  static Color surface(BuildContext context) =>
      _isDark(context) ? surfaceDark : surfaceLight;

  static Color scaffold(BuildContext context) =>
      _isDark(context) ? scaffoldDark : scaffoldLight;

  static Color outline(BuildContext context) =>
      _isDark(context) ? outlineDark : outlineLight;

  static Color muted(BuildContext context) =>
      _isDark(context) ? mutedDark : mutedLight;

  // ── Status (same in both modes) ─────────────────────────────────────────
  static const Color success = AppPalette.green500;
  static const Color error = AppPalette.red500;
  static const Color warning = AppPalette.amber500;
  static const Color info = AppPalette.blue500;

  // ── Brand gradients ──────────────────────────────────────────────────────
  /// Client / buy-side gradient (blue → navy)
  static const List<Color> clientGradient = [
    AppPalette.blue500,
    AppPalette.navy900,
  ];

  /// Business / sell-side gradient (purple → violet)
  static const List<Color> businessGradient = [
    AppPalette.purple950,
    AppPalette.purple800,
  ];

  /// Onboarding dark background orb (blue, top-right)
  static const Color onboardingOrbBlue = AppPalette.navy800;

  /// Onboarding dark background orb (purple, bottom-left)
  static const Color onboardingOrbPurple = AppPalette.purple900;

  // ── AI Agent brand colors ────────────────────────────────────────────────
  static const Color greg = Color(0xFF3B82F6);
  static const Color luci = Color(0xFF7C3AED);

  // ── Action gradient ─────────────────────────────────────────────────────
  static const Color color1 = Color(0xFF6366F1);
  static const Color color2 = Color(0xFF8B5CF6);

  // ── Helpers ──────────────────────────────────────────────────────────────
  static bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
}

// ─────────────────────────────────────────────────────────────────────────────
// TYPOGRAPHY — Font families and scale
// Like Tailwind's font-size, font-weight, line-height utilities
// ─────────────────────────────────────────────────────────────────────────────

class AppTypography {
  AppTypography._();

  // ── Font families ────────────────────────────────────────────────────────
  /// Headings, display text, brand copy — geometric, clean
  static const String fontDisplay = 'Outfit';

  /// Body text, labels, UI copy — highly readable
  static const String fontBody = 'Inter';

  /// Numbers, prices, stats — tabular, monospaced feel
  static const String fontMono = 'JetBrains Mono';

  /// Accent text, quotes, taglines — elegant serif
  static const String fontSerif = 'Playfair Display';

  /// Alternative headings, modern feel
  static const String fontAlt = 'Plus Jakarta Sans';

  // ── Font size scale ──────────────────────────────────────────────────────
  static const double textXxs = 10.0; // fine print
  static const double textXs = 11.0; // timestamps, metadata
  static const double textSm = 12.0; // badges, chips, captions
  static const double textBase = 13.0; // body (default)
  static const double textMd = 14.0; // secondary body
  static const double textLg = 16.0; // emphasized body
  static const double textXl = 18.0; // card titles
  static const double text2xl = 22.0; // section headers
  static const double text3xl = 28.0; // page sub-titles
  static const double text4xl = 32.0; // page titles
  static const double text5xl = 40.0; // hero text
  static const double text6xl = 52.0; // onboarding display

  // ── Font weights ─────────────────────────────────────────────────────────
  static const FontWeight regular = FontWeight.w400;
  static const FontWeight medium = FontWeight.w500;
  static const FontWeight semibold = FontWeight.w600;
  static const FontWeight bold = FontWeight.w700;
  static const FontWeight extrabold = FontWeight.w800;

  // ── Line heights ─────────────────────────────────────────────────────────
  static const double leadingTight = 1.2;
  static const double leadingSnug = 1.35;
  static const double leadingNormal = 1.45;
  static const double leadingRelaxed = 1.6;

  // ── Letter spacing ───────────────────────────────────────────────────────
  static const double trackingTight = -0.5;
  static const double trackingNormal = 0.0;
  static const double trackingWide = 0.5;
  static const double trackingWidest = 1.5;
}

// ─────────────────────────────────────────────────────────────────────────────
// SPACING — Consistent spacing scale (multiples of 4)
// ─────────────────────────────────────────────────────────────────────────────

class AppSpacing {
  AppSpacing._();

  static const double px1 = 1.0;
  static const double px2 = 2.0;
  static const double px4 = 4.0; // xs
  static const double px6 = 6.0;
  static const double px8 = 8.0; // s
  static const double px10 = 10.0;
  static const double px12 = 12.0;
  static const double px14 = 14.0;
  static const double px16 = 16.0; // m
  static const double px20 = 20.0;
  static const double px24 = 24.0;
  static const double px28 = 28.0;
  static const double px32 = 32.0; // l
  static const double px40 = 40.0;
  static const double px48 = 48.0;
  static const double px56 = 56.0;
  static const double px64 = 64.0; // xl

  // Named aliases (backward-compatible with old AppSpacing)
  static const double xs = px4;
  static const double s = px8;
  static const double m = px16;
  static const double l = px32;
  static const double xl = px64;
}

// ─────────────────────────────────────────────────────────────────────────────
// BORDER RADIUS — Consistent radius scale
// Like Tailwind's rounded-sm, rounded-md, rounded-full, etc.
// ─────────────────────────────────────────────────────────────────────────────

class AppRadius {
  AppRadius._();

  static const double none = 0.0;
  static const double xs = 6.0; // small badges, tight chips
  static const double sm = 8.0; // filter chips
  static const double md = 12.0; // inputs, small containers
  static const double lg = 14.0; // buttons, icon containers
  static const double card = 16.0; // cards, images
  static const double xl = 20.0; // larger cards
  static const double xxl = 22.0; // floating panels
  static const double panel = 24.0; // large panels, modals
  static const double full = 999.0; // pills, circular buttons

  // BorderRadius helpers
  static BorderRadius all(double r) => BorderRadius.circular(r);
  static const BorderRadius cardAll = BorderRadius.all(Radius.circular(card));
  static const BorderRadius fullAll = BorderRadius.all(Radius.circular(full));
  static const BorderRadius panelAll = BorderRadius.all(Radius.circular(panel));
}

// ─────────────────────────────────────────────────────────────────────────────
// SHADOWS — Elevation presets
// Like Tailwind's shadow-sm, shadow-md, shadow-lg, etc.
// ─────────────────────────────────────────────────────────────────────────────

class AppShadows {
  AppShadows._();

  static List<BoxShadow> sm(Color color) => [
    BoxShadow(color: color, blurRadius: 6, offset: const Offset(0, 2)),
  ];

  static List<BoxShadow> md(Color color) => [
    BoxShadow(color: color, blurRadius: 10, offset: const Offset(0, 4)),
  ];

  static List<BoxShadow> lg(Color color) => [
    BoxShadow(color: color, blurRadius: 12, offset: const Offset(0, 6)),
  ];

  static List<BoxShadow> xl(Color color) => [
    BoxShadow(color: color, blurRadius: 16, offset: const Offset(0, 8)),
  ];

  static List<BoxShadow> xxl(Color color) => [
    BoxShadow(color: color, blurRadius: 24, offset: const Offset(0, 12)),
  ];

  // Theme-aware shadow helpers (pass isDark from context)
  static Color shadowColor(bool isDark) =>
      isDark ? Colors.black.withAlpha(30) : Colors.black.withAlpha(26);

  static List<BoxShadow> card(bool isDark) => md(shadowColor(isDark));
  static List<BoxShadow> panel(bool isDark) => lg(shadowColor(isDark));
  static List<BoxShadow> floating(bool isDark) => xl(shadowColor(isDark));
}

// ─────────────────────────────────────────────────────────────────────────────
// BREAKPOINTS — Responsive layout thresholds
// ─────────────────────────────────────────────────────────────────────────────

class AppBreakpoints {
  AppBreakpoints._();

  static const double mobile = 320.0;
  static const double tablet = 768.0;
  static const double laptop = 1024.0;
  static const double desktop = 1280.0;
  static const double ultraWide = 1536.0;
}

// ─────────────────────────────────────────────────────────────────────────────
// ANIMATION DURATIONS — Consistent timing across all transitions
// Like Tailwind's duration-75, duration-150, etc.
// ─────────────────────────────────────────────────────────────────────────────

class AppDurations {
  AppDurations._();

  static const Duration instant = Duration(milliseconds: 75);
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration medium = Duration(milliseconds: 300);
  static const Duration slow = Duration(milliseconds: 400);
  static const Duration slower = Duration(milliseconds: 600);
  static const Duration loop = Duration(seconds: 4); // aurora/gradient loops
  static const Duration longLoop = Duration(seconds: 8); // radial gradient loop
}

// ─────────────────────────────────────────────────────────────────────────────
// ANIMATION CURVES — Easing presets
// ─────────────────────────────────────────────────────────────────────────────

class AppCurves {
  AppCurves._();

  static const Curve standard = Curves.easeInOut;
  static const Curve entrance = Curves.easeOut;
  static const Curve exit = Curves.easeIn;
  static const Curve bounce = Curves.easeInOutBack;
  static const Curve spring = Curves.elasticOut;
}

// ─────────────────────────────────────────────────────────────────────────────
// Z-INDEX / ELEVATION — Layer order constants
// ─────────────────────────────────────────────────────────────────────────────

class AppZIndex {
  AppZIndex._();

  static const double background = 0;
  static const double card = 1;
  static const double dropdown = 2;
  static const double modal = 3;
  static const double toast = 4;
  static const double max = 9999;
}
