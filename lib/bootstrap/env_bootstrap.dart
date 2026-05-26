import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Carga y expone variables de entorno desde `assets/.env`.
///
/// Punto único donde se leen variables de entorno inyectadas al build.
/// El resto de la app las consume con `Env.<llave>`. Si una clave
/// crítica falta, se aplica un fallback hardcodeado **solo para
/// claves seguras de exponer** (ej. anon key de Supabase, que es
/// pública por design).
///
/// Corre antes del `ProviderScope`, así que no puede usar providers.
class EnvBootstrap {
  static bool _loaded = false;

  static Future<void> init() async {
    if (_loaded) return;
    try {
      await dotenv.load(fileName: 'assets/.env');
    } catch (e) {
      debugPrint('Env load failed (assets/.env): $e — using built-in fallbacks');
    }
    _loaded = true;
  }
}

/// Acceso tipado a las variables de entorno cargadas por
/// [EnvBootstrap.init]. Cada getter aplica un fallback seguro cuando
/// la clave no está presente — mantiene el contrato de "la app
/// arranca aunque .env falte" (útil para builds web públicos).
class Env {
  // Supabase ────────────────────────────────────────────────────────
  static const _kSupabaseUrl = 'https://bzndcfewyihbytjpitil.supabase.co';
  // anon key es pública por design — safe como fallback embebido.
  static const _kSupabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImJ6bmRjZmV3eWloYnl0anBpdGlsIiwicm9sZSI6ImFub24iLCJpYXQiOjE2OTc1ODM2MzYsImV4cCI6MjAxMzE1OTYzNn0.pPtLFyOjTCuErcEGdcCh6Htg2pkqqb5xJRH2wLmRa4Y';

  static String get supabaseUrl =>
      dotenv.env['SUPABASE_URL'] ?? _kSupabaseUrl;
  static String get supabaseAnonKey =>
      dotenv.env['SUPABASE_KEY'] ?? _kSupabaseAnonKey;

  // Sentry ──────────────────────────────────────────────────────────
  static String? get sentryDsn => dotenv.env['SENTRY_DSN'];
  static String get sentryEnvironment =>
      dotenv.env['SENTRY_ENVIRONMENT'] ??
      (kReleaseMode ? 'production' : 'development');

  // API ─────────────────────────────────────────────────────────────
  /// Backend principal (FastAPI Heroku). Usa fallback explícito si
  /// no viene en .env para que builds dev no necesiten configurar.
  static String? get apiUrl => dotenv.env['API_URL'];
}
