# `bootstrap/`

Inicialización por servicio que corre **una única vez** al arranque y queda inerte después.

## Regla mental

Si una operación es `Future<void> initX()` one-shot, sin Riverpod, sin estado vivo después → va acá. Corre, termina, se olvida.

Ejemplos válidos: `Firebase.initializeApp`, `Supabase.initialize`, `initializeDateFormatting`, registro de canales Android.

**No va acá** lo que tiene listeners, estado propio, o depende de Riverpod. Eso lo "activa" `app.dart` o `appInitProvider` llamando un método (`CallkitService.instance.init()`, `AppLinks().listen(...)`).

## Orden de ejecución (en `main.dart`)

1. `env_bootstrap` — primero. Sin Env cargado, los demás bootstraps no pueden arrancar.
2. `sentry_bootstrap` — segundo, para capturar errores de los inits siguientes.
3. `firebase_bootstrap` — FCM, Crashlytics, Analytics, Remote Config.
4. `supabase_bootstrap` — depende de Env (URL + anon key).
5. `locale_bootstrap` — DateFormat para es/en/fr/ru.
6. `notification_channels_bootstrap` — Android only.
7. `permissions_bootstrap` — Android battery exemption.

## Archivos esperados

- `env_bootstrap.dart`
- `firebase_bootstrap.dart`
- `supabase_bootstrap.dart`
- `locale_bootstrap.dart`
- `sentry_bootstrap.dart`
- `notification_channels_bootstrap.dart`
- `permissions_bootstrap.dart`

> **FCM background handler**: la función `_firebaseMessagingBackgroundHandler` debe quedar **top-level** con `@pragma('vm:entry-point')`. Si la metés dentro de una clase, FCM no la invoca cuando la app está cerrada.
