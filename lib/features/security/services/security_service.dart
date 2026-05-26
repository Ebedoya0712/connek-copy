import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/network/api_client.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import '../models/user_session.dart';

/// Repositorio único para todas las operaciones de seguridad de la cuenta.
/// - 2FA (toggle, send code, verify code)
/// - Sesiones activas (listar, revocar, revocar todas las demás)
///
/// Todo va al backend (`/auth/*`). El cliente nunca toca la DB directo.
class SecurityService {
  final Ref ref;
  SecurityService(this.ref);

  ApiClient get _api => ref.read(apiClientProvider);

  // ── 2FA ────────────────────────────────────────────────────────────────────

  /// Activa o desactiva 2FA para la cuenta. Persiste en `client.two_factor_enabled`.
  Future<bool> setTwoFactorEnabled(bool enabled) async {
    try {
      final res = await _api.post('/auth/2fa/toggle', body: {'enabled': enabled});
      final ok = res?['success'] == true;
      if (ok) {
        // Refresca el profile para que la UI vea el nuevo estado
        await ref.read(profileProvider.notifier).refresh();
      }
      return ok;
    } catch (e) {
      debugPrint('setTwoFactorEnabled error: $e');
      return false;
    }
  }

  /// Pide un código de 6 dígitos al email del usuario.
  ///
  /// SOLO usa el backend — el backend reutiliza el generador del staff invite
  /// y envía un email con el código prominente. NO cae a Supabase OTP porque
  /// ese envía magic link en vez de código.
  Future<bool> sendTwoFactorCode() async {
    try {
      final res = await _api.post('/auth/2fa/send-code', body: {});
      if (res?['success'] == true) {
        debugPrint('🛡️ 2FA code sent via backend');
        return true;
      }
      debugPrint('🛡️ 2FA send-code backend error: ${res?['error']}');
      return false;
    } catch (e) {
      debugPrint('🛡️ 2FA send-code failed: $e');
      return false;
    }
  }

  /// Verifica un código 2FA de 6 dígitos contra el backend.
  Future<TwoFactorVerifyResult> verifyTwoFactorCode(String code) async {
    try {
      final res = await _api.post(
        '/auth/2fa/verify-code',
        body: {'code': code.trim()},
      );
      if (res?['success'] == true) {
        debugPrint('🛡️ 2FA code verified via backend');
        return TwoFactorVerifyResult.ok();
      }
      final err = res?['error']?.toString();
      return TwoFactorVerifyResult.error(err ?? 'Código incorrecto');
    } catch (e) {
      debugPrint('🛡️ 2FA verify-code failed: $e');
      return TwoFactorVerifyResult.error('Error de red. Intenta de nuevo.');
    }
  }

  // ── Sesiones ───────────────────────────────────────────────────────────────

  /// Construye una "sesión actual" local a partir de info del dispositivo.
  /// BULLETPROOF: nunca retorna null, nunca tira excepción — el usuario
  /// SIEMPRE verá su dispositivo actual en la lista.
  UserSession _buildCurrentLocalSession() {
    String deviceName = 'Este dispositivo';
    String deviceType = 'unknown';

    try {
      if (kIsWeb) {
        deviceName = 'Navegador web';
        deviceType = 'web';
      } else {
        try {
          if (Platform.isIOS) {
            deviceName = 'iPhone';
            deviceType = 'ios';
          } else if (Platform.isAndroid) {
            deviceName = 'Android';
            deviceType = 'android';
          } else if (Platform.isMacOS) {
            deviceName = 'Mac';
            deviceType = 'desktop';
          } else if (Platform.isWindows) {
            deviceName = 'Windows';
            deviceType = 'desktop';
          } else if (Platform.isLinux) {
            deviceName = 'Linux';
            deviceType = 'desktop';
          }
        } catch (_) {}
      }
    } catch (_) {}

    // ID estable para el fallback — no importa si supabase está caído
    String sessionId = 'local';
    DateTime created = DateTime.now();
    try {
      final supaSession = Supabase.instance.client.auth.currentSession;
      if (supaSession != null) {
        sessionId = supaSession.accessToken.hashCode.abs().toString();
        final expiresAt = supaSession.expiresAt;
        if (expiresAt != null) {
          created = DateTime.fromMillisecondsSinceEpoch(
            expiresAt * 1000 - const Duration(hours: 1).inMilliseconds,
          );
        }
      }
    } catch (_) {}

    return UserSession(
      id: 'local-$sessionId',
      deviceName: deviceName,
      deviceType: deviceType,
      userAgent: null,
      ip: null,
      location: null,
      createdAt: created,
      lastActiveAt: DateTime.now(),
      revokedAt: null,
      isCurrent: true,
    );
  }

  /// Lista las sesiones del usuario (activas e históricas).
  /// Garantiza que SIEMPRE aparezca al menos la sesión actual del dispositivo,
  /// incluso si el backend aún no trackea sesiones o devuelve vacío.
  Future<List<UserSession>> listSessions({bool activeOnly = false}) async {
    List<UserSession> fromBackend = const [];
    try {
      final res = await _api.get('/auth/sessions',
          queryParameters: activeOnly ? {'active': 'true'} : null);
      final raw = (res is Map && res['data'] != null) ? res['data'] : res;
      if (raw is List) {
        fromBackend = raw
            .whereType<Map>()
            .map((e) => UserSession.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (e) {
      debugPrint('listSessions error: $e');
    }

    // Si el backend YA devolvió una sesión marcada como actual, usamos eso.
    final hasCurrentFromBackend = fromBackend.any((s) => s.isCurrent);
    if (hasCurrentFromBackend) return fromBackend;

    // Si no, prependemos la sesión local sintetizada. Esto cubre el caso de:
    //   - Backend sin endpoint todavía
    //   - Tabla user_sessions vacía / migración no aplicada
    //   - JWT sin jti tracking funcionando
    final local = _buildCurrentLocalSession();
    return [local, ...fromBackend];
  }

  /// Revoca una sesión específica. La sesión receptora será expulsada.
  Future<bool> revokeSession(String sessionId) async {
    try {
      final res = await _api.delete('/auth/sessions/$sessionId');
      return res?['success'] == true;
    } catch (e) {
      debugPrint('revokeSession error: $e');
      return false;
    }
  }

  /// Revoca todas las sesiones excepto la actual.
  Future<bool> revokeAllOtherSessions() async {
    try {
      final res = await _api.post('/auth/sessions/revoke-others', body: {});
      return res?['success'] == true;
    } catch (e) {
      debugPrint('revokeAllOtherSessions error: $e');
      return false;
    }
  }
}

class TwoFactorVerifyResult {
  final bool success;
  final String? error;
  const TwoFactorVerifyResult._({required this.success, this.error});
  factory TwoFactorVerifyResult.ok() => const TwoFactorVerifyResult._(success: true);
  factory TwoFactorVerifyResult.error(String msg) =>
      TwoFactorVerifyResult._(success: false, error: msg);
}

// ─────────────────────────────────────────────────────────────────────────────
// Providers
// ─────────────────────────────────────────────────────────────────────────────

final securityServiceProvider = Provider<SecurityService>((ref) {
  return SecurityService(ref);
});

/// Lista de sesiones del usuario, refrescable.
final userSessionsProvider =
    FutureProvider.autoDispose<List<UserSession>>((ref) async {
  final svc = ref.read(securityServiceProvider);
  final list = await svc.listSessions();
  debugPrint(
      '🛡️ userSessionsProvider: ${list.length} sessions (${list.where((s) => s.isCurrent).length} current)');
  return list;
});
