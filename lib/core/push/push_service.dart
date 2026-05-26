import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/push/local_notifications.dart';
import 'package:connek_frontend/core/network/websocket_client.dart';
import '../config/api_config.dart';
import 'package:connek_frontend/routes/app_router.dart' show rootNavigatorKey;
import '../../core/push/callkit_service.dart';
import 'package:connek_frontend/routes/deep_link_resolver.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ConnekLiveService — push notifications para iOS, Android y Web
//
// CANALES DE ENTREGA:
//   1. FCM (Firebase Cloud Messaging) — push real para iOS, Android y Web
//      Funciona con app cerrada, en background y en foreground.
//
//   2. Supabase Realtime — tabla `notifications` en tiempo real (foreground only)
//      Respaldo cuando FCM no llega o no está configurado.
//
//   3. Max-V Sockets — eventos OPS (tareas, asistencia) via WebSocket.
//
//   4. Catch-up — al volver de background, busca notificaciones perdidas.
// ─────────────────────────────────────────────────────────────────────────────

class ConnekLiveService {
  static final ConnekLiveService _i = ConnekLiveService._();
  factory ConnekLiveService() => _i;

  /// Set from a Riverpod listener in main.dart to invalidate booking providers
  /// when an FCM push with category 'booking' or 'lead' (with booking_id) arrives.
  static VoidCallback? onBookingPushReceived;

  /// Set from a Riverpod listener in main.dart to invalidate the chat list
  /// provider when an FCM push with category 'chat' or 'message' arrives.
  /// Without this, an inbox open in another tab (or behind the chat page)
  /// drifts out of sync because the Supabase Realtime channel can lag,
  /// disconnect under Doze, or simply not be subscribed when the chat
  /// provider isn't being watched. The push is then the only signal we have
  /// that a new message exists — invalidating the provider forces a fresh
  /// /messages/contacts fetch and re-establishes the realtime subscription.
  static VoidCallback? onChatPushReceived;

  /// Wired from main.dart so a silent `notification_status_changed` push can
  /// reach into the notification provider and reconcile the row. The push
  /// itself only carries (id, status); the provider re-fetches the row to
  /// get the canonical state.
  static void Function(int notificationId, String status)?
      onNotificationStatusChanged;

  /// Wired from main.dart so any FCM push that creates a new notification
  /// row can pull it into the in-app list immediately, without waiting for
  /// the Supabase Realtime INSERT event (which can lag, drop, or never fire
  /// if the socket is disconnected). The provider fetches the row by id and
  /// inserts/upserts it in local state.
  static void Function(int notificationId)? onNotificationPushReceived;

  int? _clientId;
  bool _running = false;
  StreamSubscription? _supabaseSub;
  StreamSubscription? _maxvSub;
  int _lastSeenNotifId = 0;
  bool _fcmListenerSetUp = false;
  bool _tokenRegistered = false;
  String? _currentFcmToken;

  // ── Native APNs (no-Firebase path, iOS only) ──────────────────────────────
  // The Swift AppDelegate exposes the raw APNs device token over a
  // MethodChannel. We register that token to /notifications/register-device
  // with platform="ios_apns" so the backend can hit api.push.apple.com
  // directly without going through FCM. Lives next to the FCM path so we
  // can A/B them; both run in parallel until APNs Direct is proven solid.
  static const _apnsChannel = MethodChannel('com.connek/apns');
  bool _apnsHandlerSetUp = false;
  bool _apnsRegistered = false;
  String? _currentApnsTokenNative;

  // ── VoIP / PushKit (iOS only) ─────────────────────────────────────────────
  // Separate from the APNs Direct token. Apple delivers VoIP-typed pushes
  // (the kind that ring CallKit while the app is killed) only on a token
  // registered via PKPushRegistry — these tokens go to a different APNs
  // endpoint with header `apns-push-type: voip`. The backend keys off
  // platform="ios_voip" to know which path to use.
  static const _voipChannel = MethodChannel('com.connek/voip');
  bool _voipHandlerSetUp = false;
  bool _voipRegistered = false;
  String? _currentVoipToken;

  /// Cold-start APNs tap payload that arrived before GoRouter had a context.
  /// `consumePendingApnsTap()` drains it from the post-frame callback in
  /// main.dart so the deep-link survives the launch race.
  static Map<String, dynamic>? _pendingApnsTapPayload;

  /// Signature of the last APNs tap that was actually routed. Used to
  /// dedupe when the AppDelegate delivers the same tap twice — once via
  /// the live invokeMethod and once via the cold-start drain. Without
  /// this, GoRouter receives two go() calls for the same route, which is
  /// usually a no-op but can blink the page rebuild on slow devices.
  static String? _lastRoutedTapSignature;

  /// Drain a pending APNs tap payload (set during cold-start) into the
  /// notification router. No-op if nothing was stashed or the navigator
  /// context still isn't ready.
  ///
  /// Drains BOTH stashes in order:
  ///   1. The native AppDelegate stash (`pendingTapPayload`), which the
  ///      Swift side fills in `userNotificationCenter:didReceive:` even
  ///      before the user has logged in.
  ///   2. The Dart-side stash (`_pendingApnsTapPayload`), filled when
  ///      `_routeApnsTap` ran but `rootNavigatorKey.currentContext` was
  ///      null at that exact moment.
  ///
  /// Without (1), an iOS user who taps a booking banner from a killed
  /// state lands on the home tab because the only path that drained the
  /// native stash used to be `_setupApnsNativeChannel`, which doesn't run
  /// until `start(clientId)` is called — i.e. after auth resolves.
  static Future<void> consumePendingApnsTap() async {
    final ctx0 = rootNavigatorKey.currentContext;
    if (ctx0 == null) return;

    // 1) Native stash — pull synchronously from Swift even if start() hasn't
    //    run yet. We don't need a clientId to drain a tap that's already
    //    been recorded. Fail soft on any platform-channel error (Android
    //    or web won't have this channel registered).
    if (!kIsWeb && Platform.isIOS) {
      try {
        final pending = await _apnsChannel
            .invokeMethod<Map<dynamic, dynamic>>('consumePendingTap');
        if (pending != null) {
          final payload = <String, dynamic>{};
          pending.forEach((k, v) {
            if (k is String) payload[k] = v;
          });
          if (payload.isNotEmpty) {
            final sig = _signatureFor(payload);
            if (sig == null || sig != _lastRoutedTapSignature) {
              _lastRoutedTapSignature = sig;
              final c = rootNavigatorKey.currentContext;
              if (c != null) {
                DeepLinkResolver.openFromPayload(c, payload);
              } else {
                _pendingApnsTapPayload = payload;
              }
            }
          }
        }
      } catch (_) {
        // No-op on platforms / states without the channel.
      }
    }

    // 2) Dart-side stash from a previous `_routeApnsTap` call that lost
    //    the navigator context race.
    final payload = _pendingApnsTapPayload;
    if (payload == null) return;
    _pendingApnsTapPayload = null;
    final sig = _signatureFor(payload);
    if (sig != null && sig == _lastRoutedTapSignature) return;
    _lastRoutedTapSignature = sig;
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) return;
    DeepLinkResolver.openFromPayload(ctx, payload);
  }

  /// Stable string fingerprint of an APNs payload (category + the resource
  /// id under it). Different enough taps still produce different sigs;
  /// the same tap delivered through live + drain produces the same sig.
  static String? _signatureFor(Map<String, dynamic> payload) {
    final cat = payload['category']?.toString() ?? '';
    final id = (payload['booking_id']
            ?? payload['conversation_id']
            ?? payload['call_id']
            ?? payload['invoice_id']
            ?? payload['lead_id']
            ?? payload['notification_id'])
        ?.toString();
    if (cat.isEmpty && (id == null || id.isEmpty)) return null;
    return '$cat#$id';
  }

  ConnekLiveService._() {
    // Al volver a foreground: solo reconectar el canal de Realtime.
    // NO mostrar notificaciones locales — FCM/APNs ya las mostró en la bandeja
    // del sistema cuando la app estaba cerrada. Re-mostrarlas sería duplicar.
    if (!kIsWeb) {
      SystemChannels.lifecycle.setMessageHandler((msg) async {
        if (msg == AppLifecycleState.resumed.toString() && _clientId != null && _running) {
          debugPrint('🔔 App resumed — reconnecting Realtime channel');
          // Actualizar cursor silenciosamente (para no mostrar notifs viejas)
          await _loadLastSeenId(_clientId!);
          // Reconectar canal de Realtime por si se perdió
          await _supabaseSub?.cancel();
          await _subscribeToNotifications(_clientId!);

          // iOS only: re-validate the native APNs registration. If the
          // previous register failed (no auth, network, 5xx) this is the
          // moment to retry — the device just came back to focus.
          if (Platform.isIOS) {
            // ignore: discarded_futures
            _pullAndRegisterApnsToken(_clientId!);
            // ignore: discarded_futures
            _pullAndRegisterVoipToken(_clientId!);
          }
        }
        return null;
      });
    }
  }

  // ── Iniciar ────────────────────────────────────────────────────────────────

  Future<void> start({
    required int clientId,
    MaxVSocketsClient? maxVClient,
  }) async {
    if (_running && _clientId == clientId) return;
    await stop();

    _clientId = clientId;
    _running = true;

    // 1. Registrar FCM token (push real para background)
    await _registerFcmToken(clientId);

    // 1.5. iOS only: register the NATIVE APNs token via the no-Firebase path.
    //       The token is delivered async by the Swift AppDelegate over
    //       MethodChannel. If it already arrived (cold-start), grab it now;
    //       otherwise the listener below picks it up when it arrives.
    if (!kIsWeb && Platform.isIOS) {
      await _setupApnsNativeChannel(clientId);
      // 1.6. iOS only: register the VoIP/PushKit token. Without this, calls
      //       can't ring while the app is killed because regular APNs alerts
      //       don't wake the process. PushKit + CallKit is the only path
      //       Apple supports for that.
      await _setupVoipChannel(clientId);
    }

    // 2. Configurar listener FCM foreground (una sola vez)
    _setupFcmForegroundListener();

    // 3. Supabase Realtime como respaldo en foreground
    await _subscribeToNotifications(clientId);

    // 4. Max-V sockets para eventos OPS
    if (maxVClient != null) {
      _subscribeToMaxV(maxVClient);
    }

    debugPrint('🔔 ConnekLiveService started for client $clientId');
  }

  // ── FCM Token Registration ────────────────────────────────────────────────

  Future<void> _registerFcmToken(int clientId) async {
    String? permissionStatus;
    String? apnsToken;
    bool apnsObtained = false;
    String? fcmToken;
    bool fcmObtained = false;
    bool registered = false;
    String? errorMessage;

    try {
      final messaging = FirebaseMessaging.instance;

      // Solicitar permisos
      final settings = await messaging.requestPermission(
        alert: true, badge: true, sound: true,
      );
      permissionStatus = settings.authorizationStatus.name;
      debugPrint('🔔 Push permission: ${settings.authorizationStatus}');

      // Experiment: record the permission decision. Fire-and-forget.
      // ignore: discarded_futures
      _logExperimentEvent(
        clientId: clientId,
        eventType:
            settings.authorizationStatus == AuthorizationStatus.authorized ||
                    settings.authorizationStatus == AuthorizationStatus.provisional
                ? 'permission_grant'
                : 'permission_denied',
        provider: 'app',
        platform: kIsWeb
            ? 'web'
            : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android'),
        metadata: {'authorization_status': permissionStatus},
      );

      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        debugPrint('🔔 Push notifications not authorized');
        errorMessage = 'permission_${settings.authorizationStatus.name}';
        await _reportDiagnostics(
          clientId: clientId,
          permissionStatus: permissionStatus,
          apnsToken: apnsToken,
          apnsTokenObtained: apnsObtained,
          fcmToken: fcmToken,
          fcmTokenObtained: fcmObtained,
          registered: false,
          errorMessage: errorMessage,
          notes: 'aborted at permission check',
        );
        return;
      }

      // iOS: wait for APNs token first. FCM can't issue a valid iOS token
      // without it, and getToken() would return null or a stale value.
      // We poll up to 20 seconds because APNs handshake can be slow on cold
      // start, especially on first install or after permission grant.
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        for (int i = 0; i < 40; i++) {
          try {
            apnsToken = await messaging.getAPNSToken();
          } catch (e) {
            debugPrint('🔔 getAPNSToken attempt $i error: $e');
          }
          if (apnsToken != null) break;
          await Future.delayed(const Duration(milliseconds: 500));
        }
        apnsObtained = apnsToken != null;
        if (apnsToken == null) {
          errorMessage = 'apns_token_unavailable_after_20s';
          debugPrint('🔔 ❌ No APNs token after 20s — push WILL NOT work. '
              'Check: aps-environment entitlement, push capability in '
              'provisioning profile, APNs key in Firebase Console.');
          // Log to backend so we can see this from Supabase.
          await _reportDiagnostics(
            clientId: clientId,
            permissionStatus: permissionStatus,
            apnsToken: null,
            apnsTokenObtained: false,
            fcmToken: null,
            fcmTokenObtained: false,
            registered: false,
            errorMessage: errorMessage,
            notes: 'iOS: getAPNSToken() returned null after 40 retries '
                '(20s). Likely entitlement or provisioning issue.',
          );
          return;
        }
        debugPrint('🔔 ✅ APNs token acquired (${apnsToken.substring(0, 12)}...)');
      }

      // Obtener token
      String? token;
      String platform;

      if (kIsWeb) {
        token = await messaging.getToken();
        platform = 'web';
      } else {
        // Retry getToken on iOS — Firebase sometimes returns null on the
        // first call right after APNs token arrives.
        for (int i = 0; i < 5; i++) {
          try {
            token = await messaging.getToken();
          } catch (e) {
            debugPrint('🔔 getToken attempt $i error: $e');
          }
          if (token != null && token.isNotEmpty) break;
          await Future.delayed(const Duration(milliseconds: 500));
        }
        platform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
      }

      fcmToken = token;
      fcmObtained = token != null && token.isNotEmpty;
      if (token == null || token.isEmpty) {
        errorMessage = 'fcm_token_unavailable';
        debugPrint('🔔 ❌ No FCM token available — push delivery disabled');
        await _reportDiagnostics(
          clientId: clientId,
          permissionStatus: permissionStatus,
          apnsToken: apnsToken,
          apnsTokenObtained: apnsObtained,
          fcmToken: null,
          fcmTokenObtained: false,
          registered: false,
          errorMessage: errorMessage,
          notes: 'getToken() returned null after retries',
        );
        return;
      }

      _currentFcmToken = token;
      debugPrint('🔔 FCM token ($platform): ${token.substring(0, 12)}...');

      // Escuchar token refresh (una sola vez)
      if (!_tokenRegistered) {
        messaging.onTokenRefresh.listen((newToken) {
          debugPrint('🔔 FCM token refreshed — re-registering');
          _tokenRegistered = false;
          if (_clientId != null) _registerFcmToken(_clientId!);
        });
      }

      // Enviar al backend
      final authToken = Supabase.instance.client.auth.currentSession?.accessToken;
      if (authToken == null) return;

      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/notifications/register-device'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $authToken',
        },
        body: jsonEncode({
          'client_id': clientId,
          'device_token': token,
          'platform': platform,
        }),
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        _tokenRegistered = true;
        registered = true;
        debugPrint('🔔 FCM token registered ($platform)');
      } else {
        errorMessage = 'register_device_${res.statusCode}: ${res.body}';
        debugPrint('🔔 FCM token registration failed: ${res.statusCode} ${res.body}');
        // Fallback path — write `fcm_token` (and `apns_token` on iOS)
        // directly on the user's own `client` row via Supabase. The
        // backend endpoint sometimes returns 405 because the deployed
        // Heroku build is behind. Without this fallback the
        // `send-call-invite` edge function never has a token to push to
        // and the receiver gets no incoming-call notification.
        await _writeTokenDirectToClient(clientId, token, platform);
      }

      // Always log a diagnostics row for iOS — and on failure for any
      // platform — so we can debug from Supabase without the device.
      if (platform == 'ios' || !registered) {
        await _reportDiagnostics(
          clientId: clientId,
          permissionStatus: permissionStatus,
          apnsToken: apnsToken,
          apnsTokenObtained: apnsObtained,
          fcmToken: token,
          fcmTokenObtained: fcmObtained,
          registered: registered,
          errorMessage: errorMessage,
          notes: registered
              ? 'registration ok'
              : 'backend rejected token',
        );
      }
    } catch (e) {
      debugPrint('🔔 FCM registration error: $e');
      await _reportDiagnostics(
        clientId: clientId,
        permissionStatus: permissionStatus,
        apnsToken: apnsToken,
        apnsTokenObtained: apnsObtained,
        fcmToken: fcmToken,
        fcmTokenObtained: fcmObtained,
        registered: false,
        errorMessage: 'exception: $e',
        notes: 'unhandled exception in _registerFcmToken',
      );
      
      // Try the direct write anyway — the backend POST may have failed
      // due to network, but Supabase access is independent.
      try {
        final t = _currentFcmToken;
        if (t != null && t.isNotEmpty) {
          await _writeTokenDirectToClient(clientId, t, kIsWeb ? 'web' : 'mobile');
        }
      } catch (_) {/* best-effort */}
    }
  }

  // ── Native APNs (no-Firebase) ───────────────────────────────────────────
  // Auto-registration contract (no fallos):
  //   1. The MethodChannel handler is mounted ONCE and lives forever, even
  //      when start()/stop() flips. So a token arriving from the Swift
  //      AppDelegate at any moment in the app's lifetime gets captured.
  //   2. On each start() we ALSO pull the cached token from the channel
  //      (cold-start path).
  //   3. On each foreground resume we re-validate (the device might have
  //      rotated tokens or the previous register failed).
  //   4. Registration retries with exponential backoff on transient errors
  //      (no auth session yet, 5xx, network timeout). Idempotent: a token
  //      already registered for the same (client, token) pair is a no-op.
  Future<void> _setupApnsNativeChannel(int clientId) async {
    if (!_apnsHandlerSetUp) {
      _apnsChannel.setMethodCallHandler((call) async {
        if (call.method == 'onToken') {
          final tok = (call.arguments as String?) ?? '';
          if (tok.isNotEmpty && _clientId != null) {
            // ignore: discarded_futures
            _registerApnsTokenNative(_clientId!, tok);
          }
        } else if (call.method == 'onTap') {
          // The user tapped a banner that came in via APNs Direct (or any
          // notification iOS routed through UNUserNotificationCenter). The
          // Swift side flattened userInfo for us, minus the `aps` block.
          final raw = call.arguments;
          if (raw is Map) {
            final payload = <String, dynamic>{};
            raw.forEach((k, v) {
              if (k is String) payload[k] = v;
            });
            _routeApnsTap(payload);
          }
        }
        return null;
      });
      _apnsHandlerSetUp = true;

      // Cold-start drain: if the user tapped a banner while the app was
      // killed, AppDelegate stashed the payload before the channel was
      // ready. Pull it now.
      try {
        final pending =
            await _apnsChannel.invokeMethod<Map<dynamic, dynamic>>(
          'consumePendingTap',
        );
        if (pending != null) {
          final payload = <String, dynamic>{};
          pending.forEach((k, v) {
            if (k is String) payload[k] = v;
          });
          if (payload.isNotEmpty) _routeApnsTap(payload);
        }
      } catch (e) {
        debugPrint('🍎 consumePendingTap failed: $e');
      }
    }
    await _pullAndRegisterApnsToken(clientId);
  }

  /// Resolve the deep-link for an APNs Direct tap and navigate. Stashes the
  /// payload for replay when the navigator isn't mounted yet (cold-start
  /// race: AppDelegate delivered the tap before GoRouter rendered its first
  /// frame). The post-frame callback in main.dart drains the stash via
  /// [consumePendingApnsTap].
  void _routeApnsTap(Map<String, dynamic> payload) {
    debugPrint('🍎 APNs tap payload: $payload');
    final sig = _signatureFor(payload);
    // Dedupe against the cold-start drain path: AppDelegate now stashes the
    // payload AND fires invokeMethod for the same tap (so we cover the warm
    // and cold cases together). Both paths funnel here; the first to land
    // wins, the second is dropped.
    if (sig != null && sig == _lastRoutedTapSignature) {
      debugPrint('🍎 APNs tap deduped (sig=$sig)');
      return;
    }
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) {
      debugPrint('🍎 No nav context yet — stashing tap for cold-start replay');
      _pendingApnsTapPayload = payload;
      return;
    }
    // Run after the current frame so any pending build/route work settles
    // first; otherwise context.go can race with the chat/booking widget
    // building and leave the user on a half-rendered screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = rootNavigatorKey.currentContext;
      if (c == null) {
        _pendingApnsTapPayload = payload;
        return;
      }
      _lastRoutedTapSignature = sig;
      DeepLinkResolver.openFromPayload(c, payload);
    });
  }

  // ── Experiment logger (no-op for non-monitored clients) ──────────────────
  // Sends a push-related event to the backend so the experiment subsystem
  // can record the timeline. Best-effort: we never await blocking errors,
  // we never throw to the caller. The backend silently drops events for
  // clients that aren't in the push_experiment_subjects table.
  Future<void> _logExperimentEvent({
    required int clientId,
    required String eventType,
    String? provider,
    String? platform,
    String? deviceToken,
    int? statusCode,
    String? errorCode,
    String? errorMessage,
    int? attemptNumber,
    int? notificationId,
    String? notificationCategory,
    String? notificationTitle,
    int? latencyMs,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final auth =
          Supabase.instance.client.auth.currentSession?.accessToken;
      if (auth == null) return;
      // ignore: discarded_futures
      http
          .post(
        Uri.parse('${ApiConfig.baseUrl}/notifications/log-push-event'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $auth',
        },
        body: jsonEncode({
          'client_id': clientId,
          'event_type': eventType,
          if (provider != null) 'provider': provider,
          if (platform != null) 'platform': platform,
          if (deviceToken != null) 'device_token': deviceToken,
          if (statusCode != null) 'status_code': statusCode,
          if (errorCode != null) 'error_code': errorCode,
          if (errorMessage != null) 'error_message': errorMessage,
          if (attemptNumber != null) 'attempt_number': attemptNumber,
          if (notificationId != null) 'notification_id': notificationId,
          if (notificationCategory != null)
            'notification_category': notificationCategory,
          if (notificationTitle != null)
            'notification_title': notificationTitle,
          if (latencyMs != null) 'latency_ms': latencyMs,
          if (metadata != null) 'metadata': metadata,
        }),
      )
          .timeout(const Duration(seconds: 5))
          .catchError((_) => http.Response('', 0));
    } catch (_) {
      // Swallow — observability is best-effort.
    }
  }

  /// Pulls the cached APNs token from the Swift side and registers it.
  /// Safe to call repeatedly (idempotent). Used on start() and on resume.
  Future<void> _pullAndRegisterApnsToken(int clientId) async {
    try {
      final cached = await _apnsChannel.invokeMethod<String>('getToken');
      if (cached != null && cached.isNotEmpty) {
        await _registerApnsTokenNative(clientId, cached);
      } else {
        debugPrint(
            '🍎 APNs token not yet available — Swift will deliver via "onToken"');
      }
    } catch (e) {
      debugPrint('🍎 APNs getToken bridge failed: $e');
    }
  }

  /// Registers an APNs device token to the backend with platform="ios_apns".
  /// Retries up to 5 times with exponential backoff (1s, 2s, 4s, 8s, 16s) on
  /// transient errors so the user never has to relaunch the app for the
  /// registration to land. Idempotent: re-running with the same (client,
  /// token) pair is free.
  Future<void> _registerApnsTokenNative(int clientId, String apnsToken) async {
    // Skip duplicate registration for the same (client, token) pair.
    if (_apnsRegistered &&
        _currentApnsTokenNative == apnsToken &&
        _clientId == clientId) {
      return;
    }
    _currentApnsTokenNative = apnsToken;

    const maxAttempts = 5;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      // Wait for an auth session if it hasn't landed yet — we're often
      // called immediately after sign-in and Supabase may need a tick to
      // surface the access token.
      String? authToken =
          Supabase.instance.client.auth.currentSession?.accessToken;
      if (authToken == null) {
        // Up to ~5s of polling for the session to appear.
        for (var i = 0; i < 10 && authToken == null; i++) {
          await Future.delayed(const Duration(milliseconds: 500));
          authToken =
              Supabase.instance.client.auth.currentSession?.accessToken;
        }
      }
      if (authToken == null) {
        debugPrint(
            '🍎 APNs Direct: no auth session after 5s on attempt $attempt');
        // Try again later — a future onToken or resume will retry.
        return;
      }

      // Experiment: log the attempt so retries are visible in the report.
      // ignore: discarded_futures
      _logExperimentEvent(
        clientId: clientId,
        eventType: 'token_register_attempt',
        provider: 'apns_direct',
        platform: 'ios_apns',
        deviceToken: apnsToken,
        attemptNumber: attempt,
      );

      final t0 = DateTime.now().millisecondsSinceEpoch;
      try {
        final res = await http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/notifications/register-device'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $authToken',
              },
              body: jsonEncode({
                'client_id': clientId,
                'device_token': apnsToken,
                // The "_apns" suffix is what the backend uses to route this
                // token through the direct APNs HTTP/2 path instead of FCM.
                'platform': 'ios_apns',
              }),
            )
            .timeout(const Duration(seconds: 10));

        final latency = DateTime.now().millisecondsSinceEpoch - t0;

        if (res.statusCode == 200) {
          _apnsRegistered = true;
          debugPrint(
              '🍎 ✅ APNs Direct token registered (${apnsToken.substring(0, 8)}…) attempt=$attempt');
          // The backend already logs token_register_success from the
          // register-device endpoint, so we don't double-log here.
          return;
        }

        // 4xx (other than 401) is a permanent failure — retrying won't help.
        if (res.statusCode >= 400 &&
            res.statusCode < 500 &&
            res.statusCode != 401 &&
            res.statusCode != 408 &&
            res.statusCode != 429) {
          debugPrint(
              '🍎 ❌ APNs Direct registration ${res.statusCode} (permanent): ${res.body}');
          // ignore: discarded_futures
          _logExperimentEvent(
            clientId: clientId,
            eventType: 'token_register_fail',
            provider: 'apns_direct',
            platform: 'ios_apns',
            deviceToken: apnsToken,
            statusCode: res.statusCode,
            errorMessage: res.body,
            attemptNumber: attempt,
            latencyMs: latency,
            metadata: {'permanent': true},
          );
          return;
        }

        debugPrint(
            '🍎 ⚠️ APNs Direct registration ${res.statusCode} attempt=$attempt: ${res.body}');
        // ignore: discarded_futures
        _logExperimentEvent(
          clientId: clientId,
          eventType: 'token_register_fail',
          provider: 'apns_direct',
          platform: 'ios_apns',
          deviceToken: apnsToken,
          statusCode: res.statusCode,
          errorMessage: res.body,
          attemptNumber: attempt,
          latencyMs: latency,
          metadata: {'will_retry': attempt < maxAttempts},
        );
      } catch (e) {
        debugPrint('🍎 APNs Direct register attempt=$attempt error: $e');
        // ignore: discarded_futures
        _logExperimentEvent(
          clientId: clientId,
          eventType: 'token_register_fail',
          provider: 'apns_direct',
          platform: 'ios_apns',
          deviceToken: apnsToken,
          errorMessage: e.toString(),
          attemptNumber: attempt,
          metadata: {'exception': true, 'will_retry': attempt < maxAttempts},
        );
      }

      // Exponential backoff: 1, 2, 4, 8, 16 seconds.
      if (attempt < maxAttempts) {
        final delaySec = 1 << (attempt - 1);
        await Future.delayed(Duration(seconds: delaySec));
      }
    }

    debugPrint(
        '🍎 ❌ APNs Direct: gave up after $maxAttempts attempts — will retry on next resume');
  }

  // ── VoIP / PushKit (iOS only) ───────────────────────────────────────────
  // Sister flow to the APNs Direct one above, but for VoIP-typed pushes.
  // Apple delivers these on a separate token (PKPushRegistry) and they
  // are the ONLY pushes that can ring CallKit while the app is killed.
  // Backend stores the token under platform="ios_voip" and dispatches
  // with `apns-push-type: voip` from /calls/start.

  Future<void> _setupVoipChannel(int clientId) async {
    if (!_voipHandlerSetUp) {
      _voipChannel.setMethodCallHandler((call) async {
        if (call.method == 'onToken') {
          final tok = (call.arguments as String?) ?? '';
          if (tok.isNotEmpty && _clientId != null) {
            // ignore: discarded_futures
            _registerVoipTokenNative(_clientId!, tok);
          }
        }
        return null;
      });
      _voipHandlerSetUp = true;
    }
    await _pullAndRegisterVoipToken(clientId);
  }

  Future<void> _pullAndRegisterVoipToken(int clientId) async {
    try {
      final cached = await _voipChannel.invokeMethod<String>('getToken');
      if (cached != null && cached.isNotEmpty) {
        await _registerVoipTokenNative(clientId, cached);
      } else {
        debugPrint(
            '📞 VoIP token not yet available — Swift will deliver via "onToken"');
      }
    } catch (e) {
      // No-op on Android / when the channel isn't registered.
      debugPrint('📞 VoIP getToken bridge skipped: $e');
    }
  }

  Future<void> _registerVoipTokenNative(int clientId, String voipToken) async {
    if (_voipRegistered &&
        _currentVoipToken == voipToken &&
        _clientId == clientId) {
      return;
    }
    _currentVoipToken = voipToken;

    const maxAttempts = 5;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      String? authToken =
          Supabase.instance.client.auth.currentSession?.accessToken;
      if (authToken == null) {
        for (var i = 0; i < 10 && authToken == null; i++) {
          await Future.delayed(const Duration(milliseconds: 500));
          authToken =
              Supabase.instance.client.auth.currentSession?.accessToken;
        }
      }
      if (authToken == null) {
        debugPrint(
            '📞 VoIP: no auth session after 5s on attempt $attempt — will retry on resume');
        return;
      }

      try {
        final res = await http
            .post(
              Uri.parse('${ApiConfig.baseUrl}/notifications/register-device'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $authToken',
              },
              body: jsonEncode({
                'client_id': clientId,
                'device_token': voipToken,
                // Distinct platform so the backend dispatches via APNs HTTP/2
                // with header apns-push-type=voip when sending call invites,
                // instead of the regular alert path used by ios_apns.
                'platform': 'ios_voip',
              }),
            )
            .timeout(const Duration(seconds: 10));

        if (res.statusCode == 200) {
          _voipRegistered = true;
          debugPrint(
              '📞 ✅ VoIP token registered (${voipToken.substring(0, 8)}…) attempt=$attempt');
          return;
        }

        // 4xx (other than 401) is permanent — don't retry.
        if (res.statusCode >= 400 &&
            res.statusCode < 500 &&
            res.statusCode != 401) {
          debugPrint(
              '📞 VoIP register permanent fail ${res.statusCode}: ${res.body}');
          return;
        }
        debugPrint(
            '📞 VoIP register transient ${res.statusCode} attempt=$attempt: ${res.body}');
      } catch (e) {
        debugPrint('📞 VoIP register attempt=$attempt error: $e');
      }

      if (attempt < maxAttempts) {
        final delaySec = 1 << (attempt - 1);
        await Future.delayed(Duration(seconds: delaySec));
      }
    }
    debugPrint(
        '📞 ❌ VoIP: gave up after $maxAttempts attempts — will retry on next resume');
  }

  // ── Diagnostics ─────────────────────────────────────────────────────────
  // Send a snapshot of the push registration state to the backend so we can
  // debug iOS delivery from Supabase. Best-effort: never throws, never
  // blocks the registration flow if the network is down.

  Future<void> _reportDiagnostics({
    required int clientId,
    String? permissionStatus,
    String? apnsToken,
    bool? apnsTokenObtained,
    String? fcmToken,
    bool? fcmTokenObtained,
    bool? registered,
    String? errorMessage,
    String? notes,
  }) async {
    try {
      final authToken =
          Supabase.instance.client.auth.currentSession?.accessToken;
      final userId = Supabase.instance.client.auth.currentUser?.id;
      final platform = kIsWeb
          ? 'web'
          : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');

      String? osVersion;
      String? deviceModel;
      if (!kIsWeb) {
        try {
          osVersion = '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
        } catch (_) {}
      }

      final body = {
        'client_id': clientId,
        'user_id': userId,
        'platform': platform,
        'os_version': osVersion,
        'device_model': deviceModel,
        'permission_status': permissionStatus,
        'apns_token': apnsToken,
        'apns_token_obtained': apnsTokenObtained,
        'fcm_token': fcmToken,
        'fcm_token_obtained': fcmTokenObtained,
        'registration_succeeded': registered,
        'error_message': errorMessage,
        'notes': notes,
        'raw_payload': {
          'apns_token_present': apnsToken != null,
          'fcm_token_present': fcmToken != null,
          'is_web': kIsWeb,
        },
      };

      await http
          .post(
            Uri.parse(
                '${ApiConfig.baseUrl}/notifications/push-diagnostics'),
            headers: {
              'Content-Type': 'application/json',
              if (authToken != null) 'Authorization': 'Bearer $authToken',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 5));
      debugPrint('🩺 Push diagnostics sent ($platform)');
    } catch (e) {
      debugPrint('🩺 Push diagnostics report failed: $e');
    }
  }

  /// Direct Supabase write fallback. RLS on `client` allows a user to
  /// update their own row (client.user_id = auth.uid()), so this works
  /// without server help.
  Future<void> _writeTokenDirectToClient(
    int clientId,
    String token,
    String platform,
  ) async {
    try {
      final update = <String, dynamic>{'fcm_token': token};
      if (platform == 'ios') {
        update['apns_token'] = token;
      }
      await Supabase.instance.client
          .from('client')
          .update(update)
          .eq('id', clientId);
      _tokenRegistered = true;
      debugPrint(
          '🔔 FCM token written direct to client.fcm_token ($platform fallback)');
    } catch (e) {
      debugPrint('🔔 direct fcm_token write failed: $e');
    }
  }

  // ── FCM Foreground Listener (se configura UNA sola vez) ───────────────────

  void _setupFcmForegroundListener() {
    if (_fcmListenerSetUp) return;
    _fcmListenerSetUp = true;

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('🔔 FCM foreground: ${message.notification?.title}');

      // Incoming-call data-only pushes skip the regular notif path and go
      // straight to the native CallKit UI.
      if (message.data['type'] == 'incoming_call') {
        _routeIncomingCallToCallkit(message.data);
        return;
      }

      // Silent status-sync push — never shown to the user, just reconciles
      // local state across devices when a teammate verifies/reviews/attends/
      // deletes a notification.
      if (message.data['type'] == 'notification_status_changed') {
        final id = int.tryParse('${message.data['notification_id'] ?? ''}');
        final status = message.data['status']?.toString();
        if (id != null && status != null) {
          onNotificationStatusChanged?.call(id, status);
        }
        return;
      }

      final category = message.data['category']?.toString();
      // Notify booking-related providers so the agenda + list refresh instantly.
      if (category == 'booking' || category == 'lead') {
        onBookingPushReceived?.call();
      }
      // Same idea for chats: the Supabase Realtime channel that normally
      // bumps the inbox can be unsubscribed (chat provider not currently
      // watched), throttled, or asleep — the FCM push is then the canonical
      // "you have a new message" signal and the inbox needs to refresh.
      if (category == 'chat' || category == 'message') {
        onChatPushReceived?.call();
      }

      // Immediately surface this notification in the in-app list. We don't
      // wait for the Supabase Realtime INSERT event because the socket can
      // be disconnected, throttled, or simply slower than the FCM delivery
      // path — which is exactly the "system tray shows it but the in-app
      // list is empty" symptom.
      final notifId = int.tryParse(
          '${message.data['notification_id'] ?? ''}');
      if (notifId != null) {
        onNotificationPushReceived?.call(notifId);
      }

      final notification = message.notification;
      final title = notification?.title
          ?? message.data['title']?.toString()
          ?? 'Connek';
      final body = notification?.body
          ?? message.data['body']?.toString()
          ?? '';

      // Mostrar con flutter_local_notifications (FCM no muestra heads-up en foreground).
      // No-op si no hay título — pushes silenciosos ya retornan antes.
      if (notification != null) {
        // Resolver entityId según categoría para que el SO agrupe
        // notificaciones del mismo recurso (chat, booking, lead, etc.)
        // en un solo "stack" en la bandeja en lugar de saturar el
        // status bar con un evento por cada cambio.
        int? parseId(String key) =>
            int.tryParse(message.data[key]?.toString() ?? '');
        int? entityId;
        switch ((category ?? '').toLowerCase()) {
          case 'chat':
          case 'message':
            entityId = parseId('conversation_id') ?? parseId('chat_id');
          case 'booking':
            entityId = parseId('booking_id');
          case 'lead':
            entityId = parseId('lead_id') ?? parseId('booking_id');
          case 'invoice':
          case 'payment':
            entityId = parseId('invoice_id') ?? parseId('quote_id');
          case 'call':
          case 'scheduled_call':
            entityId = parseId('call_id');
          case 'task':
          case 'task_assigned':
          case 'task_status_changed':
          case 'task_evidence':
          case 'task_comment':
            entityId = parseId('task_id');
          case 'review':
            entityId = parseId('review_id') ?? parseId('booking_id');
        }
        NotificationService().showNotification(
          // Si hay entityId, el service lo usa también como id de la
          // notificación local (reemplaza la entrada anterior del
          // mismo recurso en lugar de añadir otra).
          id: entityId ?? message.hashCode,
          title: title,
          body: body,
          category: category,
          entityId: entityId,
          payload: jsonEncode(message.data),
        );
      }

      // ── In-app actionable toast ─────────────────────────────────────────
      // Si el push trae un destino navegable (booking_id, invoice_id, etc.),
      // mostramos un banner deslizable arriba con el título + un botón "Ver"
      // que navega directo al recurso. La notificación nativa de bandeja se
      // mantiene para cuando el usuario salga de la app.
      _showInAppActionableToast(
        title: title,
        body: body,
        data: Map<String, dynamic>.from(message.data),
      );
    });
  }

  /// Show a toast at the top of the app with an "Open" action that deep-links
  /// to the resource that triggered the push (booking, invoice, lead, chat,
  /// task, …). Falls back to a plain info toast when the payload doesn't
  /// resolve to a route.
  void _showInAppActionableToast({
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) {
    try {
      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null) return;

      final route = DeepLinkResolver.routeForPayload(data);

      // Don't spam toasts for category 'chat' when the user is actively in
      // the conversation page — the messages list already updates live.
      if (data['category'] == 'chat') {
        final current = GoRouterState.of(ctx).matchedLocation;
        final convId = data['conversation_id']?.toString();
        if (convId != null && current.contains('/chats/$convId')) return;
      }

      Widget? action;
      if (route != null) {
        action = TextButton(
          onPressed: () {
            final c = rootNavigatorKey.currentContext;
            if (c != null) c.push(route);
          },
          style: TextButton.styleFrom(
            backgroundColor: CkColors.primary500.withValues(alpha: 0.12),
            foregroundColor: CkColors.primary500,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Ver',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                HugeIcons.strokeRoundedArrowRight01,
                size: 14,
              ),
            ],
          ),
        );
      }

      AppToast.show(
        ctx,
        title: title,
        description: body.isEmpty ? null : body,
        action: action,
      );
    } catch (e) {
      debugPrint('🔔 In-app toast failed: $e');
    }
  }

  /// Route an `incoming_call` FCM payload to `flutter_callkit_incoming` so
  /// the native full-screen UI appears (works in foreground and — via the
  /// background handler in main.dart — when the app is paused or killed).
  static Future<void> _routeIncomingCallToCallkit(
    Map<String, dynamic> data,
  ) async {
    final callId = (data['call_id'] as String?)?.trim() ?? '';
    if (callId.isEmpty) return;
    final isVideo = data['is_video'] == 'true' || data['is_video'] == true;
    final callerId = int.tryParse('${data['caller_id'] ?? ''}');
    final conversationId = int.tryParse('${data['conversation_id'] ?? ''}');
    final callerName = (data['caller_name'] as String?) ?? 'Usuario';
    final callerImage = (data['caller_image'] as String?)?.trim();

    await CallkitService.instance.showIncoming(
      callId: callId,
      callerName: callerName,
      isVideo: isVideo,
      callerImage: callerImage == null || callerImage.isEmpty
          ? null
          : callerImage,
      callerId: callerId,
      conversationId: conversationId,
    );
  }

  // ── Detener ────────────────────────────────────────────────────────────────

  Future<void> stop() async {
    _running = false;
    _clientId = null;
    await _supabaseSub?.cancel();
    await _maxvSub?.cancel();
    _supabaseSub = null;
    _maxvSub = null;
    // Reset the APNs registration flag so the next start() (after switching
    // accounts) re-registers the same device token under the new client.
    // We KEEP _apnsHandlerSetUp = true and _currentApnsTokenNative so the
    // re-registration is fast (no re-bridge to native, no token fetch).
    _apnsRegistered = false;
    debugPrint('🔔 ConnekLiveService stopped');
  }

  /// Llamado en logout — remueve el token del backend para que no sigamos
  /// mandando pushes a este dispositivo como si fuera el usuario anterior.
  Future<void> unregisterOnLogout() async {
    final token = _currentFcmToken;
    final clientId = _clientId;
    if (token == null || clientId == null) return;
    try {
      final authToken = Supabase.instance.client.auth.currentSession?.accessToken;
      if (authToken == null) return;
      final platform = kIsWeb
          ? 'web'
          : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');

      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/notifications/unregister-device'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $authToken',
        },
        body: jsonEncode({
          'client_id': clientId,
          'device_token': token,
          'platform': platform,
        }),
      ).timeout(const Duration(seconds: 10));
      debugPrint('🔔 Push token unregistered on logout');

      // Also unregister the native APNs token if we registered one — same
      // device, separate row in `push_tokens` (platform="ios_apns").
      final nativeApns = _currentApnsTokenNative;
      if (nativeApns != null && nativeApns.isNotEmpty) {
        try {
          await http.post(
            Uri.parse('${ApiConfig.baseUrl}/notifications/unregister-device'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $authToken',
            },
            body: jsonEncode({
              'client_id': clientId,
              'device_token': nativeApns,
              'platform': 'ios_apns',
            }),
          ).timeout(const Duration(seconds: 10));
          debugPrint('🍎 APNs Direct token unregistered on logout');
        } catch (e) {
          debugPrint('🍎 APNs Direct unregister failed: $e');
        }
      }
    } catch (e) {
      debugPrint('🔔 Unregister failed: $e');
    } finally {
      _currentFcmToken = null;
      _tokenRegistered = false;
      _currentApnsTokenNative = null;
      _apnsRegistered = false;
      await stop();
    }
  }

  // ── Supabase Realtime → respaldo en foreground ────────────────────────────
  // Solo muestra notificaciones que NO llegaron por FCM (evita duplicados).

  Future<void> _subscribeToNotifications(int clientId) async {
    try {
      await _loadLastSeenId(clientId);

      _supabaseSub = Supabase.instance.client
          .from('notifications')
          .stream(primaryKey: ['id'])
          .eq('client_id', clientId)
          .order('id', ascending: false)
          .limit(5)
          .listen(
        (rows) => _onNotificationsUpdate(rows),
        onError: (e) => debugPrint('🔔 Notifications stream error: $e'),
      );
    } catch (e) {
      debugPrint('🔔 Subscribe error: $e');
    }
  }

  void _onNotificationsUpdate(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return;

    final fresh = rows.where((r) {
      final id = (r['id'] as num?)?.toInt() ?? 0;
      return id > _lastSeenNotifId;
    }).toList();

    if (fresh.isEmpty) return;

    final maxId = fresh.map((r) => (r['id'] as num?)?.toInt() ?? 0).reduce((a, b) => a > b ? a : b);
    _lastSeenNotifId = maxId;

    // Solo mostrar si FCM NO está funcionando (evitar duplicados).
    // Si FCM está registrado, él se encarga de foreground + background.
    if (!_tokenRegistered) {
      for (final row in fresh) {
        _showFromRecord(row);
      }
    }
  }

  void _showFromRecord(Map<String, dynamic> row) {
    final title = row['title']?.toString() ?? 'Connek';
    final body = row['body']?.toString() ?? '';
    final category = row['category']?.toString();
    final id = (row['id'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;

    NotificationService().showNotification(
      id: id,
      title: title,
      body: body,
      category: category,
      payload: jsonEncode(row),
    );
  }

  // ── Max-V → eventos OPS ───────────────────────────────────────────────────

  void _subscribeToMaxV(MaxVSocketsClient client) {
    _maxvSub = client.messageStream.listen(
      (msg) => _onMaxVMessage(msg),
      onError: (e) => debugPrint('🔔 MaxV stream error: $e'),
    );
  }

  void _onMaxVMessage(Map<String, dynamic> msg) {
    final type = msg['type']?.toString() ?? '';
    final data = msg['data'] as Map<String, dynamic>? ?? {};

    if (type.startsWith('chat_') || type.startsWith('post_')) return;

    String? title;
    String? body;
    String category = 'recent';

    switch (type) {
      case 'task_assigned':
        title = 'Nueva tarea asignada';
        body = data['title']?.toString() ?? 'Te asignaron una tarea';
      case 'task_created':
        title = 'Tarea creada';
        body = data['title']?.toString() ?? 'Nueva tarea en el sistema';
      case 'task_status_changed':
        final status = data['status']?.toString() ?? '';
        title = 'Tarea actualizada';
        body = '"${data['title'] ?? 'Tarea'}" cambió a $status';
      case 'attendance_checked_in':
        title = 'Entrada registrada';
        body = '${data['employee_name'] ?? 'Un empleado'} fichó su entrada';
      case 'attendance_checked_out':
        title = 'Salida registrada';
        body = '${data['employee_name'] ?? 'Un empleado'} fichó su salida';
      default:
        return;
    }

    NotificationService().showNotification(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: title,
      body: body,
      category: category,
      payload: jsonEncode(msg),
    );
  }

  // ── Persistencia del cursor ────────────────────────────────────────────────

  Future<void> _loadLastSeenId(int clientId) async {
    try {
      final res = await Supabase.instance.client
          .from('notifications')
          .select('id')
          .eq('client_id', clientId)
          .order('id', ascending: false)
          .limit(1)
          .maybeSingle();

      if (res != null) {
        _lastSeenNotifId = (res['id'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
  }

}

// ─────────────────────────────────────────────────────────────────────────────
// Riverpod provider
// ─────────────────────────────────────────────────────────────────────────────

final connekLiveServiceProvider = Provider<ConnekLiveService>((ref) {
  return ConnekLiveService();
});
