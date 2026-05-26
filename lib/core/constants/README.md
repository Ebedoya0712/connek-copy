# `core/constants/`

Constantes globales de la app — única fuente de verdad para strings que aparecen en múltiples lugares.

## Archivos

| Archivo | Responsabilidad |
|---|---|
| `storage_keys.dart` | Claves usadas por `SharedPreferences` y `secure_storage`. Centralizar evita el bug de guardar con `'user_token'` y leer con `'userToken'`. |
| `notification_channels.dart` | IDs de canales FCM. Una sola fuente de verdad para que crear y consumir el canal usen exactamente el mismo string. |

## Convención

- Constantes top-level (no dentro de clases) para acceso directo: `StorageKeys.theme`, `NotificationChannels.bookings`.
- Si una constante es usada por una sola feature → vive en esa feature, no acá.
