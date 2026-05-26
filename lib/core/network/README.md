# `core/network/`

Capa única de transporte. Provee la fachada `ApiClient` que las features consumen, y por debajo coordina dos canales (WebSocket RPC y HTTP) con fallback automático. **Las features no eligen transporte**: pasan su request al `ApiClient` y la capa decide.

## Archivos

| Archivo | Responsabilidad |
|---|---|
| `api_client.dart` | Cliente HTTP centralizado con `get`, `post`, `put`, `patch`, `delete` y variantes multipart. Apunta a `Env.apiUrl` y configura timeouts según `currentEnvConfig`. Único punto desde el cual las features hablan con el backend por HTTP. Se expone como `apiClientProvider`; los services lo reciben por constructor. |
| `websocket_client.dart` | Cliente WebSocket para tiempo real. Maneja la conexión completa: handshake con timeout, heartbeat (ping cada N seg), reconnect con backoff exponencial cap a M seg en loop infinito, reconnect inmediato cuando vuelve la red, reconnect/disconnect cuando cambia la sesión de Supabase. Encima del transporte implementa **RPC**: cada llamada lleva un `request_id` que el backend devuelve en la respuesta para matchear. Se consume como un async normal: `await ws.call('action', payload)`. Cuando el socket muere, todos los completers pendientes se rechazan inmediatamente para que el caller pueda caer a HTTP rápido. Expone dos streams: mensajes entrantes que no son respuestas RPC (push events, presence, typing) y estado de conexión. |
| `api_interceptors.dart` | Plugins automáticos en cada request. `AuthInterceptor` recibe un `TokenProvider` por constructor (NO lee Supabase directo: queda desacoplado). Si el token está por expirar (60s antes), dispara refresh. `LoggingInterceptor` reporta a `core/logger/`. `RetryInterceptor` reintenta con backoff ante timeouts y 5xx. |

## Inyección del token de auth (regla)

`ApiClient` **NO importa** `AuthService`, ni Supabase, ni Riverpod.

`AuthService` (en `features/auth/`) es el único archivo que conoce Supabase Auth.

El cableado vive en un único lugar — los providers de `AuthInterceptor` y `ApiClient`:

```dart
final authInterceptorProvider = Provider<AuthInterceptor>((ref) {
  return AuthInterceptor(
    getToken: () => ref.read(authServiceProvider).currentToken(),
  );
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    baseUrl: Env.apiUrl,
    interceptors: [ref.watch(authInterceptorProvider), ...],
  );
});
```

Los services de feature llaman `apiClient.get('/bookings')` y el header de auth se inyecta solo. `WebSocketClient` sigue el mismo patrón: recibe `getToken` por constructor, no importa `AuthService` ni Supabase.
