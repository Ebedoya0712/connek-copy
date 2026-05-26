# `core/analytics/`

## Archivos

- `analytics_service.dart` — wrapper sobre Firebase Analytics. API: `track(eventName, params)`, `setUserProperty(key, value)`, `setUserId(id)`, `screenView(name)`. Punto único para tracking de eventos.

## Reglas

- Las features lo consumen como provider (`analyticsServiceProvider`). Nunca instancian `FirebaseAnalytics` directo.
- Eventos en `snake_case` (convención Firebase). Ej: `booking_created`, `chat_message_sent`, `service_added`.
- No mandar PII en `params` — pasa por el mismo `log_filter` antes de enviar.
