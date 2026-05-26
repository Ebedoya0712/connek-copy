/// Claves usadas por `SharedPreferences`, `FlutterSecureStorage` y
/// `Hive` en toda la app. **Centralizar evita el bug de guardar con
/// `'user_token'` y leer con `'userToken'`.**
///
/// Si una clave es usada por una sola feature, vive en esa feature
/// (no acá). Acá solo van las que cruzan features o se setean en un
/// bootstrap y se leen desde otro lado.
class StorageKeys {
  StorageKeys._();

  // ── Theme / locale (SharedPreferences) ──────────────────────────
  /// Modo del tema persistido (`light`/`dark`/`system`).
  static const String theme = 'app_theme_mode';

  /// Idioma seleccionado por el usuario.
  static const String locale = 'app_locale';

  // ── Onboarding / first-run flags ────────────────────────────────
  /// `true` cuando el usuario completó el onboarding tour.
  static const String onboardingCompleted = 'onboarding_completed';

  // ── Offline queue (offline_queue_service) ───────────────────────
  /// Lista JSON de requests pendientes para reintentar cuando vuelva
  /// la red.
  static const String offlineQueue = 'offline_request_queue';

  // ── Push notifications ──────────────────────────────────────────
  /// Última fecha de sync del FCM token al backend.
  static const String fcmTokenSyncedAt = 'fcm_token_synced_at';

  // ── Chat (cleared/muted/last-read) ──────────────────────────────
  /// Conversaciones que el usuario "borró" localmente (no aparecen
  /// hasta que llegue un mensaje nuevo).
  static const String clearedChats = 'cleared_chats';

  /// Mapa `conversationId -> lastReadMessageId` para badges de unread.
  static const String lastReadMessages = 'last_read_messages';

  /// Conversaciones silenciadas (no muestran notificación).
  static const String mutedGroups = 'muted_groups';

  // ── Wallet / payments ───────────────────────────────────────────
  /// Último método de pago usado para sugerirlo en checkout.
  static const String lastPaymentMethod = 'last_payment_method_id';
}
