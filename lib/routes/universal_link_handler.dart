import 'package:flutter/foundation.dart';
import 'package:app_links/app_links.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Captura `https://connek.app/...` y `io.supabase.connek://...` cuando
/// el OS abre la app por un universal link.
///
/// Hoy solo procesa el caso OAuth (`io.supabase.connek://login/?code=...`)
/// intercambiando el code PKCE por tokens vía Supabase. En el futuro
/// puede extenderse para mapear universal links HTTPS a rutas internas
/// usando `routes/deep_link_resolver.dart` (mismo resolver que usan las
/// notificaciones, una sola fuente de verdad).
///
/// El SDK de Supabase no procesa automáticamente deeplinks con scheme
/// custom en algunas versiones; lo hacemos manual.
class UniversalLinkHandler {
  static Future<void> _handleOAuth(Uri uri) async {
    if (uri.scheme != 'io.supabase.connek') return;
    if (uri.host != 'login') return;

    final hasCode = uri.queryParameters.containsKey('code');
    final hasToken = uri.fragment.contains('access_token=');
    if (!hasCode && !hasToken) return;

    final preview = uri.toString();
    final shortPreview =
        preview.length > 80 ? '${preview.substring(0, 80)}...' : preview;
    debugPrint('🔗 OAuth deeplink received: $shortPreview');

    try {
      // getSessionFromUrl acepta la URL completa y detecta el formato
      // (PKCE o implicit).
      await Supabase.instance.client.auth.getSessionFromUrl(uri);
      debugPrint('🔗 OAuth session established successfully');
    } catch (e) {
      debugPrint('🔗 OAuth getSessionFromUrl error: $e');
    }
  }

  /// Setea el listener de universal links + procesa el initial link
  /// (cold-start). Llamar una vez desde `main()` después de los
  /// bootstraps de auth.
  static Future<void> start() async {
    if (kIsWeb) return;
    try {
      final appLinks = AppLinks();
      // Link que abrió la app (cold start)
      final initialLink = await appLinks.getInitialLink();
      if (initialLink != null) {
        await _handleOAuth(initialLink);
      }
      // Links que llegan mientras la app está corriendo
      appLinks.uriLinkStream.listen((uri) async {
        await _handleOAuth(uri);
      });
    } catch (e) {
      debugPrint('🔗 AppLinks init error (non-fatal): $e');
    }
  }
}
