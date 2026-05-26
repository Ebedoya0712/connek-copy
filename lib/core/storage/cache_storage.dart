/// Cache local con TTL. Pensado sobre Hive en futuro pero hoy expone
/// solo la API target — la implementación se hace en un Pass posterior
/// cuando la usemos en una feature concreta (ej. cachear `services`,
/// `accounts`, `business_info`).
///
/// Cada entry lleva su tiempo de vencimiento en epoch ms. `get`
/// devuelve `null` si la entrada expiró (lazy eviction).
///
/// Stub por ahora — el plan completo agrega Hive como dep cuando
/// se necesite la primera vez.
class CacheStorage {
  CacheStorage._();

  /// TODO: implementar con Hive cuando una feature requiera cache
  /// persistente con TTL. Hasta entonces, las features que necesiten
  /// cache simple en memoria pueden usar AsyncValue de Riverpod
  /// (autoDispose con keepAlive).
  static Future<T?> get<T>(String key) async => null;

  /// TODO: implementar.
  static Future<void> set<T>(
    String key,
    T value, {
    Duration ttl = const Duration(hours: 1),
  }) async {}

  /// TODO: implementar.
  static Future<void> remove(String key) async {}

  /// TODO: implementar.
  static Future<void> clear() async {}
}
