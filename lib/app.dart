import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/bootstrap/env_bootstrap.dart';
import 'package:connek_frontend/bootstrap/supabase_bootstrap.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/auth/providers/auth_provider.dart';
import 'package:connek_frontend/core/theme/theme_provider.dart';
import 'package:connek_frontend/routes/app_router.dart';
import 'package:connek_frontend/core/network/websocket_client.dart';
import 'package:connek_frontend/core/push/push_service.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/premium_loader.dart';
import 'package:connek_frontend/features/call/presentation/pages/incoming_call_overlay.dart';
import 'package:connek_frontend/features/call/presentation/providers/active_call_provider.dart';
import 'package:connek_frontend/features/call/presentation/widgets/mini_call_bar.dart';
import 'package:connek_frontend/features/chat/presentation/providers/chat_provider.dart';
import 'package:connek_frontend/features/notifications/presentation/providers/notification_provider.dart';
import 'package:connek_frontend/routes/deep_link_resolver.dart';
import 'package:connek_frontend/features/booking/providers/booking_provider.dart';
import 'package:connek_frontend/core/ui/componentes/feedback/toasts.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ═══════════════════════════════════════════════════════════════════
// Push deep-link replay (pre-router stash)
// ═══════════════════════════════════════════════════════════════════
//
// Los pushes pueden llegar antes de que el GoRouter esté listo
// (cold-start desde una notificación). El payload se stashea acá y
// `consumePendingNotificationDeeplink` lo consume después del primer
// frame, idempotente.

/// Payload de un push tap que ocurrió antes de que el router estuviera
/// listo (ej. la app fue lanzada desde estado terminado tocando una
/// noti). Se consume una sola vez por el callback de router-ready.
Map<String, dynamic>? _pendingDeeplinkPayload;

/// Stashea un payload para que `consumePendingNotificationDeeplink` lo
/// procese cuando el primer frame esté listo. Llamado desde
/// `notification_channels_bootstrap.dart` cuando `getInitialMessage()`
/// devuelve algo.
void stashPendingNotificationDeeplink(Map<String, dynamic> payload) {
  _pendingDeeplinkPayload = payload;
}

/// Rutea un FCM tap vía `DeepLinkResolver` usando la global
/// navigator key. Si el router no está listo (no hay context), stashea
/// el payload para que se replay en el primer frame.
void routePushTap(Map<String, dynamic> payload) {
  final ctx = rootNavigatorKey.currentContext;
  if (ctx == null) {
    _pendingDeeplinkPayload = payload;
    return;
  }
  final route = DeepLinkResolver.routeForPayload(payload);
  if (route != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = rootNavigatorKey.currentContext;
      // go(), no push(): un push tap debe LLEVAR al usuario al
      // destino, no apilarlo encima de lo que estaba pasando — push()
      // en iOS suele renderizar pantalla blanca porque el shell no
      // está inicializado para esa ruta.
      if (c != null) c.go(route);
    });
  }
}

/// Llamado una vez desde el root widget después del primer frame, para
/// que cualquier deep-link capturado pre-router se procese.
void consumePendingNotificationDeeplink() {
  final payload = _pendingDeeplinkPayload;
  if (payload == null) return;
  _pendingDeeplinkPayload = null;
  final ctx = rootNavigatorKey.currentContext;
  if (ctx == null) return;
  final route = DeepLinkResolver.routeForPayload(payload);
  if (route != null) ctx.go(route);
}

// ═══════════════════════════════════════════════════════════════════
// appInitProvider — Fase 2 (post-Riverpod, recoverable)
// ═══════════════════════════════════════════════════════════════════

/// Inicializaciones que dependen de providers o que pueden fallar
/// contra el backend y queremos poder reintentar.
///
/// - Habilita fetch dinámico de Google Fonts (solo lo usa el editor de
///   facturas para fuentes elegidas por el usuario; el resto de la app va
///   con `GoogleSansFlex` bundled en `assets/fonts/`).
/// - Carga `.env` (vía `EnvBootstrap`) y construye `Env.x`.
/// - `Supabase.initialize` (PKCE) — ver nota en `supabase_bootstrap.dart`.
final appInitProvider = FutureProvider<void>((ref) async {
  // ignore: deprecated_member_use
  GoogleFonts.config.allowRuntimeFetching = true;

  await EnvBootstrap.init();
  await SupabaseBootstrap.init();
});

// ═══════════════════════════════════════════════════════════════════
// MyApp — wrapper que espera appInitProvider
// ═══════════════════════════════════════════════════════════════════

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initAsync = ref.watch(appInitProvider);

    return initAsync.when(
      loading: () => MaterialApp(
        debugShowCheckedModeBanner: false,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => const PremiumLoadingScreen(),
        ),
      ),
      error: (e, stack) {
        debugPrint('CRITICAL ERROR: Failed to init Supabase. \n$e');
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => ConnectionErrorScreen(
              error: e.toString(),
              onRetry: () => ref.invalidate(appInitProvider),
            ),
          ),
        );
      },
      data: (_) => const ConnekApp(),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ConnekApp — el árbol de widgets real, después de init
// ═══════════════════════════════════════════════════════════════════

class ConnekApp extends ConsumerStatefulWidget {
  const ConnekApp({super.key});

  @override
  ConsumerState<ConnekApp> createState() => _ConnekAppState();
}

class _ConnekAppState extends ConsumerState<ConnekApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // En foreground después de background, el WebSocket puede estar
    // muerto (Doze, network drop). Force reconnect inmediato así el
    // usuario ve datos frescos sin esperar 30s al próximo heartbeat.
    if (state == AppLifecycleState.resumed) {
      try {
        ref.read(maxVSocketsProvider).forceReconnect();
      } catch (e) {
        debugPrint('🔁 forceReconnect on resume failed: $e');
      }
      // Algunos OEMs Android (Xiaomi/MIUI, OPPO/ColorOS, Honor) sueltan
      // FLAG_KEEP_SCREEN_ON al pausar la activity y no lo restauran al
      // resume — la pantalla se duerme mid-call si el usuario
      // brevemente cambió de app. Re-acquire el wakelock si la llamada
      // sigue viva.
      try {
        // ignore: unawaited_futures
        ref.read(activeCallProvider.notifier).ensureWakelockForActiveCall();
      } catch (e) {
        debugPrint('🔁 ensureWakelockForActiveCall on resume failed: $e');
      }
      // El canal Realtime que alimenta el chat inbox puede caer
      // silenciosamente en background. Cualquier chat push que llegó
      // está visible en la bandeja pero el inbox queda congelado.
      // Invalidar fuerza fresh /messages/contacts + re-subscribe.
      try {
        ref.invalidate(chatProvider);
      } catch (e) {
        debugPrint('🔁 chatProvider invalidate on resume failed: $e');
      }
      try {
        ref.invalidate(bookingListProvider('business'));
        ref.invalidate(bookingListProvider('client'));
      } catch (e) {
        debugPrint('🔁 bookingListProvider invalidate on resume failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Eagerly init accountsProvider para que los datos estén listos
    // antes de abrir el profile bottom sheet.
    ref.watch(accountsProvider);

    // Auth state listener — handles navigation on auth events.
    ref.listen(authStateProvider, (previous, next) {
      final event = next.value?.event;
      final session = next.value?.session;

      // Sentry user context: cada error que se capture desde ahora
      // sabe que usuario lo disparo. Solo el id (no email/PII).
      // Sin esto, en Sentry todos los issues aparecen como "anonymous".
      final user = session?.user;
      if (event == AuthChangeEvent.signedIn ||
          event == AuthChangeEvent.initialSession ||
          event == AuthChangeEvent.tokenRefreshed) {
        if (user != null) {
          // ignore: discarded_futures
          Sentry.configureScope((scope) {
            scope.setUser(SentryUser(id: user.id));
            // No mandamos email aunque lo tenemos — sendDefaultPii=false
            // en sentry_bootstrap.dart hace que el id basta para
            // correlacionar issues por usuario sin exponer PII.
          });
        }
      } else if (event == AuthChangeEvent.signedOut) {
        // ignore: discarded_futures
        Sentry.configureScope((scope) => scope.setUser(null));
      }

      if (event == AuthChangeEvent.passwordRecovery) {
        debugPrint('🎯 Auth State: Password Recovery Event Detected');
        ref.read(routerProvider).go('/reset-password');
      } else if (event == AuthChangeEvent.signedOut) {
        debugPrint('🔐 Auth State: Signed Out — redirecting to /login');
        ConnekLiveService().stop();
        ref.read(routerProvider).go('/login');
      } else if (event == AuthChangeEvent.signedIn ||
          event == AuthChangeEvent.initialSession ||
          event == AuthChangeEvent.tokenRefreshed) {
        // Replay any push deep-link captured antes de auth ready.
        // Cold-start: tap booking notification while not logged in
        // redirige por /login; sin este drain se pierde el target.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          consumePendingNotificationDeeplink();
          // ignore: discarded_futures
          ConnekLiveService.consumePendingApnsTap();
        });
      }
    });

    // Drain any push tap pre-router. Dos canales stashean payloads:
    //   - FCM (Android + iOS via Firebase) → `_pendingDeeplinkPayload`
    //   - APNs Direct (iOS native) → ConnekLiveService stash
    WidgetsBinding.instance.addPostFrameCallback((_) {
      consumePendingNotificationDeeplink();
      // ignore: discarded_futures
      ConnekLiveService.consumePendingApnsTap();
    });

    // ConnekLiveService: real-time push pipeline. Inicia cuando hay
    // client_id; se detiene en logout.
    ref.listen(clientIdProvider, (previous, next) {
      if (next != null && previous != next) {
        final maxV = ref.read(maxVSocketsProvider);
        ConnekLiveService().start(clientId: next, maxVClient: maxV);
      }
    });

    ConnekLiveService.onBookingPushReceived = () {
      ref.invalidate(bookingListProvider('business'));
      ref.invalidate(bookingListProvider('client'));
    };

    ConnekLiveService.onChatPushReceived = () {
      ref.invalidate(chatProvider);
    };

    ConnekLiveService.onNotificationStatusChanged = (id, status) {
      ref.read(notificationProvider.notifier).applyStatusFromPush(id, status);
    };

    ConnekLiveService.onNotificationPushReceived = (id) {
      ref.read(notificationProvider.notifier).ingestPushedNotification(id);
    };

    final themeMode = ref.watch(themeProvider);
    final router = ref.watch(routerProvider);

    // Adaptar iconos del status bar al tema.
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    final isDark = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            platformBrightness == Brightness.dark);
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor:
          isDark ? CkBnk.bnk1 : CkColors.neutral0,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    ));

    return ShadApp.router(
      title: 'Connek',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.shadThemeLight,
      darkTheme: AppTheme.shadThemeDark,
      themeMode: themeMode,
      materialThemeBuilder: (context, theme) {
        return theme.brightness == Brightness.dark
            ? AppTheme.darkTheme
            : AppTheme.lightTheme;
      },
      routerConfig: router,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en', ''), Locale('es', '')],
      builder: (context, child) => GestureDetector(
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        behavior: HitTestBehavior.translucent,
        child: _KeyboardDismissWrapper(
          child: ScaffoldMessenger(
            child: IncomingCallOverlay(
              child: AppToastOverlay(
                child: Stack(
                  children: [
                    child!,
                    const MiniCallBar(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// _KeyboardDismissWrapper
// ═══════════════════════════════════════════════════════════════════

/// Intercepta Enter/Done globalmente y dismisa el teclado en text
/// fields single-line (`maxLines == 1`). Multilínea mantiene su
/// comportamiento (Enter agrega newline).
class _KeyboardDismissWrapper extends StatelessWidget {
  final Widget child;
  const _KeyboardDismissWrapper({required this.child});

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final key = event.logicalKey;
        if (key != LogicalKeyboardKey.enter &&
            key != LogicalKeyboardKey.numpadEnter) {
          return KeyEventResult.ignored;
        }
        final focused = FocusManager.instance.primaryFocus;
        if (focused == null) return KeyEventResult.ignored;
        final ctx = focused.context;
        if (ctx == null) return KeyEventResult.ignored;
        final editable = ctx.findAncestorWidgetOfExactType<EditableText>();
        if (editable != null && (editable.maxLines ?? 1) == 1) {
          focused.unfocus();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ConnectionErrorScreen
// ═══════════════════════════════════════════════════════════════════

class ConnectionErrorScreen extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;

  const ConnectionErrorScreen({
    super.key,
    required this.error,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CkColors.neutral0,
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(HugeIcons.strokeRoundedCloud,
                size: 60, color: CkColors.error500),
            const SizedBox(height: 16),
            const Text(
              'Connection Failed',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Could not fetch configuration from server. Please check '
              'your internet connection or try again later.',
              textAlign: TextAlign.center,
              style: TextStyle(color: CkColors.neutral500),
            ),
            const SizedBox(height: 24),
            Text(
              error,
              textAlign: TextAlign.center,
              style: const TextStyle(color: CkColors.error500, fontSize: 12),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(),
              child: const Text('Retry Connection'),
            ),
          ],
        ),
      ),
    );
  }
}
