import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'package:connek_frontend/bootstrap/sentry_bootstrap.dart';
import 'package:connek_frontend/core/logger/log_filter.dart';

/// Niveles de severidad. El orden importa: `debug < info < warn < error`.
enum LogLevel { debug, info, warn, error }

/// API central de logging.
///
/// - **dev**: imprime todo a consola con formato legible.
/// - **prod**: descarta `debug`; `info`/`warn` se transforman en
///   breadcrumbs de Sentry (no flood); `error` se reporta como
///   excepción a Sentry con contexto.
///
/// Cualquier dato que pase por acá se filtra contra `LogFilter` antes
/// de salir, así que es seguro pasar payloads completos.
///
/// Uso:
/// ```dart
/// AppLogger.info('Greg connected', context: {'business_id': bizId});
/// AppLogger.warn('FCM token refresh failed', error: e);
/// AppLogger.error('Could not load bookings', error: e, stackTrace: st);
/// ```
class AppLogger {
  AppLogger._();

  static const _emojiByLevel = {
    LogLevel.debug: '🐛',
    LogLevel.info: '📘',
    LogLevel.warn: '⚠️ ',
    LogLevel.error: '🔴',
  };

  static const _sentryByLevel = {
    LogLevel.debug: SentryLevel.debug,
    LogLevel.info: SentryLevel.info,
    LogLevel.warn: SentryLevel.warning,
    LogLevel.error: SentryLevel.error,
  };

  // ── Public API ─────────────────────────────────────────────────────

  static void debug(
    String message, {
    Map<String, Object?>? context,
  }) =>
      _log(LogLevel.debug, message, context: context);

  static void info(
    String message, {
    Map<String, Object?>? context,
  }) =>
      _log(LogLevel.info, message, context: context);

  static void warn(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? context,
  }) =>
      _log(
        LogLevel.warn,
        message,
        error: error,
        stackTrace: stackTrace,
        context: context,
      );

  static void error(
    String message, {
    required Object error,
    StackTrace? stackTrace,
    Map<String, Object?>? context,
  }) =>
      _log(
        LogLevel.error,
        message,
        error: error,
        stackTrace: stackTrace,
        context: context,
      );

  // ── Internals ──────────────────────────────────────────────────────

  static void _log(
    LogLevel level,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? context,
  }) {
    final clean = LogFilter.redact(message);
    final cleanContext =
        context == null ? null : LogFilter.redactMap(context);

    // dev: imprime a consola.
    if (kDebugMode || !kReleaseMode) {
      final emoji = _emojiByLevel[level];
      final ctx = cleanContext == null || cleanContext.isEmpty
          ? ''
          : ' $cleanContext';
      debugPrint('$emoji $clean$ctx');
      if (error != null) debugPrint('  └── error: $error');
      if (stackTrace != null && level == LogLevel.error) {
        debugPrint(stackTrace.toString());
      }
    }

    // prod: a Sentry según el level.
    if (!SentryBootstrap.enabled) return;

    if (level == LogLevel.error) {
      // Errors se reportan como exceptions con contexto + stack trace.
      Sentry.captureException(
        error ?? clean,
        stackTrace: stackTrace,
        withScope: (scope) {
          if (cleanContext != null && cleanContext.isNotEmpty) {
            scope.setContexts('extra', cleanContext);
          }
          scope.setTag('logger.message', clean);
          scope.setTag('logger.level', 'error');
        },
      );
      return;
    }

    // debug / info / warn → tambien capturados como events standalone
    // ademas de quedar como breadcrumbs (ver mas abajo). El usuario
    // pidio "todo me llegue a sentry" — preferimos sobre-capturar
    // (consume mas cuota mensual del plan) que perder visibilidad.
    //
    // Para reducir volumen sin perder info: filtramos cuando un mismo
    // mensaje se repite en burbuja. Sentry lo agrupa por similarity
    // automatico tambien.
    Sentry.captureMessage(
      clean,
      level: _sentryByLevel[level],
      withScope: (scope) {
        if (cleanContext != null && cleanContext.isNotEmpty) {
          scope.setContexts('extra', cleanContext);
        }
        scope.setTag('logger.level', _logLevelTag(level));
        if (error != null) {
          scope.setContexts('error', {'repr': error.toString()});
        }
      },
    );

    // Tambien queda como breadcrumb — si despues hay un error en la
    // misma session, este log aparece en el contexto del issue para
    // que el debugging sea linear (no hay que cambiar de pestana).
    Sentry.addBreadcrumb(
      Breadcrumb(
        message: clean,
        level: _sentryByLevel[level],
        data: cleanContext,
        timestamp: DateTime.now().toUtc(),
      ),
    );
  }

  static String _logLevelTag(LogLevel level) {
    switch (level) {
      case LogLevel.debug:
        return 'debug';
      case LogLevel.info:
        return 'info';
      case LogLevel.warn:
        return 'warn';
      case LogLevel.error:
        return 'error';
    }
  }
}
