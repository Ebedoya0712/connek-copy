import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Provider del servicio de auth. **Único punto del repo que conoce
/// Supabase Auth para token operations.**
///
/// `ApiClient` y `WebSocketClient` consumen este provider para
/// obtener tokens — no leen `Supabase.instance.client.auth` directo.
/// Eso permite mockear auth en tests y desacopla la capa de transporte
/// de un provider de identidad específico.
final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService();
});

/// Servicio de autenticación. Wrapper sobre Supabase Auth con la API
/// que la app necesita: leer token actual, refrescar si está por
/// expirar, sign out limpio.
///
/// El SDK de Supabase ya hace mucho del trabajo (persistencia en
/// secure storage, refresh automático). Este servicio expone solo lo
/// que necesitamos:
///   - `currentToken()` — token activo, refresca proactivo si va a
///     expirar en <60s.
///   - `signOut()` — termina la sesión.
class AuthService {
  /// Token de acceso actual. Refresca proactivo si expira en <60s.
  /// Devuelve `null` si no hay sesión.
  ///
  /// **Idempotente**: llamar varias veces seguidas no genera múltiples
  /// refresh requests; el SDK de Supabase serializa internamente.
  Future<String?> currentToken() async {
    var session = Supabase.instance.client.auth.currentSession;
    if (session == null) return null;

    final expiresAt = session.expiresAt;
    final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (expiresAt != null && expiresAt <= nowSeconds + 60) {
      try {
        final res = await Supabase.instance.client.auth.refreshSession();
        session = res.session;
      } catch (_) {
        // El token vigente sigue siendo el mejor que tenemos —
        // dejamos que la request use lo que hay y que el server
        // responda 401 si ya no sirve.
      }
    }
    return session?.accessToken;
  }

  /// Cierra la sesión activa. Limpia tokens y dispara
  /// `AuthChangeEvent.signedOut` que los providers escuchan para
  /// cortar realtime y redirigir.
  Future<void> signOut() async {
    await Supabase.instance.client.auth.signOut();
  }
}
