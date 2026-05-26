import Flutter
import UIKit
import UserNotifications
import PushKit
import CallKit
import AVFAudio
import flutter_callkit_incoming

@main
@objc class AppDelegate: FlutterAppDelegate, PKPushRegistryDelegate, CallkitIncomingAppDelegate {

  // Canal nativo para pasar el APNs token a Flutter
  private var apnsChannel: FlutterMethodChannel?
  private var cachedApnsToken: String?

  // VoIP / PushKit — separate channel from the regular APNs token because
  // iOS only delivers VoIP pushes (the kind that ring CallKit while the app
  // is killed) on a token registered via PKPushRegistry. We forward this
  // token to Flutter so push_service can register it with the backend
  // under platform="ios_voip".
  private var voipChannel: FlutterMethodChannel?
  private var voipRegistry: PKPushRegistry?
  private var cachedVoipToken: String?

  // Holds a tap payload that arrived from a cold-start (the user tapped a
  // notification banner while the app was killed). Drained by Flutter once
  // it binds the channel via "consumePendingTap".
  private var pendingTapPayload: [String: Any]?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // NOTE: We intentionally do NOT call `FirebaseApp.configure()` here.
    // The Dart side initialises Firebase via
    // `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)`
    // in main.dart. Calling configure() in both places throws
    // `+[FIRApp configure]` "The default app has already been configured"
    // as a NSException, which the Objective-C runtime turns into SIGABRT
    // and the app crashes on launch (see crash report from iOS 26.3).
    GeneratedPluginRegistrant.register(with: self)

    // Register native PCM player (for ElevenLabs audio output in Luci calls)
    if let registrar = self.registrar(forPlugin: "PcmPlayerPlugin") {
      PcmPlayerPlugin.register(with: registrar)
    }

    // ── APNs channel ────────────────────────────────────────────────────────
    if let controller = window?.rootViewController as? FlutterViewController {
      apnsChannel = FlutterMethodChannel(
        name: "com.connek/apns",
        binaryMessenger: controller.binaryMessenger
      )
      apnsChannel?.setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "getToken":
          result(self?.cachedApnsToken)
        case "consumePendingTap":
          // Flutter calls this after binding to drain a tap that arrived
          // before the channel was ready (cold start from a tapped banner).
          let pending = self?.pendingTapPayload
          self?.pendingTapPayload = nil
          result(pending)
        default:
          result(FlutterMethodNotImplemented)
        }
      }

      // ── VoIP channel ─────────────────────────────────────────────────────
      // Mirrors the APNs token forwarding for the PushKit token. Flutter
      // calls `getToken` on first launch (in case the cred event already
      // fired before the channel was wired) and listens for `onToken`
      // pushes from didUpdate.
      voipChannel = FlutterMethodChannel(
        name: "com.connek/voip",
        binaryMessenger: controller.binaryMessenger
      )
      voipChannel?.setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "getToken":
          result(self?.cachedVoipToken)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }

    // We must register as the UNUserNotificationCenter delegate so iOS
    // routes banner taps through `userNotificationCenter:didReceive:` —
    // otherwise APNs Direct taps are silently swallowed and the user
    // ends up on the home screen instead of the deep-linked destination.
    UNUserNotificationCenter.current().delegate = self

    // ── PushKit / VoIP registration ─────────────────────────────────────────
    // Required for incoming-call rings to fire while the app is killed.
    // Apple delivers the VoIP token asynchronously via
    // `pushRegistry(_:didUpdate:for:)`; we cache it AND forward it to
    // Flutter so the backend can register it under platform="ios_voip".
    let voipRegistry = PKPushRegistry(queue: .main)
    voipRegistry.delegate = self
    voipRegistry.desiredPushTypes = [.voIP]
    self.voipRegistry = voipRegistry

    // ── Solicitar permisos + registrar con APNs (Manejado por Flutter) ────────
    // firebase_messaging y flutter_local_notifications manejan la autorización
    // y el registro de APNs automáticamente desde Dart.

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // ── PushKit (VoIP) ────────────────────────────────────────────────────────

  /// Apple delivered (or rotated) the device's VoIP token. Cache + forward.
  func pushRegistry(_ registry: PKPushRegistry,
                    didUpdate credentials: PKPushCredentials,
                    for type: PKPushType) {
    guard type == .voIP else { return }
    let tokenString = credentials.token.map { String(format: "%02.2hhx", $0) }.joined()
    cachedVoipToken = tokenString
    voipChannel?.invokeMethod("onToken", arguments: tokenString)
    print("✅ VoIP token registered (\(tokenString.prefix(8))...)")
  }

  /// Apple invalidated our token (e.g. on uninstall+reinstall). Clear it
  /// so the backend can drop the dead row on next register attempt.
  func pushRegistry(_ registry: PKPushRegistry,
                    didInvalidatePushTokenFor type: PKPushType) {
    guard type == .voIP else { return }
    cachedVoipToken = nil
    voipChannel?.invokeMethod("onToken", arguments: "")
    print("⚠️ VoIP token invalidated")
  }

  /// A VoIP push just arrived. iOS 13+ REQUIRES that we report the call to
  /// CallKit synchronously inside this handler (or before `completion()`),
  /// otherwise the OS terminates our process. We delegate to
  /// flutter_callkit_incoming, which synchronously calls
  /// `CXProvider.reportNewIncomingCall` — same path that ringing the call
  /// from Dart uses, but kicked off natively so it works while the app is
  /// killed.
  func pushRegistry(_ registry: PKPushRegistry,
                    didReceiveIncomingPushWith payload: PKPushPayload,
                    for type: PKPushType,
                    completion: @escaping () -> Void) {
    guard type == .voIP else { completion(); return }

    let dict = payload.dictionaryPayload
    let callId = (dict["call_id"] as? String) ?? (dict["id"] as? String) ?? UUID().uuidString
    let callerName = (dict["caller_name"] as? String)
      ?? (dict["nameCaller"] as? String)
      ?? "Usuario"
    let callerHandle = (dict["caller_id"] as? String)
      ?? (dict["handle"] as? String)
      ?? ""
    // Some senders ship is_video as bool, others as the string "true".
    let isVideo: Bool = {
      if let b = dict["is_video"] as? Bool { return b }
      if let s = dict["is_video"] as? String { return s == "true" || s == "1" }
      if let b = dict["isVideo"] as? Bool { return b }
      return false
    }()

    let data = flutter_callkit_incoming.Data(
      id: callId,
      nameCaller: callerName,
      handle: callerHandle,
      type: isVideo ? 1 : 0
    )
    // Pass through useful extras so the Flutter side can resolve avatars
    // / conversation context once the user accepts.
    data.extra = [
      "call_id": callId,
      "caller_id": callerHandle,
      "caller_name": callerName,
      "caller_image": (dict["caller_image"] as? String) ?? "",
      "is_video": isVideo,
      "conversation_id": (dict["conversation_id"] as? String) ?? "",
    ]

    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.showCallkitIncoming(
      data, fromPushKit: true
    ) {
      completion()
    }
  }

  // ── CallkitIncomingAppDelegate stubs ───────────────────────────────────────
  // The Flutter side handles accept/decline/end through the plugin's event
  // stream — we don't need extra HTTP calls here. Required to satisfy the
  // protocol; otherwise the plugin can't route call lifecycle events.

  func onAccept(_ call: Call, _ action: CXAnswerCallAction) { action.fulfill() }
  func onDecline(_ call: Call, _ action: CXEndCallAction)   { action.fulfill() }
  func onEnd(_ call: Call, _ action: CXEndCallAction)       { action.fulfill() }
  func onTimeOut(_ call: Call) {}
  func didActivateAudioSession(_ audioSession: AVAudioSession) {}
  func didDeactivateAudioSession(_ audioSession: AVAudioSession) {}

  // ── APNs token recibido de Apple ────────────────────────────────────────────
  // IMPORTANT: we MUST call super so the Firebase swizzler still receives the
  // raw Data form of the token. Without this, FirebaseMessaging.getAPNSToken()
  // returns nil and getToken() never resolves an FCM token on iOS — which is
  // exactly the failure mode where "push doesn't arrive on iOS".
  override func application(
    _ application: UIApplication,
    // `Foundation.Data` (not `flutter_callkit_incoming.Data`) — Swift can't
    // resolve the bare name now that the plugin imports its own `Data`
    // type into the global namespace. This is the APNs token blob.
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Foundation.Data
  ) {
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)

    let tokenString = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
    cachedApnsToken = tokenString

    // Forward to Flutter for the legacy direct-APNs path (kept for parity).
    apnsChannel?.invokeMethod("onToken", arguments: tokenString)
    print("✅ APNs token registered (\(tokenString.prefix(8))...)")
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
    print("⚠️ APNs registration failed: \(error.localizedDescription)")
  }

  // ── Notification banner taps (APNs Direct path) ────────────────────────────
  // When a push delivered via api.push.apple.com (services/apns_service.py)
  // shows a banner and the user taps it, iOS calls this. We extract the
  // userInfo payload and forward it to Flutter so NotificationRouter can
  // navigate to the originating resource (booking/chat/lead/etc).
  //
  // FCM-delivered pushes also flow through here, but
  // FirebaseMessaging.onMessageOpenedApp already covers those on the Dart
  // side — duplicating is harmless because the router is idempotent on
  // the destination route. We always call completionHandler so iOS doesn't
  // mark us as unresponsive.
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let userInfo = response.notification.request.content.userInfo
    let payload = Self.flatten(userInfo)
    if !payload.isEmpty {
      // ALWAYS stash a copy. iOS may call this during a cold start: the
      // FlutterMethodChannel object exists (we created it in
      // didFinishLaunchingWithOptions) but the Dart side hasn't yet mounted
      // its setMethodCallHandler. invokeMethod in that window is dropped on
      // the floor with no error and the user lands on the home screen.
      // Stashing means the next consumePendingTap() from Dart drains it.
      pendingTapPayload = payload
      // Best-effort live-path: if Dart is already up and the handler is
      // mounted, this delivers the tap before the next post-frame drain.
      // Both paths together means we handle every state: foreground, warm
      // background, and cold-start launch-from-tap.
      apnsChannel?.invokeMethod("onTap", arguments: payload)
    }
    super.userNotificationCenter(
      center,
      didReceive: response,
      withCompletionHandler: completionHandler
    )
  }

  /// Flattens an APNs/FCM userInfo dict into [String: Any] suitable for
  /// the platform channel. iOS hands us an [AnyHashable: Any]; the channel
  /// codec only knows about String keys, so we coerce.
  ///
  /// Importante: iOS a veces consume `aps.category` (UN Notification
  /// Categories) y NO lo replica al root del payload. Si el backend solo
  /// lo puso dentro de `aps`, el router de Flutter no recibe `category`
  /// y el push de chat termina en /chats en vez de /chats/{id}. Para
  /// blindar este caso, si encontramos `aps.category` lo elevamos al
  /// root (a menos que ya haya uno en el root).
  private static func flatten(_ userInfo: [AnyHashable: Any]) -> [String: Any] {
    var out: [String: Any] = [:]
    var apsCategory: String?
    for (k, v) in userInfo {
      guard let key = k as? String else { continue }
      if key == "aps" {
        // Extraer category del bloque aps si existe
        if let aps = v as? [String: Any], let cat = aps["category"] as? String {
          apsCategory = cat
        }
        continue
      }
      out[key] = v
    }
    // Promover aps.category al root si no hay category propia o si la
    // que vino está vacía/null/default.
    if let cat = apsCategory {
      let existing = (out["category"] as? String)?.lowercased() ?? ""
      if existing.isEmpty || existing == "null" || existing == "default" {
        out["category"] = cat
      }
    }
    return out
  }
}
