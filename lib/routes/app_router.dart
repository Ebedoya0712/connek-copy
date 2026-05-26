import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/routes/route_guards.dart';
import 'package:connek_frontend/routes/route_paths.dart';

// ── Global navigator keys ────────────────────────────────────────────
//
// `rootNavigatorKey` se usa para rutas full-screen (call, booking
// details, deep link landing pages) que deben renderizarse FUERA del
// `ShellRoute`. Lo consumen también `lib/core/push/push_service.dart`,
// `lib/core/push/local_notifications.dart`, `lib/app.dart` (replay de
// deeplinks pre-router), y varias pantallas de call.
final GlobalKey<NavigatorState> rootNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'root');

final GlobalKey<NavigatorState> _shellNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'shell');

// ── UI state providers used by the shell ────────────────────────────
//
// `isInnerModalOpenProvider` — `true` cuando hay un modal/popup abierto
// dentro del shell. `AppLayout` lo lee para esconder el bottom nav.
// Lo escribe `ShellModalObserver` (definido en `routes/route_observers.dart`).
final isInnerModalOpenProvider = StateProvider<bool>((ref) => false);

/// Trigger para abrir el quick-actions sheet desde el header.
/// Incrementar el valor para disparar.
final quickActionsTriggerProvider = StateProvider<int>((ref) => 0);

/// Toggle para colapsar/expandir el sub-app-bar (pill menu) bajo el
/// header. Tap del burger lo flippea.
final subAppBarCollapsedProvider = StateProvider<bool>((ref) => false);

// ── Router provider ─────────────────────────────────────────────────

/// Provider del `GoRouter` global. **No watcheamos providers acá** para
/// evitar recrear GoRouter en cada cambio — los providers se leen
/// dentro del `redirect` callback (que se re-ejecuta en cada
/// navegación).
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    // Refresh listener para auth changes. **Drop tokenRefreshed** acá
    // porque dispara cada hora durante una sesión sana y race con el
    // session swap interno del SDK, dejando `currentSession==null` por
    // un tick. Ese tick bouncea logged-in users a /login (bug "queda
    // en guest"). El redirect ya re-corre en cada navegación — no
    // hace falta también re-correr en JWT rotation.
    refreshListenable: GoRouterRefreshStream(
      Supabase.instance.client.auth.onAuthStateChange.where((s) {
        final e = s.event;
        return e == AuthChangeEvent.initialSession ||
            e == AuthChangeEvent.signedIn ||
            e == AuthChangeEvent.signedOut ||
            e == AuthChangeEvent.userUpdated ||
            e == AuthChangeEvent.passwordRecovery;
      }),
    ),
    // Redirect logic vive en `routes/route_guards.dart`. Función pura.
    redirect: (context, state) => routeGuard(context, state, ref),
    // Declaraciones de rutas viven en `routes/route_paths.dart`,
    // agrupadas por dominio.
    routes: RoutePaths.all(
      rootNavigatorKey: rootNavigatorKey,
      shellNavigatorKey: _shellNavigatorKey,
      ref: ref,
      innerModalOpenProvider: isInnerModalOpenProvider,
    ),
  );
});

// ── GoRouter refresh helper ─────────────────────────────────────────

/// `Listenable` que emite cuando el `Stream` argumentado emite un
/// evento. `GoRouter.refreshListenable` lo usa para re-evaluar el
/// redirect cuando cambia la auth.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen(
          (dynamic _) => notifyListeners(),
        );
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
