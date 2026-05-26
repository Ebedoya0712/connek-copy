import 'package:flutter/material.dart';

// =============================================================================
// CK TOKENS — Connek design system (v2).
//
// Naming convention (Figma → Dart):
//   ck-sp-N  → CkSpacing.spN
//   ck-rs-N  → CkRadius.rsN  (none, rs1..rs7, full)
//   ck-clr-* → CkColors
//   ck-tp-*  → CkTypography
//
// Reglas (CLAUDE.md):
//   - PROHIBIDO Color(0xFF...) inline fuera de este archivo.
//   - PROHIBIDO Colors.white/black/grey/... literal fuera de este archivo.
//     Excepción: Colors.transparent.
//   - PROHIBIDO EdgeInsets/SizedBox con número mágico — usar CkSpacing.spN.
//   - El lint guard `tools/check_tokens.sh` falla la build si se rompen.
// =============================================================================

// ─────────────────────────────────────────────────────────────────────────────
// SPACING — ck-sp-0 ... ck-sp-10
// ─────────────────────────────────────────────────────────────────────────────

class CkSpacing {
  CkSpacing._();

  static const double sp0 = 0;
  static const double sp1 = 2;
  static const double sp2 = 4;
  static const double sp3 = 8;
  static const double sp4 = 12;
  static const double sp5 = 16;
  static const double sp6 = 20;
  static const double sp7 = 24;
  static const double sp8 = 32;
  static const double sp9 = 48;
  static const double sp10 = 64;
}

// ─────────────────────────────────────────────────────────────────────────────
// RADIUS — ck-rs-none ... ck-rs-7 + ck-rs-full
// ─────────────────────────────────────────────────────────────────────────────

class CkRadius {
  CkRadius._();

  static const double none = 0;
  static const double rs1 = 2;
  static const double rs2 = 4;
  static const double rs3 = 6;
  static const double rs4 = 8;
  static const double rs5 = 12;
  static const double rs6 = 16;
  static const double rs7 = 24;
  static const double full = 999;

  static BorderRadius all(double v) => BorderRadius.circular(v);
}

// ─────────────────────────────────────────────────────────────────────────────
// COLORS — paleta completa Ck
// Primary / Secondary / Accent / Neutral / Feedback (success/warning/error/info)
// ─────────────────────────────────────────────────────────────────────────────

class CkColors {
  CkColors._();

  // ── PRIMARY (azul) ──────────────────────────────────────────────────────
  // El "azulito bonito" del Figma (#4B70F5) vive en el slot 500 (brand main),
  // que es la convención de design systems. Las anclas originales del Figma
  // (100/200/300) se preservan corridas un slot abajo (200/300/400).
  static const Color primary50 = Color(0xFFF1F4FE);
  static const Color primary100 = Color(0xFFDCE3FD);
  static const Color primary200 = Color(0xFFC3CFFC);  // anchor Figma 100
  static const Color primary300 = Color(0xFF87A0F8);  // anchor Figma 200
  static const Color primary400 = Color(0xFF6385F7);
  static const Color primary500 = Color(0xFF4B70F5);  // anchor Figma 300 — BRAND
  static const Color primary600 = Color(0xFF2D52F0);
  static const Color primary700 = Color(0xFF1641D5);
  static const Color primary800 = Color(0xFF1335B8);
  static const Color primary900 = Color(0xFF0F2A95);

  // ── SECONDARY (violet) ──────────────────────────────────────────────────
  static const Color secondary50 = Color(0xFFF5F3FF);
  static const Color secondary100 = Color(0xFFEDE9FE);
  static const Color secondary200 = Color(0xFFDDD6FE);
  static const Color secondary300 = Color(0xFFC4B5FD);
  static const Color secondary400 = Color(0xFFA78BFA);
  static const Color secondary500 = Color(0xFF8B5CF6);
  static const Color secondary600 = Color(0xFF7C3AED);
  static const Color secondary700 = Color(0xFF6D28D9);
  static const Color secondary800 = Color(0xFF5B21B6);
  static const Color secondary900 = Color(0xFF4C1D95);

  // ── NEUTRAL (slate) ─────────────────────────────────────────────────────
  static const Color neutral0 = Color(0xFFFFFFFF);
  static const Color neutral50 = Color(0xFFF8FAFC);
  static const Color neutral100 = Color(0xFFF1F5F9);
  static const Color neutral200 = Color(0xFFE2E8F0);
  static const Color neutral300 = Color(0xFFCBD5E1);
  static const Color neutral400 = Color(0xFF94A3B8);
  static const Color neutral500 = Color(0xFF64748B);
  static const Color neutral600 = Color(0xFF475569);
  static const Color neutral700 = Color(0xFF334155);
  static const Color neutral800 = Color(0xFF1E293B);
  static const Color neutral900 = Color(0xFF0F172A);
  static const Color neutral1000 = Color(0xFF000000);

  /// Hero dark — alias retro-compat hacia `CkBnk.bnk1`.
  /// Para código nuevo, usá `CkBnk.bnk1` directamente.
  static const Color heroDark = CkBnk.bnk1;

  // ── FEEDBACK · SUCCESS (green) ──────────────────────────────────────────
  static const Color success50 = Color(0xFFF0FDF4);
  static const Color success100 = Color(0xFFDCFCE7);
  static const Color success200 = Color(0xFFBBF7D0);
  static const Color success300 = Color(0xFF86EFAC);
  static const Color success400 = Color(0xFF4ADE80);
  static const Color success500 = Color(0xFF22C55E);
  static const Color success600 = Color(0xFF16A34A);
  static const Color success700 = Color(0xFF15803D);
  static const Color success800 = Color(0xFF166534);
  static const Color success900 = Color(0xFF14532D);

  // ── FEEDBACK · WARNING (amber) ──────────────────────────────────────────
  static const Color warning50 = Color(0xFFFFFBEB);
  static const Color warning100 = Color(0xFFFEF3C7);
  static const Color warning200 = Color(0xFFFDE68A);
  static const Color warning300 = Color(0xFFFCD34D);
  static const Color warning400 = Color(0xFFFBBF24);
  static const Color warning500 = Color(0xFFF59E0B);
  static const Color warning600 = Color(0xFFD97706);
  static const Color warning700 = Color(0xFFB45309);
  static const Color warning800 = Color(0xFF92400E);
  static const Color warning900 = Color(0xFF78350F);

  // ── FEEDBACK · ERROR (red) ──────────────────────────────────────────────
  static const Color error50 = Color(0xFFFEF2F2);
  static const Color error100 = Color(0xFFFEE2E2);
  static const Color error200 = Color(0xFFFECACA);
  static const Color error300 = Color(0xFFFCA5A5);
  static const Color error400 = Color(0xFFF87171);
  static const Color error500 = Color(0xFFEF4444);
  static const Color error600 = Color(0xFFDC2626);
  static const Color error700 = Color(0xFFB91C1C);
  static const Color error800 = Color(0xFF991B1B);
  static const Color error900 = Color(0xFF7F1D1D);

  // ── FEEDBACK · INFO (blue) ──────────────────────────────────────────────
  static const Color info50 = Color(0xFFEFF6FF);
  static const Color info100 = Color(0xFFDBEAFE);
  static const Color info200 = Color(0xFFBFDBFE);
  static const Color info300 = Color(0xFF93C5FD);
  static const Color info400 = Color(0xFF60A5FA);
  static const Color info500 = Color(0xFF3B82F6);
  static const Color info600 = Color(0xFF2563EB);
  static const Color info700 = Color(0xFF1D4ED8);
  static const Color info800 = Color(0xFF1E40AF);
  static const Color info900 = Color(0xFF1E3A8A);

  // ── ALIASES — para migración de Colors.* literal ────────────────────────
  // Mapean a sus equivalentes Ck. Usar siempre los tokens nombrados.
  static const Color black = neutral1000;
  static const Color white = neutral0;

  // ── WHITE ALPHA SHADES (compile-time const, equivalentes a Colors.whiteN)
  // Para uso en expresiones const donde withValues() no aplica.
  static const Color white10 = Color(0x1AFFFFFF); // 0.10
  static const Color white12 = Color(0x1FFFFFFF); // 0.12
  static const Color white24 = Color(0x3DFFFFFF); // 0.24
  static const Color white30 = Color(0x4DFFFFFF); // 0.30
  static const Color white38 = Color(0x61FFFFFF); // 0.38
  static const Color white54 = Color(0x8AFFFFFF); // 0.54
  static const Color white60 = Color(0x99FFFFFF); // 0.60
  static const Color white70 = Color(0xB3FFFFFF); // 0.70

  // ── BLACK ALPHA SHADES ──────────────────────────────────────────────────
  static const Color black12 = Color(0x1F000000); // 0.12
  static const Color black26 = Color(0x42000000); // 0.26
  static const Color black38 = Color(0x61000000); // 0.38
  static const Color black45 = Color(0x73000000); // 0.45
  static const Color black54 = Color(0x8A000000); // 0.54
  static const Color black87 = Color(0xDD000000); // 0.87
}

// ─────────────────────────────────────────────────────────────────────────────
// BRAND COLORS — Identidad visual de servicios de terceros.
// Solo usar cuando se renderiza explícitamente el ícono/botón de la marca.
// NUNCA para chrome propio de Connek.
// ─────────────────────────────────────────────────────────────────────────────

class CkBrandColors {
  CkBrandColors._();

  static const Color linkedin = Color(0xFF0077B5);
  static const Color telegram = Color(0xFF0088CC);
  static const Color whatsapp = Color(0xFF128C7E);
  static const Color whatsappLight = Color(0xFF25D366);
  static const Color snapchat = Color(0xFFFFFC00);
  static const Color instagram = Color(0xFFDD2A7B);
  static const Color instagramAccent = Color(0xFFFF0974);
  static const Color facebook = Color(0xFF1877F2);
  static const Color twitter = Color(0xFF1DA1F2);
  static const Color youtube = Color(0xFFFF0000);
  static const Color google = Color(0xFF4285F4);
  static const Color apple = Color(0xFF000000);
  static const Color discord = Color(0xFF5865F2);
}

// ─────────────────────────────────────────────────────────────────────────────
// OVERLAYS — Negros con alpha para scrims, barriers, modal backgrounds.
// Usar estos en vez de Color(0xCC000000) inline.
// ─────────────────────────────────────────────────────────────────────────────

class CkOverlay {
  CkOverlay._();

  static const Color scrim20 = Color(0x33000000);   // 20% — sombra sutil
  static const Color scrim40 = Color(0x66000000);   // 40% — overlay débil
  static const Color scrim50 = Color(0x80000000);   // 50% — modal default
  static const Color scrim60 = Color(0x99000000);   // 60% — modal fuerte
  static const Color scrim80 = Color(0xCC000000);   // 80% — bottom sheet
  static const Color scrim90 = Color(0xE6000000);   // 90% — full block
}

// ─────────────────────────────────────────────────────────────────────────────
// BNK — paleta brand-neutral oscura. Es la escala oficial de dark mode
// de Connek. Reemplaza el slate (`neutral800/900`) que se usaba antes para
// `scaffold` / `surface` / `divider` en dark.
//
// `bnk1 = #26262B` es el color principal — hero del home, scaffold dark,
// status bar dark. El resto son derivados consistentes para profundidad.
//
//   bnk0  → más oscuro que la base (status bar pegado al hero, overlays).
//   bnk1  → SUPERFICIE PRIMARIA (scaffold, hero del home).
//   bnk2  → cards, sheets, surface elevada sobre bnk1.
//   bnk3  → border / divider sutil.
//   bnk4  → border / divider más visible.
// ─────────────────────────────────────────────────────────────────────────────

class CkBnk {
  CkBnk._();

  /// Más profundo que la base — útil para status bar, overlays y modales
  /// flotantes que deben sentirse "detrás" del scaffold.
  static const Color bnk0 = Color(0xFF1A1A1F);

  /// **Base del dark mode.** Hero del home, scaffold, surface raíz.
  static const Color bnk1 = Color(0xFF26262B);

  /// Surface elevada sobre `bnk1` — cards, sheets, modals.
  static const Color bnk2 = Color(0xFF2F2F35);

  /// Border / divider sutil sobre `bnk1`/`bnk2`.
  static const Color bnk3 = Color(0xFF3A3A40);

  /// Border / divider más visible — separadores duros, outlines.
  static const Color bnk4 = Color(0xFF4A4A52);
}

// ─────────────────────────────────────────────────────────────────────────────
// TYPOGRAPHY — Google Sans Flex en TODA la app (display, headings, body, labels)
// ─────────────────────────────────────────────────────────────────────────────

class CkTypography {
  CkTypography._();

  static const String family = 'GoogleSansFlex';

  static TextStyle _style({
    required double size,
    required double height,
    required FontWeight weight,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: height / size,
    fontWeight: weight,
  );

  // ── DISPLAY ──
  static TextStyle get displayLarge =>
      _style(size: 57, height: 64, weight: FontWeight.w400);
  static TextStyle get displayMedium =>
      _style(size: 45, height: 52, weight: FontWeight.w400);
  static TextStyle get displaySmall =>
      _style(size: 36, height: 44, weight: FontWeight.w600);

  // ── HEADLINE ──
  static TextStyle get headlineLarge =>
      _style(size: 32, height: 40, weight: FontWeight.w700);
  static TextStyle get headlineMedium =>
      _style(size: 28, height: 36, weight: FontWeight.w700);
  static TextStyle get headlineSmall =>
      _style(size: 24, height: 32, weight: FontWeight.w700);

  // ── TITLE ──
  static TextStyle get titleLarge =>
      _style(size: 22, height: 28, weight: FontWeight.w600);
  static TextStyle get titleMedium =>
      _style(size: 16, height: 24, weight: FontWeight.w600);
  static TextStyle get titleSmall =>
      _style(size: 14, height: 20, weight: FontWeight.w600);

  // ── BODY ──
  static TextStyle get bodyLarge =>
      _style(size: 16, height: 24, weight: FontWeight.w400);
  static TextStyle get bodyMedium =>
      _style(size: 14, height: 20, weight: FontWeight.w400);
  static TextStyle get bodySmall =>
      _style(size: 12, height: 16, weight: FontWeight.w400);

  // ── LABEL ──
  static TextStyle get labelLarge =>
      _style(size: 14, height: 20, weight: FontWeight.w600);
  static TextStyle get labelMedium =>
      _style(size: 12, height: 16, weight: FontWeight.w600);
  static TextStyle get labelSmall =>
      _style(size: 11, height: 16, weight: FontWeight.w500);
}

// ─────────────────────────────────────────────────────────────────────────────
// RESPONSIVE — breakpoints + helpers para escalar valores por ancho de pantalla
// ─────────────────────────────────────────────────────────────────────────────

/// Breakpoints estándar (px lógicos de ancho).
///
/// - `xs`  ≤ 360  → móviles muy chicos (iPhone SE, A03, etc.)
/// - `sm`  ≤ 600  → móviles normales (default mobile)
/// - `md`  ≤ 1024 → tablets / web mobile-frame
/// - `lg`  >  1024 → desktop / laptops
class CkBreakpoints {
  CkBreakpoints._();

  static const double xs = 360;
  static const double sm = 600;
  static const double md = 1024;

  static bool isXSmall(BuildContext c) =>
      MediaQuery.sizeOf(c).width <= xs;
  static bool isMobile(BuildContext c) =>
      MediaQuery.sizeOf(c).width <= sm;
  static bool isTablet(BuildContext c) {
    final w = MediaQuery.sizeOf(c).width;
    return w > sm && w <= md;
  }
  static bool isDesktop(BuildContext c) =>
      MediaQuery.sizeOf(c).width > md;
}

/// Helpers para escalar valores (spacing, font size, etc.) por breakpoint.
///
/// Patrón típico:
/// ```dart
/// final pad = CkResponsive.value(context, base: 16, xs: 12);
/// final fz  = CkResponsive.font(context, base: 32, xs: 26);
/// ```
class CkResponsive {
  CkResponsive._();

  /// Devuelve `xs` en pantallas ≤ 360px, `sm` en pantallas ≤ 600px,
  /// `md` en pantallas ≤ 1024px, `lg` en desktop. Si un parámetro es
  /// `null` cae al inmediato superior (sm → base, md → sm, etc.).
  static double value(
    BuildContext c, {
    required double base,
    double? xs,
    double? md,
    double? lg,
  }) {
    final w = MediaQuery.sizeOf(c).width;
    if (w <= CkBreakpoints.xs) return xs ?? base;
    if (w <= CkBreakpoints.sm) return base;
    if (w <= CkBreakpoints.md) return md ?? base;
    return lg ?? md ?? base;
  }

  /// Atajo para font sizes — clampea entre 0.8x y 1.2x del `base`.
  /// Evita que un texto se vea ridículamente chico/grande en bordes.
  static double font(
    BuildContext c, {
    required double base,
    double? xs,
    double? md,
    double? lg,
  }) {
    final v = value(c, base: base, xs: xs, md: md, lg: lg);
    return v.clamp(base * 0.8, base * 1.2);
  }

  /// EdgeInsets adaptativo. Si pasás solo `base`, usa ese valor a todos los
  /// lados; podés pasar overrides por breakpoint.
  static EdgeInsets padding(
    BuildContext c, {
    required double base,
    double? xs,
    double? md,
    double? lg,
  }) {
    final v = value(c, base: base, xs: xs, md: md, lg: lg);
    return EdgeInsets.all(v);
  }
}
