/// Wrapper para almacenamiento cifrado por el OS (Keychain en iOS,
/// Keystore + EncryptedSharedPreferences en Android).
///
/// **STUB** — la dep `flutter_secure_storage` no está agregada al
/// pubspec todavía. Cuando una feature requiera almacenar un secreto
/// custom (PIN biométrico, refresh token de integración third-party,
/// datos de tarjeta tokenizados), agregar la dep y reemplazar este
/// stub:
///
/// ```bash
/// flutter pub add flutter_secure_storage
/// ```
///
/// Implementación target:
/// ```dart
/// const _storage = FlutterSecureStorage(
///   aOptions: AndroidOptions(encryptedSharedPreferences: true),
///   iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
/// );
///
/// static Future<String?> get(String key) => _storage.read(key: key);
/// static Future<void> set(String key, String value) =>
///     _storage.write(key: key, value: value);
/// // ...
/// ```
///
/// **IMPORTANTE: los tokens de Supabase NO pasan por acá.** El SDK de
/// Supabase los persiste con `flutter_secure_storage` por su cuenta
/// (transitivamente — si Supabase está instalado, la dep ya existe).
class SecureStorage {
  SecureStorage._();

  static Future<String?> get(String key) async {
    throw UnimplementedError(
      'SecureStorage no implementado todavía. Ver doc del archivo.',
    );
  }

  static Future<void> set(String key, String value) async {
    throw UnimplementedError(
      'SecureStorage no implementado todavía. Ver doc del archivo.',
    );
  }

  static Future<void> remove(String key) async {
    throw UnimplementedError(
      'SecureStorage no implementado todavía. Ver doc del archivo.',
    );
  }

  static Future<bool> contains(String key) async {
    throw UnimplementedError(
      'SecureStorage no implementado todavía. Ver doc del archivo.',
    );
  }

  static Future<void> clearAll() async {
    throw UnimplementedError(
      'SecureStorage no implementado todavía. Ver doc del archivo.',
    );
  }
}
