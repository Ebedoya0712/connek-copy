# `config/`

Configuración mutable de la **aplicación**. Distinguir de capas vecinas:

- **`config/app_config.dart`** — estado de la app. NO del usuario, NO del dispositivo.
- **`config/remote_config.dart`** — wrapper sobre Firebase Remote Config para feature flags y kill-switches controlados desde el backend.
- **`config/env_config.dart`** — configuración que varía por entorno (dev / staging / prod). Define la interfaz `EnvConfig` con valores por entorno y expone `currentEnvConfig` con el config activo según el flavor del build. Acá viven cosas como timeouts más laxos en dev, logging verboso en staging, endpoints distintos por entorno.

## Diferencia con `bootstrap/env_bootstrap.dart`

- **`bootstrap/env_bootstrap.dart`** — carga y valida las variables de entorno **crudas** (de `.env`).
- **`config/env_config.dart`** — las consume con valores tipados, expone defaults por entorno, agrupa los valores derivados (ej. `apiTimeout`, `realtimeReconnectMaxBackoff`).

`EnvConfig` no se reasigna en runtime — es estático por build. Si el valor cambia con el usuario o con un toggle, va a `app_config` o `remote_config`.
