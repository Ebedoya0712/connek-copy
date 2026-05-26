import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connek_frontend/app.dart';
import 'package:connek_frontend/bootstrap/callkit_bootstrap.dart';
import 'package:connek_frontend/bootstrap/firebase_bootstrap.dart';
import 'package:connek_frontend/bootstrap/locale_bootstrap.dart';
import 'package:connek_frontend/bootstrap/notification_channels_bootstrap.dart';
import 'package:connek_frontend/routes/universal_link_handler.dart';
import 'package:connek_frontend/bootstrap/permissions_bootstrap.dart';
import 'package:connek_frontend/core/theme/theme_provider.dart';

/// Entry point imperativo. Es lo primero que corre cuando el OS lanza
/// el proceso. Hace código secuencial con `await`: ejecuta los
/// bootstraps en orden, setea los handlers globales, y al final llama
/// `runApp(ProviderScope(...))`. No hay árbol de widgets todavía —
/// está armando el entorno para que pueda existir uno.
///
/// El árbol de widgets vive en `app.dart` (`MyApp`/`ConnekApp`).
///
/// Detalles del orden y de cada bootstrap en
/// `lib/bootstrap/README.md` y `lib/README.md`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Locales (paralelo) — sin esto DateFormat con locale fr/ru/en tira
  // 'Locale data has not been initialized' en runtime.
  await LocaleBootstrap.init();

  // URL strategy: cambia /#/foo a /foo en web. Importa para sharing,
  // SEO, y deep links nativos.
  usePathUrlStrategy();

  _setupErrorHandlers();

  // Permisos Android (battery optimization). No-op en iOS/web.
  await PermissionsBootstrap.init();

  // Firebase + FCM background handler.
  await FirebaseBootstrap.init();

  // Notificaciones: canales Android, permisos iOS, tap handlers.
  // Los callbacks se inyectan desde acá para no acoplar el bootstrap
  // al router.
  await NotificationChannelsBootstrap.init(
    onColdStartTap: stashPendingNotificationDeeplink,
    onTapInBackground: routePushTap,
  );

  // OAuth deep links (`io.supabase.connek://login/?code=...`).
  // Temporalmente en `bootstrap/`; se moverá a `routes/` en Pass 4b.
  await UniversalLinkHandler.start();

  // CallKit (iOS full-screen incoming call) + listeners
  // onAccepted/onRejected.
  await CallKitBootstrap.init();

  // Tema persistido (sync read de SharedPreferences) — evita flicker
  // en el primer frame.
  final prefs = await SharedPreferences.getInstance();
  final initialTheme = ThemePersistence.decode(
    prefs.getString(ThemePersistence.prefsKey),
  );

  runApp(
    ProviderScope(
      overrides: [
        themeProvider.overrideWith(
          () => ThemeNotifier(initialTheme: initialTheme),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

/// Error handlers globales para evitar pantalla roja cuando un widget
/// falla y para reportar errors de framework. Se setean acá (no en
/// un bootstrap) porque son síncronos y deben quedar listos antes de
/// cualquier otra inicialización.
void _setupErrorHandlers() {
  // Error widget builder: no mostrar texto rojo grande en pantalla
  // cuando un widget hijo falla. Solo loguear a debug console. La UI
  // sigue usable.
  ErrorWidget.builder = (FlutterErrorDetails details) {
    final msg = details.exceptionAsString();
    debugPrint('⚠️ Widget build error (hidden from UI): $msg');
    return const SizedBox.shrink();
  };

  // Capturar errores de framework. Reportar al log pero NO a la UI.
  FlutterError.onError = (FlutterErrorDetails details) {
    final msg = details.exceptionAsString();
    debugPrint('⚠️ Flutter framework error: $msg');
    FlutterError.presentError(details);
  };
}
