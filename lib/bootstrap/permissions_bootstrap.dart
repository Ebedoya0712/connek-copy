import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// Pide a Android exemption del Doze (battery optimization) para que
/// el WebSocket de Supabase Realtime sobreviva con la app en background.
///
/// La dialog box solo aparece la primera vez. iOS gestiona background
/// con su propio sistema (no-op). No fatal si falla.
class PermissionsBootstrap {
  static Future<void> init() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android) return;

    try {
      final status = await Permission.ignoreBatteryOptimizations.status;
      if (!status.isGranted) {
        await Permission.ignoreBatteryOptimizations.request();
      }
    } catch (e) {
      debugPrint('🔋 Battery optimization request failed (non-fatal): $e');
    }
  }
}
