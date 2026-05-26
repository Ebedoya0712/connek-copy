# Backend Spec — Posts + Chats real-time

> Esto es lo que el frontend espera del backend (`connek-ai`) para que los
> módulos **Social/Posts** y **Chat** funcionen 100% real-time vía
> Max-V-Sockets, sin que el cliente toque la base de datos directamente.

## Principio

- **El cliente NO toca la DB** (excepto Supabase Auth).
- Toda lectura/escritura va a endpoints HTTP del backend.
- El backend opera sobre Supabase con su Service Role Key.
- Cuando hay un cambio relevante, el backend hace **fanout push** vía
  Max-V-Sockets a los usuarios afectados.

---

## 1. Endpoints HTTP — Posts

| Método | Endpoint | Body / Query | Respuesta |
|---|---|---|---|
| `GET` | `/posts/feed` | `?limit=100` | `[Post]` — feed global ordenado por fecha desc, con `business` joinado |
| `GET` | `/posts` | `?business_id=42` | `[Post]` — posts de un business |
| `GET` | `/posts/{id}` | — | `Post` |
| `POST` | `/posts` | JSON: `caption`, `business_id`, `post_type`, `reference_id?` | `Post` creado |
| `POST` | `/posts` (multipart) | fields: `caption`, `business_id`, `post_type`; files: `image` y/o `video` | `Post` creado con URLs |
| `PATCH` | `/posts/{id}` | `caption?`, `post_type?`, `image_url?`, `video_url?` | `Post` |
| `DELETE` | `/posts/{id}` | — | `{ success: true }` |
| `POST` | `/posts/{id}/like` | — | `{ likes_count: N }` |
| `POST` | `/posts/{id}/comment` | `{ content }` | `Comment` |

### Esquema `Post`

```jsonc
{
  "id": 123,
  "caption": "Texto del post",
  "image_url": "https://...supabase.co/storage/v1/object/public/business/42/posts/x.jpg",
  "video_url": null,
  "business_id": 42,
  "user_id": "uuid-del-owner",
  "reference_id": null,
  "post_type": "post",          // post | servicio | evento | promocion | portfolio | trabajo
  "likes_count": 12,
  "comments_count": 3,
  "shares_count": 1,
  "created_at": "2026-04-11T15:30:00Z",
  "business": {                 // JOIN — opcional pero recomendado
    "id": 42,
    "name": "Bella Nails",
    "profile_image": "...",
    "validated": true
  }
}
```

### Schema SQL recomendado

```sql
ALTER TABLE posts ADD COLUMN IF NOT EXISTS post_type text DEFAULT 'post';
ALTER TABLE posts ADD COLUMN IF NOT EXISTS video_url text;
ALTER TABLE posts ADD COLUMN IF NOT EXISTS comments_count int DEFAULT 0;
ALTER TABLE posts ADD COLUMN IF NOT EXISTS shares_count int DEFAULT 0;
ALTER TABLE posts ADD CONSTRAINT IF NOT EXISTS posts_business_fk
  FOREIGN KEY (business_id) REFERENCES business(id) ON DELETE CASCADE;
```

### RLS

Habilitar RLS en `posts` y permitir solo al **service role** (que usa el
backend) hacer DML. Los clientes nunca tocan esta tabla directo.

```sql
ALTER TABLE posts ENABLE ROW LEVEL SECURITY;
-- Sin policies → solo service role puede leer/escribir
```

---

## 2. Endpoints HTTP — Chats

> El módulo de chats actualmente lee directo de Supabase. Migrar a backend
> es una segunda fase. Por ahora basta con:
>
> - Backend emite eventos `chat_*` por max-v-sockets cuando un mensaje se inserta
> - Frontend ya está suscrito y los procesa optimistamente

(documentación de endpoints chat se completa cuando se haga la migración)

---

## 3. Eventos Max-V-Sockets

El backend debe pushear estos mensajes JSON al usuario destinatario después
de que la operación se commit en la DB.

### Formato general

```json
{
  "type": "<event_type>",
  "data": { ...payload... }
}
```

### Eventos de Posts

| `type` | Cuándo | `data` debe incluir |
|---|---|---|
| `post_created` | Después de `INSERT` en posts | `Post` completo (con `business` joinado) |
| `post_updated` | Después de `UPDATE` en posts | `Post` completo |
| `post_deleted` | Después de `DELETE` en posts | `{ id, business_id }` |
| `post_liked` | Después de like (incrementar contador) | `{ id, business_id, likes_count }` |
| `post_commented` | Después de insertar comentario | `{ id, business_id, comments_count }` |

**Fanout**: estos eventos deben enviarse a:
- El owner del business (`user_id` del business dueño del post)
- Posiblemente broadcast al canal del feed global (depende de implementación)

### Eventos de Chats

| `type` | Cuándo | `data` debe incluir |
|---|---|---|
| `chat_message` | Mensaje nuevo insertado | `{ id, conversation_id, content, content_type, sender, receiver, sender_client, created_at, status }` |
| `chat_message_read` | Mensaje marcado como leído | `{ message_id, conversation_id, reader_id }` |
| `chat_message_deleted` | Mensaje borrado | `{ id, conversation_id }` |
| `chat_typing` | Usuario escribiendo | `{ conversation_id, user_id, is_typing: bool }` |
| `chat_presence` | Usuario online/offline | `{ user_id, online: bool, last_seen }` |

**Fanout**: enviar al receptor del mensaje (otro participante de la conversación).

---

## 4. Implementación sugerida (Python / FastAPI)

```python
# app/services/realtime.py
from app.max_v_sockets import broadcast_to_user

async def push_post_event(event_type: str, post: dict):
    """Push a post event to the post's owner."""
    business = await get_business(post["business_id"])
    owner_user_id = business["owner_user"]
    await broadcast_to_user(owner_user_id, {
        "type": event_type,
        "data": {**post, "business": business},
    })

# app/routes/posts.py
@router.post("/posts")
async def create_post(payload: PostCreate, user=Depends(require_auth)):
    new_post = await db.posts.insert(payload.dict())
    await push_post_event("post_created", new_post)  # ← fanout
    return new_post
```

---

## 5. Checklist de implementación

- [ ] Crear endpoints `/posts/*` en el backend Python
- [ ] Habilitar RLS en `posts` (solo service role)
- [ ] Agregar columnas faltantes en `posts` (`post_type`, `video_url`, etc.)
- [ ] Implementar upload multipart al bucket `business`
- [ ] Implementar `push_post_event` y llamarlo después de cada mutación
- [ ] Implementar `chat_*` events y llamar `broadcast_to_user` al insertar mensaje
- [ ] (Opcional) Migrar fetching de chats a endpoints HTTP del backend
