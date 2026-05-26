import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'package:connek_frontend/firebase_options.dart';
import 'package:connek_frontend/core/push/local_notifications.dart';
import 'package:connek_frontend/core/push/callkit_service.dart';

/// Handler de mensajes FCM en background.
///
/// **Debe ser una función top-level con `@pragma('vm:entry-point')`**
/// — si la metés dentro de una clase, FCM no la invoca cuando la app
/// está cerrada (corre en un isolate aparte que no comparte el árbol
/// de Dart).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint('🔔 FCM background: title=${message.notification?.title} '
      'data=${message.data}');

  // Incoming-call pushes son data-only: el handler debe despertar CallKit
  // para que el usuario vea full-screen ring incluso con la app cerrada.
  if (message.data['type'] == 'incoming_call') {
    try {
      final callId = (message.data['call_id'] as String?)?.trim() ?? '';
      if (callId.isEmpty) return;
      final isVideo = message.data['is_video'] == 'true';
      await CallkitService.instance.showIncoming(
        callId: callId,
        callerName: (message.data['caller_name'] as String?) ?? 'Usuario',
        callerImage: (message.data['caller_image'] as String?)?.trim(),
        callerId: int.tryParse('${message.data['caller_id'] ?? ''}'),
        isVideo: isVideo,
        conversationId:
            int.tryParse('${message.data['conversation_id'] ?? ''}'),
      );
    } catch (e) {
      debugPrint('🔔 CallKit background show failed: $e');
    }
    return;
  }

  // Silent status-sync push: nunca user-visible. La app rehidrata el
  // estado actualizado desde Supabase la próxima vez que el listener
  // foreground (o resume) corra.
  if (message.data['type'] == 'notification_status_changed' ||
      message.data['silent'] == '1') {
    debugPrint('🔔 FCM background: silent status sync, no banner');
    return;
  }

  // Resto: si es data-only (sin bloque `notification`), debemos mostrar
  // la notificación local manualmente — Android no la muestra solo con
  // la app cerrada. iOS muestra automáticamente los pushes con
  // `notification` block, pero data-only requiere lo mismo.
  try {
    final notif = message.notification;
    final title = notif?.title
        ?? message.data['title']?.toString()
        ?? message.data['notification_title']?.toString();
    final body = notif?.body
        ?? message.data['body']?.toString()
        ?? message.data['notification_body']?.toString()
        ?? '';
    if (title == null || title.isEmpty) {
      debugPrint('🔔 FCM background: no title, skipping local show');
      return;
    }
    final category = message.data['category']?.toString();
    await NotificationService().initialize();
    await NotificationService().showNotification(
      id: message.hashCode,
      title: title,
      body: body,
      category: category,
      payload: jsonEncode(message.data),
    );
    debugPrint('🔔 FCM background: local notification shown');
  } catch (e) {
    debugPrint('🔔 FCM background show error: $e');
  }
}

/// Inicializa Firebase (iOS, Android y Web) y registra el handler
/// background de FCM.
///
/// FCM, Crashlytics, Analytics y Remote Config dependen de esto.
class FirebaseBootstrap {
  static Future<void> init() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      }
      debugPrint('🔥 Firebase initialized');
    } catch (e) {
      debugPrint('🔥 Firebase init error (non-fatal): $e');
    }
  }
}
