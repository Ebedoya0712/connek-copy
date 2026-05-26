import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'env_bootstrap.dart';

/// Inicializa el cliente de Supabase con flujo PKCE.
///
/// Supabase se usa **exclusivamente para autenticación**; la base de
/// datos y los agentes IA viven en backends propios (`connek-ai`,
/// `connek-agents`). El SDK construye el cliente y restaura la
/// sesión persistida del secure storage; **no toca red en init**.
///
/// > **Nota legacy:** hoy esto se llama desde `appInitProvider`
/// > (post-Riverpod) por compatibilidad con el flow actual. El
/// > target del plan migración es moverlo a `main()` pre-Riverpod
/// > (más predecible: cuando algún listener intenta usar
/// > `Supabase.instance` durante init de otros bootstraps, ya está
/// > construido). Ese cambio se hace en un Pass futuro independiente
/// > para no acoplarlo con el split estructural.
class SupabaseBootstrap {
  static bool _initialized = false;

  static bool get initialized => _initialized;

  static Future<void> init() async {
    if (_initialized) return;

    final url = Env.supabaseUrl;
    final anonKey = Env.supabaseAnonKey;

    debugPrint('Initializing Supabase...');
    try {
      await Supabase.initialize(
        url: url,
        anonKey: anonKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
      _initialized = true;
      debugPrint('Supabase Initialized successfully.');
    } catch (e) {
      debugPrint('Supabase init failed (likely no session to recover): $e');
      try {
        await Supabase.initialize(
          url: url,
          anonKey: anonKey,
          authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
        );
        _initialized = true;
        debugPrint('Supabase Initialized (fallback, no session recovery).');
      } catch (e2) {
        debugPrint('CRITICAL: Supabase fallback init also failed: $e2');
        rethrow;
      }
    }
  }
}
