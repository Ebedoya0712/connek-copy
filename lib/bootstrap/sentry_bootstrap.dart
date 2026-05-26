import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'env_bootstrap.dart';

/// Inicializa Sentry para captura de errores y performance tracking.
///
/// No-op cuando `Env.sentryDsn` está vacío — esto permite que builds
/// de dev locales no necesiten configurar DSN. En prod siempre
/// configurar el DSN en `.env` para que captures lleguen al dashboard.
///
/// Va segundo en el orden de bootstrap (después de `EnvBootstrap`)
/// para que cualquier error de los inits siguientes (Firebase, Supabase)
/// quede registrado.
class SentryBootstrap {
  static bool _enabled = false;

  static bool get enabled => _enabled;

  static Future<void> init() async {
    final dsn = Env.sentryDsn;
    if (dsn == null || dsn.isEmpty) {
      debugPrint('Sentry skipped: no DSN configured');
      return;
    }
    try {
      await SentryFlutter.init(
        (options) {
          options.dsn = dsn;
          options.environment = Env.sentryEnvironment;

          // ── Performance tracing ──────────────────────────────────────
          // Captura traces de operaciones lentas (HTTP, navegacion,
          // Frames). En dev capturamos todo; en prod 20% para no saturar
          // cuota mensual del plan.
          options.tracesSampleRate = kReleaseMode ? 0.2 : 1.0;

          // ── Auto session tracking ────────────────────────────────────
          // Habilita "Release Health": Sentry mide crash-free users,
          // crash-free sessions, abandono. Requerido para dashboards
          // tipo "qué porcentaje de mis usuarios estan crasheando hoy".
          options.enableAutoSessionTracking = true;
          options.autoSessionTrackingInterval = const Duration(seconds: 30);

          // ── Stack trace siempre attach ────────────────────────────────
          // Hasta los logs de info/warn vienen con stack trace para
          // saber DESDE DONDE se invoco AppLogger. El usuario pidio
          // "super logs detallados".
          options.attachStacktrace = true;

          // ── App lifecycle / native context ───────────────────────────
          // Captura automatica: device model, OS version, app version,
          // free memory, battery, network type, screen resolution,
          // arquitectura del CPU. Estas dos opciones lo confirman como
          // ON en todos los builds (default en SDK pero explicito >
          // implicit).
          // autoAppStart es default true desde Sentry v8 (deprecado el
          // setter explicito). Lifecycle breadcrumbs se habilitan solo.
          options.enableAppLifecycleBreadcrumbs = true;

          // ── Captura HTTP automatica ──────────────────────────────────
          // Cada request HTTP queda como breadcrumb (URL, status,
          // duration). Si despues hay un error, ves la cadena completa
          // de calls que precedieron al fallo.
          options.captureFailedRequests = true;
          options.maxRequestBodySize = MaxRequestBodySize.medium;
          options.maxResponseBodySize = MaxResponseBodySize.medium;

          // ── Native crash handlers (iOS + Android) ────────────────────
          // Captura crashes nativos del runtime de Flutter (iOS Swift,
          // Android Kotlin/JNI), no solo de Dart. Default true pero
          // explicito.
          options.attachThreads = true;

          // ── Privacy ──────────────────────────────────────────────────
          // No mandar screenshots (puede leakear datos del cliente),
          // no mandar IP del usuario (PII).
          options.attachScreenshot = false;
          options.sendDefaultPii = false;
        },
      );
      _enabled = true;
      debugPrint('Sentry initialized (env=${Env.sentryEnvironment})');
    } catch (e) {
      debugPrint('Sentry init failed (non-fatal): $e');
    }
  }
}
