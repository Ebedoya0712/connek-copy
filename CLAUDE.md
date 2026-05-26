# Connek

App Flutter multi-rol. Roles: **Cliente**, **Business owner**, **Staff**, y dos agentes IA (**Greg** Office, **Luci** Marketing) que viven en `connek-agents/`.

> Esta guía está dirigida a Claude (y a cualquier dev nuevo). Leéla antes de tocar código. Mantenela viva — si añadís un concepto nuevo (un servicio core, una capa nueva), agregalo acá.

---

## Punto de entrada por tarea

| Tarea | Archivos clave |
|---|---|
| Auth flow | `lib/features/auth/`, `lib/bootstrap/supabase_bootstrap.dart`, `lib/features/auth/services/auth_service.dart` |
| Push notification | `lib/routes/deep_link_resolver.dart`, `lib/core/push/` |
| Realtime / WebSocket | `lib/core/network/websocket_client.dart` (RPC con `request_id`, heartbeat, reconnect exponencial) |
| HTTP API | `lib/core/network/api_client.dart` (único transporte HTTP — `apiClientProvider`) |
| Theme / spacing / colors | `lib/core/theme/ck_tokens.dart` (CkColors + CkSpacing + CkRadius + CkTypography + CkBrandColors + CkOverlay). `app_tokens.dart` es **legacy** y solo expone `AppTheme`/`AppColors`/`AppTypography` que aún consumen pantallas no migradas. **Nunca hardcodear hex, Colors.* literal, ni `EdgeInsets.all(N)` con número mágico.** Lint guard: `tools/check_tokens.sh`. |
| Routing y guards | `lib/routes/{app_router,route_paths,route_guards}.dart` |
| Bootstrap (init de servicios) | `lib/main.dart` (entry imperativo) → `lib/bootstrap/*.dart` (one-shots: env, firebase, supabase, locale, sentry, channels, permissions) → `lib/app.dart` (árbol de widgets) |
| Toggle de modo (cliente / business / staff) | `lib/core/providers/user_mode_provider.dart` |
| Cuentas / quién es el usuario | `lib/core/providers/accounts_provider.dart` (resuelve businesses propios + businesses_staff) |
| Header / chrome / nav | `lib/core/widgets/header_builder.dart` + `lib/core/widgets/layout.dart` (AppLayout) |
| Logger | `lib/core/logger/app_logger.dart` (`AppLogger.info/warn/error`) — filtra PII, manda errors a Sentry |
| Feature flags / remote config | `lib/config/remote_config.dart` |
| Variables de entorno | `lib/bootstrap/env_bootstrap.dart` (carga + valida) → consumido vía `Env.x` |

---

## Estructura `lib/`

```
lib/
├─ main.dart                  Entry imperativo. Llama bootstraps en orden + runApp.
├─ app.dart                   Árbol de widgets (MyApp, ConnekApp). ProviderScope nace acá.
├─ bootstrap/                 One-shots de inicialización (env, firebase, supabase, ...).
├─ routes/                    Routing: app_router, route_paths, route_guards, deep_link_resolver, universal_link_handler.
├─ config/                    Configuración mutable: env_config (por flavor), app_config, remote_config.
├─ core/
│  ├─ network/                api_client + websocket_client + api_interceptors.
│  ├─ push/                   FCM + local notifications + CallKit.
│  ├─ logger/                 AppLogger central + log_filter (PII).
│  ├─ analytics/              Wrapper Firebase Analytics.
│  ├─ storage/                Wrappers SharedPreferences / SecureStorage / Hive / Filesystem.
│  ├─ constants/              storage_keys, notification_channels.
│  ├─ theme/                  app_tokens.dart (paleta + spacing + tokens). NO TOCAR sin razón fuerte.
│  ├─ utils/                  format/ (date, currency, phone), validators/ (email, password, phone).
│  ├─ ui/                     Design system: atoms / molecules / organisms / widgets (AppLayout, headers).
│  ├─ models/                 Modelos de dominio core (user, accounts, …).
│  ├─ providers/              Providers core compartidos (theme, locale, user_mode, ...).
│  └─ services/               (Legacy) servicios que aún no fueron migrados a core/network|push|storage.
└─ features/
   ├─ <feature_name>/
   │  ├─ providers/           Estado UI + coordinación de services.
   │  ├─ services/            Habla con core/network. Recibe ApiClient por DI.
   │  ├─ widgets/             Componentes visuales privados de la feature.
   │  ├─ views/               Pantallas mapeadas a rutas. Composición sin lógica de dominio.
   │  └─ models/              Modelos de dominio de la feature.
   │     └─ dtos/             (opcional) refleja la forma exacta del API.
```

---

## Reglas no-negociables

1. **Una sola API client (`apiClientProvider`).** Cualquier service nuevo recibe `ApiClient` por constructor.
2. **Token de auth vía DI.** El interceptor `AuthInterceptor` recibe `getToken: Future<String?> Function()` por constructor. Solo `lib/features/auth/services/auth_service.dart` conoce Supabase Auth.
3. **Logging:** `AppLogger.{debug,info,warn,error}`. **Nunca** `debugPrint` ni `print` en código nuevo. Errors van a Sentry; info/warn como breadcrumbs.
4. **Storage keys:** solo desde `lib/core/constants/storage_keys.dart`. Cero string literals esparcidos.
5. **Notification channels:** solo desde `lib/core/constants/notification_channels.dart`.
6. **Theme:** cualquier widget visual consume `lib/core/theme/ck_tokens.dart` (CkColors, CkSpacing, CkRadius, CkTypography, CkBrandColors, CkOverlay). Cero hex hardcoded, cero `Colors.white/black/grey/...` literal, cero `EdgeInsets.all(N)` con número mágico. Excepciones permitidas: `Colors.transparent`, fuentes dinámicas del editor de facturas. Font global = `GoogleSansFlex`. El lint guard `tools/check_tokens.sh` falla la build si se rompen estas reglas.
7. **DI con Riverpod:** services no construyen sus dependencias — entran por constructor desde un `Provider`.
8. **Imports en 4 bloques** separados por línea en blanco: `dart:`, `package:flutter*`, `package:` (terceros), `package:connek_frontend/` (interno absoluto). Preferí absolutos sobre relativos.
9. **Naming:** archivos `snake_case`, clases `PascalCase`, providers `camelCaseProvider`, file-private con `_`.
10. **Views sin lógica:** una `view` compone widgets y mapea a una ruta. No tiene `switch` sobre estado de dominio ni `if` sobre datos del API. La lógica vive en `providers/` y `services/`.

---

## Mapa de roles

- **Cliente** (`/client/*`) → home, request services, ver bookings, chat con businesses, wallet.
- **Business owner** (`/business/*`, `/office/*`) → leads, clients, agenda, sales, services, employees, accounting, Greg/Luci config.
- **Staff** (`/employee`) → portal único con tareas asignadas, attendance, chat con dueño/equipo.
- **Greg** (AI Office, repo `connek-agents/greg/`) → chatbot que atiende a clientes en nombre del business. Workflows: bookings, purchases, invoices, qualifying. Configurable vía mobile + admin web.
- **Luci** (AI Marketing, repo `connek-agents/luci/`) → asistente de campañas y copys.

## Backend stack

- **`connek-ai`** (FastAPI, Heroku `connek-dev-env`) — auth proxy, business CRUD, payments, push dispatching, message queue.
- **`connek-agents`** (LangGraph, Heroku `connek-agents`) — Greg + Luci con tools al backend.
- **`connek-admin`** (SvelteKit) — panel admin web.
- Auth: **Supabase** (PKCE flow). DB: Supabase Postgres. Realtime: Supabase Realtime via custom WebSocket RPC.

## Pipeline de datos

```
widget → provider → service → ApiClient/WebSocketClient → backend
                                       ↓ DTO → modelo de dominio
widget ← provider ← service
```

El widget y el provider **nunca ven un DTO**. La conversión es responsabilidad exclusiva del service.

## Logout y limpieza

Al hacer logout: `Supabase.auth.signOut()` → `authStateProvider` cambia → `accountsProvider` se invalida → todos los providers que dependen de él se cortan en cascada (Riverpod). `secure_storage` y `cache_storage` se limpian en `auth_service.signOut()`.

---

## Histórico de migración

- **2026-05-09**: arranque migración a Clean Architecture + MVC (Pass 0/12). Plan en `~/.claude/plans/osea-recuerda-que-los-mossy-metcalfe.md`.
