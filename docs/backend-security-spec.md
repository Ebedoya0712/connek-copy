# Backend Spec — Security (2FA + Sesiones)

> Endpoints que el frontend espera del backend (`connek-ai`) para:
> - Verificación en 2 pasos (2FA) por correo
> - Gestión de sesiones activas + historial
>
> El cliente NO toca la DB. Solo Supabase Auth.

---

## 1. Schema SQL

### Columna 2FA en `client`

```sql
ALTER TABLE client
  ADD COLUMN IF NOT EXISTS two_factor_enabled boolean DEFAULT false;
```

### Tabla `auth_codes` (reutilizar la del staff invite)

> Si ya tienes una tabla `auth_codes` o similar para los códigos de
> invitación de staff, REUSAR el mismo generador y la misma tabla añadiendo
> una columna `purpose` para distinguir el uso.

```sql
ALTER TABLE auth_codes
  ADD COLUMN IF NOT EXISTS purpose text DEFAULT 'staff_invite';
-- valores: 'staff_invite' | 'two_factor_login' | 'two_factor_settings'
```

Si no existe, crear:

```sql
CREATE TABLE IF NOT EXISTS auth_codes (
  id           bigserial PRIMARY KEY,
  user_id      uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  code         varchar(6) NOT NULL,           -- código de 6 dígitos
  purpose      text NOT NULL DEFAULT 'two_factor_login',
  expires_at   timestamptz NOT NULL,           -- created_at + 10 min
  consumed_at  timestamptz,
  attempts     int NOT NULL DEFAULT 0,
  created_at   timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS auth_codes_user_purpose_idx
  ON auth_codes(user_id, purpose, consumed_at);
```

### Tabla `user_sessions`

```sql
CREATE TABLE IF NOT EXISTS user_sessions (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  jwt_jti         text UNIQUE,                 -- claim "jti" del JWT, para revocar
  device_name     text,                        -- "iPhone 15 Pro", "Chrome on Mac"
  device_type     text,                        -- ios | android | web | desktop
  user_agent      text,
  ip              text,
  location        text,                        -- ciudad, país (resolución backend)
  created_at      timestamptz NOT NULL DEFAULT now(),
  last_active_at  timestamptz NOT NULL DEFAULT now(),
  revoked_at      timestamptz
);

CREATE INDEX IF NOT EXISTS user_sessions_user_id_idx ON user_sessions(user_id);
CREATE INDEX IF NOT EXISTS user_sessions_jwt_jti_idx ON user_sessions(jwt_jti);
```

### RLS

Ambas tablas tienen RLS habilitado **sin policies** → solo el service role
puede leer/escribir. El backend Python las maneja con Service Role Key.

```sql
ALTER TABLE auth_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_sessions ENABLE ROW LEVEL SECURITY;
```

---

## 2. Endpoints HTTP

Todos requieren JWT válido en `Authorization: Bearer <token>`.

### 2FA

#### `POST /auth/2fa/toggle`

Activa o desactiva 2FA en el `client` del usuario actual.

Body:
```json
{ "enabled": true }
```

Respuesta:
```json
{ "success": true, "two_factor_enabled": true }
```

Implementación:
```python
@router.post("/auth/2fa/toggle")
async def toggle_2fa(payload: ToggleBody, user=Depends(require_auth)):
    await db.client.update({"two_factor_enabled": payload.enabled}).eq("user_id", user.id)
    return {"success": True, "two_factor_enabled": payload.enabled}
```

#### `POST /auth/2fa/send-code`

Genera un código de 6 dígitos, lo guarda en `auth_codes` con
`purpose='two_factor_login'` (TTL 10 min) y lo envía por email al usuario actual.

> **REUSAR el mismo generador que usas en `/staff/{id}/send-code`**.

Body: `{}` (vacío)

Respuesta:
```json
{ "success": true, "expires_in": 600 }
```

Implementación:
```python
@router.post("/auth/2fa/send-code")
async def send_2fa_code(user=Depends(require_auth)):
    code = generate_code()                 # ← misma función que staff invite
    await db.auth_codes.insert({
        "user_id": user.id,
        "code": code,
        "purpose": "two_factor_login",
        "expires_at": utcnow() + timedelta(minutes=10),
    })
    await send_email(
        to=user.email,
        subject="Tu código de verificación",
        body=f"Tu código de Connek es: {code}",
    )
    return {"success": True, "expires_in": 600}
```

#### `POST /auth/2fa/verify-code`

Verifica un código. Si es válido, marca el `auth_codes` como consumido.

Body:
```json
{ "code": "482910" }
```

Respuesta éxito:
```json
{ "success": true }
```

Respuesta fallo:
```json
{ "success": false, "error": "Código incorrecto o expirado" }
```

Implementación:
```python
@router.post("/auth/2fa/verify-code")
async def verify_2fa_code(payload: CodeBody, user=Depends(require_auth)):
    row = await db.auth_codes.select().eq("user_id", user.id) \
        .eq("purpose", "two_factor_login") \
        .is_("consumed_at", None) \
        .order("created_at", desc=True).limit(1).single()

    if not row or row["expires_at"] < utcnow():
        return {"success": False, "error": "Código expirado"}
    if row["attempts"] >= 5:
        return {"success": False, "error": "Demasiados intentos"}
    if row["code"] != payload.code:
        await db.auth_codes.update({"attempts": row["attempts"] + 1}).eq("id", row["id"])
        return {"success": False, "error": "Código incorrecto"}

    await db.auth_codes.update({"consumed_at": utcnow()}).eq("id", row["id"])
    return {"success": True}
```

---

### Sesiones

#### `GET /auth/sessions`

Lista todas las sesiones del usuario actual (activas + históricas).

Query params:
- `?active=true` → solo sesiones no revocadas

Respuesta:
```json
{
  "success": true,
  "data": [
    {
      "id": "uuid",
      "device_name": "iPhone 15 Pro",
      "device_type": "ios",
      "user_agent": "Connek/1.0 (iOS 17)",
      "ip": "189.45.67.12",
      "location": "Caracas, VE",
      "created_at": "2026-04-11T15:00:00Z",
      "last_active_at": "2026-04-11T16:30:00Z",
      "revoked_at": null,
      "is_current": true
    }
  ]
}
```

Para detectar `is_current`, comparar el `jti` del JWT del request con el
`jwt_jti` de cada sesión.

#### `DELETE /auth/sessions/{id}`

Revoca una sesión específica. Marca `revoked_at` y agrega el `jwt_jti` a una
denylist en Redis o en memoria. Las próximas requests con ese token serán
rechazadas (401).

Respuesta:
```json
{ "success": true }
```

#### `POST /auth/sessions/revoke-others`

Revoca todas las sesiones del usuario excepto la del request actual.

Respuesta:
```json
{ "success": true, "revoked_count": 3 }
```

---

## 3. Middleware: registrar sesión en cada login

En el endpoint que valida el JWT (o un middleware al inicio del request):

```python
@app.middleware("http")
async def track_session(request: Request, call_next):
    token = extract_jwt(request)
    if not token:
        return await call_next(request)

    claims = decode_jwt(token)
    jti = claims.get("jti")
    user_id = claims.get("sub")

    # Upsert sesión
    existing = await db.user_sessions.select().eq("jwt_jti", jti).maybeSingle()
    if existing is None:
        await db.user_sessions.insert({
            "user_id": user_id,
            "jwt_jti": jti,
            "device_name": parse_user_agent(request.headers.get("user-agent")).device,
            "device_type": parse_device_type(request.headers.get("user-agent")),
            "user_agent": request.headers.get("user-agent"),
            "ip": request.client.host,
            "location": await geoip_lookup(request.client.host),
        })
    else:
        # Check if revoked → reject
        if existing["revoked_at"]:
            return Response(status_code=401, content="Sesión revocada")
        # Update last active
        await db.user_sessions.update({"last_active_at": utcnow()}).eq("id", existing["id"])

    return await call_next(request)
```

---

## 4. Eventos Max-V-Sockets opcionales

Para que la página de seguridad reaccione en tiempo real cuando otra sesión
inicia o se revoca:

| `type` | Cuándo | `data` |
|---|---|---|
| `session_started` | Nueva sesión registrada | `UserSession` completo |
| `session_revoked` | Sesión revocada | `{ id, user_id }` |

El frontend ya tiene `realtimeEventsProvider` — solo falta agregar
`SessionEventKind` al `RealtimeGenericEvent` y listener en `userSessionsProvider`.

---

## 5. Checklist

### Frontend (este repo) ✅
- [x] Modelo `UserSession`, `UserProfile.twoFactorEnabled`
- [x] `SecurityService` con métodos toggle/send/verify/list/revoke
- [x] `TwoFactorDialog` reutilizable
- [x] `SecuritySettingsPage` con toggle 2FA + sesiones + historial
- [x] Login flow integra 2FA gate después de signIn
- [x] Entrada en profile page → "Seguridad y sesiones"
- [x] Ruta `/settings/security`

### Backend (`connek-ai`) ⏳
- [ ] Agregar columna `two_factor_enabled` a `client`
- [ ] Agregar columna `purpose` a `auth_codes` (o crear tabla)
- [ ] Crear tabla `user_sessions`
- [ ] Endpoint `POST /auth/2fa/toggle`
- [ ] Endpoint `POST /auth/2fa/send-code` (reusar generador staff)
- [ ] Endpoint `POST /auth/2fa/verify-code`
- [ ] Endpoint `GET /auth/sessions`
- [ ] Endpoint `DELETE /auth/sessions/{id}`
- [ ] Endpoint `POST /auth/sessions/revoke-others`
- [ ] Middleware de tracking de sesiones por JWT `jti`
- [ ] Denylist de JWTs revocados (Redis recomendado)
- [ ] Geo-IP lookup para `location` (opcional)
