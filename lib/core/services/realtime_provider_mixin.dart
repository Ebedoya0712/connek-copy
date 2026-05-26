import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:connek_frontend/core/network/websocket_client.dart';

/// Singleton del cliente max-v-sockets compartido por todos los providers que
/// no usan Riverpod. Lazy-init para que se cree solo cuando se necesita.
MaxVSocketsClient? _sharedClient;
MaxVSocketsClient get sharedSocketsClient =>
    _sharedClient ??= MaxVSocketsClient();

/// Mixin que cualquier `ChangeNotifier` puede aplicar para recibir eventos
/// realtime del backend vía Max-V-Sockets sin tener que duplicar la lógica
/// de suscripción / cleanup.
///
/// Uso:
/// ```dart
/// class ProjectsProvider with ChangeNotifier, RealtimeProviderMixin {
///   ProjectsProvider() {
///     attachRealtime();
///   }
///
///   @override
///   bool wantsRealtimeEvent(String type) => type.startsWith('project_');
///
///   @override
///   void onRealtimeEvent(String type, Map<String, dynamic> data) {
///     switch (type) {
///       case 'project_created': /* update local state */ break;
///       case 'project_updated': /* update local state */ break;
///       case 'project_deleted': /* remove from list */ break;
///     }
///     notifyListeners();
///   }
/// }
/// ```
mixin RealtimeProviderMixin on ChangeNotifier {
  StreamSubscription<Map<String, dynamic>>? _rtSub;

  /// Override para indicar qué tipos de eventos le interesan a este provider.
  /// Default: nada — debe sobreescribirse.
  bool wantsRealtimeEvent(String type);

  /// Override para manejar el evento. `data` ya viene parseado como Map.
  void onRealtimeEvent(String type, Map<String, dynamic> data);

  /// Activa la suscripción al stream del cliente compartido. Llamar desde el
  /// constructor del provider.
  void attachRealtime() {
    _rtSub?.cancel();
    _rtSub = sharedSocketsClient.messageStream.listen(
      (msg) {
        final type = msg['type']?.toString();
        if (type == null || !wantsRealtimeEvent(type)) return;
        final data = msg['data'];
        final dataMap = data is Map<String, dynamic>
            ? data
            : (data is Map
                ? Map<String, dynamic>.from(data)
                : <String, dynamic>{});
        try {
          onRealtimeEvent(type, dataMap);
        } catch (e, st) {
          debugPrint('🎯 RealtimeProviderMixin error in onRealtimeEvent: $e');
          debugPrint('$st');
        }
      },
      onError: (e) {
        debugPrint('🎯 RealtimeProviderMixin stream error: $e');
      },
    );
  }

  void detachRealtime() {
    _rtSub?.cancel();
    _rtSub = null;
  }

  @override
  void dispose() {
    detachRealtime();
    super.dispose();
  }
}
