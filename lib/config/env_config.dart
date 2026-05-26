import 'package:flutter/foundation.dart';

/// Configuración derivada por entorno (dev / staging / prod).
///
/// Distinguir de `bootstrap/env_bootstrap.dart`:
///   - `EnvBootstrap` carga variables de entorno **crudas** del .env.
///   - `EnvConfig` las consume con valores tipados + defaults por
///     entorno (timeouts, log verbosity, endpoints derivados).
///
/// Selección activa: `currentEnvConfig` resuelve según el flavor del
/// build. Hoy detecta `kReleaseMode`; flavor explícito vía `--dart-define`
/// se puede agregar después.
abstract class EnvConfig {
  /// Nombre del entorno para logs/analytics ("dev", "staging", "prod").
  String get name;

  /// Timeout default para HTTP requests del ApiClient.
  Duration get apiTimeout;

  /// Backoff máximo para reconexiones del WebSocket.
  Duration get realtimeReconnectMaxBackoff;

  /// Si verbose-logging está habilitado (más detalle a `AppLogger`
  /// que en prod).
  bool get verboseLogging;
}

class _DevEnvConfig implements EnvConfig {
  @override
  final String name = 'dev';

  @override
  final Duration apiTimeout = const Duration(seconds: 30);

  @override
  final Duration realtimeReconnectMaxBackoff = const Duration(seconds: 30);

  @override
  final bool verboseLogging = true;

  const _DevEnvConfig();
}

class _ProdEnvConfig implements EnvConfig {
  @override
  final String name = 'prod';

  @override
  final Duration apiTimeout = const Duration(seconds: 12);

  @override
  final Duration realtimeReconnectMaxBackoff = const Duration(seconds: 60);

  @override
  final bool verboseLogging = false;

  const _ProdEnvConfig();
}

/// Config activo. Inmutable durante la sesión.
final EnvConfig currentEnvConfig =
    kReleaseMode ? const _ProdEnvConfig() : const _DevEnvConfig();
