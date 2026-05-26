import 'package:shared_preferences/shared_preferences.dart';

/// Wrapper sobre `SharedPreferences`. Centraliza acceso a almacenamiento
/// local plano (no cifrado) — idioma, tema, onboarding flags, last
/// sync dates, flags de UI.
///
/// **Si filtrarse no daña al usuario, va acá.** Para datos sensibles
/// (tokens, biometric pin, claves), usá `secure_storage.dart`.
///
/// Las claves vienen de `core/constants/storage_keys.dart` — cero
/// string literals.
class SharedPrefsStorage {
  static SharedPreferences? _prefs;

  /// Inicializa el singleton. Llamar una vez al arranque (idempotente).
  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  static SharedPreferences get _instance {
    if (_prefs == null) {
      throw StateError(
        'SharedPrefsStorage no inicializado. '
        'Llamá `await SharedPrefsStorage.init()` antes de usar.',
      );
    }
    return _prefs!;
  }

  // ── Read ────────────────────────────────────────────────────────
  static String? getString(String key) => _instance.getString(key);
  static int? getInt(String key) => _instance.getInt(key);
  static bool? getBool(String key) => _instance.getBool(key);
  static double? getDouble(String key) => _instance.getDouble(key);
  static List<String>? getStringList(String key) =>
      _instance.getStringList(key);

  // ── Write ───────────────────────────────────────────────────────
  static Future<void> setString(String key, String value) =>
      _instance.setString(key, value);
  static Future<void> setInt(String key, int value) =>
      _instance.setInt(key, value);
  static Future<void> setBool(String key, bool value) =>
      _instance.setBool(key, value);
  static Future<void> setDouble(String key, double value) =>
      _instance.setDouble(key, value);
  static Future<void> setStringList(String key, List<String> value) =>
      _instance.setStringList(key, value);

  // ── Delete ──────────────────────────────────────────────────────
  static Future<void> remove(String key) => _instance.remove(key);
  static Future<void> clear() => _instance.clear();
  static bool contains(String key) => _instance.containsKey(key);
}
