# `routes/`

Routing centralizado: declaración de rutas + guards + transitions + observers + deep link resolution.

## Archivos esperados

| Archivo | Responsabilidad |
|---|---|
| `app_router.dart` | Instancia `GoRouter` + `routerProvider`. Compone las piezas de los demás archivos. |
| `route_paths.dart` | Listado declarativo de `GoRoute` (path + name + builder). 1:1 a una view. Si una pantalla no aparece acá, no es alcanzable por URL. |
| `route_guards.dart` | Funciones puras pre-navegación. Stack ordenado: region → auth → email verified → employee mode → business mode. Toda la `redirect` logic de GoRouter. |
| `route_transitions.dart` | Animaciones custom para rutas que no usan el default de plataforma. |
| `route_observers.dart` | Tracking automático de navegación a `core/logger/` y como breadcrumb a Sentry. Cualquier side-effect que sucede al cambiar de ruta va acá. |
| `deep_link_resolver.dart` | Resolver agnóstico al origen. Recibe `(entityType, id, metadata)` y devuelve la ruta de GoRouter correspondiente. Única fuente de verdad para "este id de booking abre tal pantalla". |
| `universal_link_handler.dart` | Captura `https://connek.app/...` y `connek://...` cuando el OS abre la app por link. Llama al resolver y navega. |

## Visibilidad de chrome por ruta

Dos niveles de decisión:

- **Estructural** (en `app_router.dart`): rutas sin chrome (login, signup, splash, full-screen) viven **fuera** del `ShellRoute`. Rutas con chrome viven adentro — `AppLayout` las envuelve automáticamente.
- **Variaciones dentro del shell** (en `lib/core/ui/componentes/widgets/header_builder.dart` + `chrome_config.dart`): ocultar pill menu, sacar bottom nav en una pantalla de detalle, header con back vs sin back. `AppLayout` lee `goRouterState.matchedLocation` y consulta la configuración. Si una ruta no aparece en el mapa, aplica el default (todo el chrome visible).

## Quién consume el resolver

- **`lib/core/push/push_service.dart`** — cuando llega una notificación con payload de deep link, llama al resolver.
- **`lib/routes/universal_link_handler.dart`** — cuando el OS abre la app por un link.
- **Una sola fuente de verdad, varios consumidores.**
