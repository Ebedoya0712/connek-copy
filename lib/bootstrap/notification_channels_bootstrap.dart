import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'package:connek_frontend/core/push/local_notifications.dart';

/// Inicializa el stack de notificaciones locales (canales Android,
/// permisos iOS) y registra los tap handlers de FCM.
///
/// Por convención de bootstrap, el callback que se ejecuta cuando el
/// usuario toca una push notification se inyecta desde fuera (porque
/// depende del `rootNavigatorKey` del router, que vive en
/// `core/router/`). El bootstrap solo hace el wiring del listener.
///
/// **Cold-start case:** el método `getInitialMessage()` devuelve la
/// push que abrió la app desde estado terminado. El payload no se
/// puede consumir ahora (el router todavía no existe), así que se
/// stashea vía `onColdStartTap` para que `app.dart` lo replay después
/// del primer frame.
class NotificationChannelsBootstrap {
  static Future<void> init({
    required void Function(Map<String, dynamic> payload) onColdStartTap,
    required void Function(Map<String, dynamic> payload) onTapInBackground,
  }) async {
    if (kIsWeb) return;
    try {
      await NotificationService().initialize();

      // Tap en push que lanzó la app desde terminated state.
      // Diferimos el routing porque el router no está listo aún.
      final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        debugPrint(
          '🔔 App opened from notification: '
          '${initialMessage.notification?.title}',
        );
        onColdStartTap(Map<String, dynamic>.from(initialMessage.data));
      }

      // Tap en push mientras la app estaba en background.
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint('🔔 Notification tapped: ${message.notification?.title}');
        onTapInBackground(Map<String, dynamic>.from(message.data));
      });
    } catch (e) {
      debugPrint('🔔 Notification init error (non-fatal): $e');
    }
  }
}
