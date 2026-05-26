import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/logger/log_filter.dart';

/// Provider del wrapper de analytics. Punto único para tracking de
/// eventos. **Las features lo consumen como provider; nunca instancian
/// `FirebaseAnalytics` directo.**
final analyticsServiceProvider = Provider<AnalyticsService>((ref) {
  return AnalyticsService(FirebaseAnalytics.instance);
});

/// Wrapper sobre Firebase Analytics.
///
/// API:
///   - `track(name, params)` — log de evento.
///   - `setUserId(id)` — asocia eventos posteriores a un usuario.
///   - `setUserProperty(name, value)` — propiedad persistente.
///   - `screenView(name)` — log de pantalla vista.
///
/// Convenciones:
///   - Eventos en `snake_case` (Firebase los normaliza así).
///   - No mandar PII en params: el wrapper aplica `LogFilter.redactMap`
///     antes de enviar como última línea de defensa.
class AnalyticsService {
  final FirebaseAnalytics _analytics;

  AnalyticsService(this._analytics);

  /// Envía un evento custom. `name` debe estar en `snake_case` y tener
  /// max 40 caracteres (limit de Firebase).
  Future<void> track(
    String name, {
    Map<String, Object>? params,
  }) async {
    try {
      final clean = params == null
          ? null
          : LogFilter.redactMap(params).map(
              (k, v) => MapEntry(k, v ?? ''),
            );
      await _analytics.logEvent(
        name: name,
        parameters: clean?.cast<String, Object>(),
      );
    } catch (_) {
      // best-effort; analytics nunca rompe la UX
    }
  }

  /// Setea el user_id que se asocia a todos los eventos posteriores.
  /// Llamar al login con el `client.id` (no con email ni nombre).
  Future<void> setUserId(String? id) async {
    try {
      await _analytics.setUserId(id: id);
    } catch (_) {}
  }

  /// Setea una user property persistente (idioma, plan, role).
  Future<void> setUserProperty(String name, String? value) async {
    try {
      await _analytics.setUserProperty(name: name, value: value);
    } catch (_) {}
  }

  /// Log de cambio de pantalla. Para observers de GoRouter.
  Future<void> screenView(String name) async {
    try {
      await _analytics.logScreenView(screenName: name);
    } catch (_) {}
  }
}
