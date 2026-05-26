/// Estado app-level (NO del usuario, NO del dispositivo).
///
/// Para diferenciar de capas vecinas:
///   - `EnvConfig` — varía por entorno (dev/staging/prod).
///   - `RemoteConfig` — feature flags y kill-switches del backend.
///   - `AppConfig` — defaults + constantes de la app misma (límites,
///     versiones de schema local, valores fijos no derivados de env
///     ni de backend).
///
/// Si un valor cambia con el usuario o con el flavor del build, no va
/// acá.
class AppConfig {
  AppConfig._();

  /// Versión de schema de los datos persistidos localmente
  /// (SharedPreferences, Hive). Bumpear cuando cambia el formato y
  /// añadir migración en el storage layer.
  static const int storageSchemaVersion = 1;

  /// Tamaño máximo (KB) de un mensaje en el chat (texto). El backend
  /// también valida; este es el guardrail de UI.
  static const int maxChatMessageSizeKb = 256;

  /// Cantidad máxima de adjuntos por mensaje.
  static const int maxAttachmentsPerMessage = 10;

  /// Default page size para listas paginadas (chats, bookings, etc.).
  static const int defaultPageSize = 20;

  /// TTL default para entradas de cache (cuando una feature no
  /// especifica uno propio).
  static const Duration defaultCacheTtl = Duration(minutes: 30);
}
