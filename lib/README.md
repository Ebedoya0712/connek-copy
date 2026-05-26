# `lib/`

Estructura de la app Flutter. Para el contexto completo (roles, backend, reglas) leé `../CLAUDE.md`.

## Top-level

| Carpeta | Responsabilidad |
|---|---|
| `main.dart` | Entry imperativo. Llama bootstraps en orden + `runApp`. ~80 líneas. No contiene lógica de dominio. |
| `app.dart` | Árbol de widgets. Define `MyApp` y `ConnekApp`. Acá nace `ProviderScope`. |
| `bootstrap/` | Inicializaciones one-shot. Cada archivo expone `Future<void> initX()`. Corren una vez al arranque y quedan inertes. |
| `routes/` | Routing: `app_router`, `route_paths`, `route_guards`, `route_transitions`, `route_observers`, `deep_link_resolver`, `universal_link_handler`. |
| `config/` | Configuración mutable: `env_config` (por flavor), `app_config` (estado app-level), `remote_config` (Firebase Remote Config). |
| `core/` | Infraestructura técnica. Nada de dominio. (Network, Push, Logger, Analytics, Storage, Constants, Theme, Utils, UI design system, Models compartidos, Providers compartidos.) |
| `features/` | Una carpeta por feature de usuario. Cada feature: `providers/ services/ widgets/ views/ models/{dtos/}`. |

## Convenciones rápidas

- Archivos `snake_case`, clases `PascalCase`, providers `camelCaseProvider`, file-private `_underscore`.
- 4 bloques de imports separados por línea en blanco: `dart:`, `package:flutter*`, terceros `package:`, `package:connek_frontend/` interno.
- File header doc opcional en archivos nuevos:
  ```dart
  /// Responsibility: <una línea>
  /// Used by: <consumers principales>
  ```
- Cada carpeta principal tiene su propio `README.md` con detalles.

## Arranque

```
main.dart
   ├─ env_bootstrap.init()         (lee + valida .env)
   ├─ WidgetsFlutterBinding.ensureInitialized()
   ├─ error handlers (ErrorWidget.builder, FlutterError.onError)
   ├─ locale_bootstrap.init()      (date formatting es/en/fr/ru)
   ├─ usePathUrlStrategy()         (web only)
   ├─ permissions_bootstrap.init() (Android battery exemption)
   ├─ firebase_bootstrap.init()    (FCM + Crashlytics + Analytics + bg handler)
   ├─ supabase_bootstrap.init()    (PKCE, NO toca red)
   ├─ sentry_bootstrap.init()      (DSN desde Env)
   ├─ notification_channels_bootstrap.init() (Android channels)
   └─ runApp(ProviderScope(...))
       └─ MyApp → appInitProvider (.when loading/error/data)
                  ├─ GoogleFonts preload
                  └─ session refresh (recoverable)
            └─ ConnekApp → ShadApp.router → ShellRoute → AppLayout → ruta
```
