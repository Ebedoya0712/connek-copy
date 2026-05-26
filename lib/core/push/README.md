# `core/push/`

Stack de notificaciones (FCM + locales + CallKit).

## Archivos

| Archivo | Responsabilidad |
|---|---|
| `push_service.dart` | Orquesta la recepción de pushes FCM. Cuando llega una notificación con payload de deep link, llama a `routes/deep_link_resolver.dart`. **No contiene la lógica del deep link.** |
| `push_token_manager.dart` | Registro y rotación de tokens FCM. Sincroniza con backend cuando el token cambia. |
| `local_notifications.dart` | Notificaciones disparadas desde la app (no FCM). Toasts, recordatorios locales. |
| `callkit_service.dart` | iOS CallKit + Android full-screen incoming call. Wakelock, listeners onAccepted/onRejected, navegación a `/call/:id`. |

## Reglas

- Los IDs de canales Android viven en `core/constants/notification_channels.dart`. Cero string literals.
- `push_service` resuelve la categoría del push si falta usando `entity_id` en el payload (chat → conversation_id, booking → booking_id, etc.). Lógica de fallback en `routes/deep_link_resolver.dart`.
- iOS: el `aps.category` se promueve al root del payload en `AppDelegate.swift` flatten — sin eso, el resolver Flutter no recibe `category`.
