import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/routes/app_router.dart' show rootNavigatorKey;
import 'package:connek_frontend/core/push/callkit_service.dart';

/// Inicializa CallKit (full-screen incoming call UI) y configura los
/// listeners onAccepted / onRejected.
///
/// Los listeners ejecutan después de runApp (son lazy callbacks
/// disparados por eventos externos) — usan `rootNavigatorKey` para
/// navegar a `/call/:id` cuando el usuario acepta, y mandan un
/// hangup broadcast por Supabase Realtime cuando rechaza.
class CallKitBootstrap {
  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      await CallkitService.instance.init();

      // Accept → abrir la pantalla de llamada como receiver.
      CallkitService.instance.onAccepted.listen((accepted) {
        // El router state se obtiene síncronamente — no hay
        // BuildContext-across-async-gap concern.
        final ctx = rootNavigatorKey.currentContext;
        if (ctx == null || !ctx.mounted) return;
        final qs = <String, String>{
          'isCaller': 'false',
          'isVideo': accepted.isVideo.toString(),
          if (accepted.callerId != null)
            'receiverId': accepted.callerId!.toString(),
        };
        final uri = Uri(
          path: '/call/${accepted.callId}',
          queryParameters: qs,
        );
        GoRouter.of(ctx).push(uri.toString(), extra: {
          'name': accepted.callerName,
          'image': accepted.callerImage,
          'conversationId': accepted.conversationId,
        });
      });

      // Reject → mandar hangup broadcast en el canal de signaling de la
      // llamada para que el caller vea "rechazada" inmediatamente, en
      // vez de esperar el ring timeout.
      CallkitService.instance.onRejected.listen((r) {
        debugPrint('📞 CallKit rejected (${r.reason}) for ${r.callId}');
        try {
          final sb = Supabase.instance.client;
          final ch = sb.channel('call:${r.callId}');
          ch.subscribe((status, [error]) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              ch.sendBroadcastMessage(event: 'hangup', payload: {});
              Future.delayed(
                const Duration(milliseconds: 200),
                () => sb.removeChannel(ch),
              );
            }
          });
        } catch (e) {
          debugPrint('📞 CallKit reject → hangup broadcast failed: $e');
        }
      });
    } catch (e) {
      debugPrint('📞 CallKit init error (non-fatal): $e');
    }
  }
}
