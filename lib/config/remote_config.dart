/// Wrapper sobre Firebase Remote Config para feature flags y
/// kill-switches.
///
/// **STUB** — la dep `firebase_remote_config` no está agregada.
/// Cuando una feature requiera un flag remoto, agregar la dep:
///
/// ```bash
/// flutter pub add firebase_remote_config
/// ```
///
/// Implementación target:
/// ```dart
/// import 'package:firebase_remote_config/firebase_remote_config.dart';
///
/// class RemoteConfig {
///   static final _rc = FirebaseRemoteConfig.instance;
///
///   static Future<void> init() async {
///     await _rc.setConfigSettings(RemoteConfigSettings(
///       fetchTimeout: const Duration(seconds: 10),
///       minimumFetchInterval: const Duration(hours: 1),
///     ));
///     await _rc.setDefaults({
///       'feature_x_enabled': false,
///       'kill_switch_payments': false,
///     });
///     await _rc.fetchAndActivate();
///   }
///
///   static bool getBool(String key) => _rc.getBool(key);
///   static String getString(String key) => _rc.getString(key);
///   static int getInt(String key) => _rc.getInt(key);
/// }
/// ```
///
/// Mientras tanto, los flags se hardcodean en `AppConfig` o se leen
/// del backend con un endpoint custom.
class RemoteConfig {
  RemoteConfig._();

  /// TODO: implementar con firebase_remote_config.
  static Future<void> init() async {}

  /// TODO: implementar.
  static bool getBool(String key, {bool defaultValue = false}) => defaultValue;

  /// TODO: implementar.
  static String getString(String key, {String defaultValue = ''}) =>
      defaultValue;

  /// TODO: implementar.
  static int getInt(String key, {int defaultValue = 0}) => defaultValue;
}
