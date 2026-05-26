import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ThemePersistence {
  static const String prefsKey = 'theme_mode';

  static String encode(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
    };
  }

  static ThemeMode decode(String? value) {
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }
}

// Theme Notifier
class ThemeNotifier extends Notifier<ThemeMode> {
  ThemeNotifier({ThemeMode? initialTheme}) : _initialTheme = initialTheme;

  final ThemeMode? _initialTheme;

  @override
  ThemeMode build() {
    // If main() preloaded the value, use it to avoid startup flicker.
    final initial = _initialTheme ?? ThemeMode.system;

    // Also attempt a lazy load in case we weren't preloaded.
    unawaited(_loadFromPrefsIfNeeded(current: initial));
    return initial;
  }

  void setTheme(ThemeMode mode) {
    state = mode;
    unawaited(_saveToPrefs(mode));
  }

  void toggleTheme() {
    state = state == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    unawaited(_saveToPrefs(state));
  }

  Future<void> _loadFromPrefsIfNeeded({required ThemeMode current}) async {
    // If a caller provided an initialTheme, we can skip reading.
    if (_initialTheme != null) {
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = ThemePersistence.decode(
        prefs.getString(ThemePersistence.prefsKey),
      );

      if (saved != current) {
        state = saved;
      }
    } catch (_) {
      // Ignore persistence failures.
    }
  }

  Future<void> _saveToPrefs(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        ThemePersistence.prefsKey,
        ThemePersistence.encode(mode),
      );
    } catch (_) {
      // Ignore persistence failures.
    }
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, ThemeMode>(() {
  return ThemeNotifier();
});

// App Theme Definition
class AppTheme {
  static const _transitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
    },
  );

  // ── TextTheme — todo en GoogleSansFlex con escala CkTypography ──────────
  // Mapea Material text styles → CkTypography para que CUALQUIER widget
  // Material (AppBar, Card, ListTile, Dialog, etc.) herede el font correcto.
  static TextTheme _textTheme(Color body, Color emphasis) => TextTheme(
    displayLarge: CkTypography.displayLarge.copyWith(color: emphasis),
    displayMedium: CkTypography.displayMedium.copyWith(color: emphasis),
    displaySmall: CkTypography.displaySmall.copyWith(color: emphasis),
    headlineLarge: CkTypography.headlineLarge.copyWith(color: emphasis),
    headlineMedium: CkTypography.headlineMedium.copyWith(color: emphasis),
    headlineSmall: CkTypography.headlineSmall.copyWith(color: emphasis),
    titleLarge: CkTypography.titleLarge.copyWith(color: emphasis),
    titleMedium: CkTypography.titleMedium.copyWith(color: emphasis),
    titleSmall: CkTypography.titleSmall.copyWith(color: emphasis),
    bodyLarge: CkTypography.bodyLarge.copyWith(color: body),
    bodyMedium: CkTypography.bodyMedium.copyWith(color: body),
    bodySmall: CkTypography.bodySmall.copyWith(color: body),
    labelLarge: CkTypography.labelLarge.copyWith(color: emphasis),
    labelMedium: CkTypography.labelMedium.copyWith(color: body),
    labelSmall: CkTypography.labelSmall.copyWith(color: body),
  );

  // ── AppBar serio: flat, transparente, sin sombra, hereda scaffold bg ────
  static AppBarTheme _appBarTheme(Color fg) => AppBarTheme(
    backgroundColor: Colors.transparent,
    foregroundColor: fg,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    centerTitle: false,
    titleTextStyle: CkTypography.titleMedium.copyWith(color: fg),
  );

  // ── Card elegante: borde sutil, esquinas suaves, sin elevation flotante ─
  static CardThemeData _cardTheme(Color border) => CardThemeData(
    elevation: 0,
    color: null, // hereda surface de colorScheme
    surfaceTintColor: Colors.transparent,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(CkRadius.rs5),
      side: BorderSide(color: border, width: 1),
    ),
  );

  // ── BottomSheet con esquinas redondeadas, surface elevated ──────────────
  static BottomSheetThemeData _sheetTheme(Color bg) => BottomSheetThemeData(
    backgroundColor: bg,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    modalElevation: 0,
    showDragHandle: true,
    dragHandleColor: CkColors.neutral400,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(CkRadius.rs6)),
    ),
  );

  // ── Dialog limpio ──────────────────────────────────────────────────────
  static DialogThemeData _dialogTheme(Color bg) => DialogThemeData(
    backgroundColor: bg,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(CkRadius.rs6),
    ),
  );

  // ── Divider sutil ──────────────────────────────────────────────────────
  static DividerThemeData _dividerTheme(Color color) => DividerThemeData(
    color: color,
    thickness: 1,
    space: 1,
  );

  // Material Light Theme — serio y elegante
  static final lightTheme = ThemeData(
    brightness: Brightness.light,
    fontFamily: CkTypography.family,
    colorScheme: const ColorScheme.light(
      primary: CkColors.primary500,
      onPrimary: CkColors.neutral0,
      secondary: CkColors.secondary500,
      surface: CkColors.neutral0,
      outline: CkColors.neutral200,
      error: CkColors.error500,
    ),
    scaffoldBackgroundColor: AppColors.lightBackground,
    canvasColor: AppColors.lightBackground,
    textTheme: _textTheme(CkColors.neutral700, CkColors.neutral900),
    appBarTheme: _appBarTheme(CkColors.neutral900),
    cardTheme: _cardTheme(CkColors.neutral200),
    bottomSheetTheme: _sheetTheme(CkColors.neutral0),
    dialogTheme: _dialogTheme(CkColors.neutral0),
    dividerTheme: _dividerTheme(CkColors.neutral200),
    splashFactory: InkSparkle.splashFactory,
    useMaterial3: true,
    pageTransitionsTheme: _transitions,
  );

  // Material Dark Theme — paleta brand-neutral `CkBnk` (#26262B family).
  // bnk1 = scaffold base · bnk2 = cards/sheets · bnk3 = outline.
  static final darkTheme = ThemeData(
    brightness: Brightness.dark,
    fontFamily: CkTypography.family,
    colorScheme: const ColorScheme.dark(
      primary: CkColors.neutral0,           // CTAs blancos sobre bnk1
      onPrimary: CkBnk.bnk1,                // texto/icono negro sobre CTA blanco
      secondary: CkColors.info500,          // accent azul Connek
      surface: CkBnk.bnk2,                  // cards/sheets levemente más claros que bnk1
      outline: CkBnk.bnk3,                  // borders / dividers
      error: CkColors.error500,
    ),
    scaffoldBackgroundColor: CkBnk.bnk1,    // #26262B — base de dark mode
    canvasColor: CkBnk.bnk1,
    textTheme: _textTheme(CkColors.neutral0, CkColors.neutral0),
    appBarTheme: _appBarTheme(CkColors.neutral0),
    cardTheme: _cardTheme(CkBnk.bnk2),
    bottomSheetTheme: _sheetTheme(CkBnk.bnk2),
    dialogTheme: _dialogTheme(CkBnk.bnk2),
    dividerTheme: _dividerTheme(CkBnk.bnk3),
    splashFactory: InkSparkle.splashFactory,
    useMaterial3: true,
    pageTransitionsTheme: _transitions,
  );

  // Shadcn Light Theme
  static final shadThemeLight = ShadThemeData(
    brightness: Brightness.light,
    colorScheme: const ShadZincColorScheme.light(
      background: AppColors.lightBackground,
    ),
  );

  // Shadcn Dark Theme
  static final shadThemeDark = ShadThemeData(
    brightness: Brightness.dark,
    colorScheme: const ShadZincColorScheme.dark(
      background: AppColors.darkBackground,
    ),
  );
}
