# `core/storage/`

Capa única de persistencia local. Separa por tipo de dato: lo sensible va a almacenamiento cifrado del OS; lo no sensible va a almacenamiento plano. **Las features no eligen tecnología.**

## Archivos

| Archivo | Responsabilidad |
|---|---|
| `secure_storage.dart` | Wrapper sobre `flutter_secure_storage`. Persiste datos sensibles cifrados por el OS (Keychain en iOS, Keystore + EncryptedSharedPreferences en Android). **Los tokens de Supabase NO pasan por acá**: Supabase los persiste con `flutter_secure_storage` por su cuenta. |
| `shared_prefs_storage.dart` | Wrapper sobre `SharedPreferences`. Idioma, tema, `onboardingCompleted`, flags de UI, última fecha de sync. Si filtrarse no daña al usuario, va acá. |
| `cache_storage.dart` | Cache local con TTL sobre Hive. Guarda respuestas que no cambian seguido (perfil, lista de servicios, settings) para que la app abra rápido sin red, y para mostrar algo en modo offline. Cada entrada lleva su tiempo de vencimiento. |
| `file_storage.dart` | Lectura y escritura en filesystem: imágenes descargadas, adjuntos del chat, exports temporales, archivos en cola para subir. Maneja limpieza de cache cuando el OS pide liberar espacio o cuando hay logout. |

## Reglas

- Las claves vienen de `core/constants/storage_keys.dart` — cero string literals.
- En logout: `auth_service.signOut()` limpia secure_storage (custom keys) y cache_storage por completo. SharedPreferences solo limpia keys efímeras (no el tema ni el idioma).
