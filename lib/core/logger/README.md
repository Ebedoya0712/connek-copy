# `core/logger/`

Logging centralizado. **Cero `debugPrint` ni `print` en código nuevo.**

## Archivos

| Archivo | Responsabilidad |
|---|---|
| `app_logger.dart` | API pública con `debug`, `info`, `warn`, `error`. En dev imprime a consola con formato legible. En prod descarta lo que no sea `error` y manda los errores a Sentry como excepciones. Los `info`/`warn` en prod se transforman en breadcrumbs de Sentry: si después hay un error, el contexto está disponible sin haber inundado el dashboard. |
| `log_filter.dart` | Enmascara PII antes de que el log salga a cualquier destino. Lista de patrones (emails, teléfonos, tarjetas, fiscal IDs, JWTs, tokens de Supabase, headers Authorization) reemplazados con versiones parciales (`m***@***.com`, `****1111`). Última línea de defensa contra leaks accidentales a Sentry. |

## Uso

```dart
import 'package:connek_frontend/core/logger/app_logger.dart';

AppLogger.info('Greg connected', context: {'business_id': bizId});
AppLogger.warn('FCM token refresh failed; will retry', error: e);
AppLogger.error('Could not load bookings', error: e, stackTrace: st);
```

Nunca pasés strings con datos sensibles concatenados — el filtro los detecta pero es mejor pasar `context: {...}` para que `log_filter` los enmascare con conocimiento de qué clave maneja PII.
