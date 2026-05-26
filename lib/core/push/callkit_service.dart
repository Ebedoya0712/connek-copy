import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/android_params.dart';
import 'package:flutter_callkit_incoming/entities/call_event.dart';
import 'package:flutter_callkit_incoming/entities/call_kit_params.dart';
import 'package:flutter_callkit_incoming/entities/ios_params.dart';
import 'package:flutter_callkit_incoming/entities/notification_params.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:uuid/uuid.dart';

/// Thin wrapper around `flutter_callkit_incoming` that the rest of the app
/// (push handler, router) talks to. Keeps package-specific types out of the
/// call sites.
class CallkitService {
  CallkitService._();
  static final CallkitService instance = CallkitService._();

  StreamSubscription<CallEvent?>? _eventsSub;

  /// Fires each time the user accepts an incoming call via the native UI.
  /// Subscribers decide what to do (navigate to /call/:id, notify backend, …).
  final StreamController<CallkitAccepted> _acceptedCtrl =
      StreamController.broadcast();
  Stream<CallkitAccepted> get onAccepted => _acceptedCtrl.stream;

  /// Fires when the user rejects or times out — subscribers can notify the
  /// caller via Supabase broadcast / backend.
  final StreamController<CallkitRejected> _rejectedCtrl =
      StreamController.broadcast();
  Stream<CallkitRejected> get onRejected => _rejectedCtrl.stream;

  bool _initialized = false;

  /// Call IDs we ourselves dismissed via [endCall] / [endAll]. The plugin
  /// reports a programmatic endCall as `Event.actionCallDecline` /
  /// `actionCallEnded` exactly like a user-tap, so without this set we'd
  /// fire `onRejected` (and the listener would broadcast a "hangup" to the
  /// caller) right after a successful accept — killing the call seconds
  /// after the receiver answered. We add the callId before calling the
  /// plugin's endCall and consume it inside [_handleEvent].
  final Set<String> _suppressNextEndedFor = <String>{};

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    // flutter_callkit_incoming has no web implementation. Calling
    // any of its methods on Chrome throws MissingPluginException
    // — that was making the in-app overlay never wire up because
    // the listener constructor crashed before completing. Skip the
    // native hook on web; the Flutter-side _FullscreenIncomingCall
    // overlay is the primary UI on web anyway.
    if (kIsWeb) {
      debugPrint('[CallkitService] web detected — skipping native init');
      return;
    }
    _eventsSub = FlutterCallkitIncoming.onEvent.listen(_handleEvent);
  }

  Future<void> dispose() async {
    await _eventsSub?.cancel();
    _eventsSub = null;
    await _acceptedCtrl.close();
    await _rejectedCtrl.close();
    _initialized = false;
  }

  /// Show the native incoming-call UI. `callId` should be the same id the
  /// WebRTC room uses so we can dial into the same session on accept.
  Future<void> showIncoming({
    required String callId,
    required String callerName,
    required bool isVideo,
    String? callerImage,
    int? callerId,
    int? conversationId,
  }) async {
    // No native plugin on web → no-op. The in-app overlay handles
    // everything. iOS/Android continue to use the platform UI.
    if (kIsWeb) return;
    // CallKit needs a stable UUID. We derive it from the callId so repeated
    // showIncoming calls (FCM duplicates) replace rather than stack.
    final uuid = _uuidFromCallId(callId);

    final params = CallKitParams(
      id: uuid,
      nameCaller: callerName,
      appName: 'Connek',
      avatar: callerImage,
      handle: callerId?.toString() ?? '',
      type: isVideo ? 1 : 0,
      duration: 45000,
      textAccept: 'Contestar',
      textDecline: 'Rechazar',
      missedCallNotification: const NotificationParams(
        showNotification: true,
        isShowCallback: false,
        subtitle: 'Llamada perdida',
      ),
      extra: {
        'call_id': callId,
        'is_video': isVideo,
        'caller_id': callerId,
        'caller_name': callerName,
        'caller_image': callerImage,
        'conversation_id': conversationId,
      },
      android: const AndroidParams(
        // false → flutter_callkit_incoming uses its built-in full-screen
        // incoming-call activity (the WhatsApp/Telegram-style takeover with
        // big Contestar/Rechazar buttons) instead of just a heads-up banner.
        // With `true` users only saw a small notification at the top of the
        // screen and complained that there was nothing to tap.
        isCustomNotification: false,
        // Show the full-screen UI even when the phone is locked, so the
        // receiver doesn't have to unlock to answer.
        isShowFullLockedScreen: true,
        // Marks the caller as a high-priority Person so the system doesn't
        // dim the notification under "less important" rules.
        isImportant: true,
        isShowLogo: false,
        ringtonePath: 'system_ringtone_default',
        backgroundColor: '#0B5FFF',
        actionColor: '#4CAF50',
        textColor: '#FFFFFF',
        incomingCallNotificationChannelName: 'Llamadas entrantes',
        missedCallNotificationChannelName: 'Llamadas perdidas',
      ),
      ios: const IOSParams(
        iconName: 'CallKitLogo',
        handleType: 'generic',
        supportsVideo: true,
        maximumCallGroups: 1,
        maximumCallsPerCallGroup: 1,
        audioSessionMode: 'default',
        audioSessionActive: true,
        audioSessionPreferredSampleRate: 44100.0,
        audioSessionPreferredIOBufferDuration: 0.005,
        supportsDTMF: false,
        supportsHolding: false,
        supportsGrouping: false,
        supportsUngrouping: false,
        ringtonePath: 'system_ringtone_default',
      ),
    );

    await FlutterCallkitIncoming.showCallkitIncoming(params);
  }

  /// End/clear any active CallKit UI for [callId].
  Future<void> endCall(String callId) async {
    if (kIsWeb) return; // no native plugin on web
    final uuid = _uuidFromCallId(callId);
    // Mark this UUID as "we are dismissing it ourselves" so the
    // synthetic Event.actionCallDecline / actionCallEnded the plugin
    // emits afterwards doesn't get bubbled to onRejected (which would
    // broadcast a spurious hangup to the caller).
    _suppressNextEndedFor.add(uuid);
    try {
      await FlutterCallkitIncoming.endCall(uuid);
    } catch (e) {
      debugPrint('[CallkitService] endCall($callId) failed: $e');
      _suppressNextEndedFor.remove(uuid);
    }
  }

  /// End every CallKit UI currently showing.
  Future<void> endAll() async {
    if (kIsWeb) return; // no native plugin on web
    try {
      await FlutterCallkitIncoming.endAllCalls();
    } catch (e) {
      debugPrint('[CallkitService] endAllCalls failed: $e');
    }
  }

  void _handleEvent(CallEvent? event) {
    if (event == null) return;
    final data = Map<String, dynamic>.from(event.body ?? {});
    final extra = Map<String, dynamic>.from(
      (data['extra'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
    final callId =
        (extra['call_id'] ?? data['id'] ?? '').toString();
    if (callId.isEmpty) return;
    final uuid = data['id']?.toString() ?? _uuidFromCallId(callId);

    switch (event.event) {
      case Event.actionCallAccept:
        // The user really tapped accept. Forget any pending suppression
        // for this UUID so we still react to a genuine post-accept end.
        _suppressNextEndedFor.remove(uuid);
        _acceptedCtrl.add(CallkitAccepted(
          callId: callId,
          callerName: extra['caller_name'] as String? ?? '',
          callerImage: extra['caller_image'] as String?,
          callerId: (extra['caller_id'] as num?)?.toInt(),
          isVideo: extra['is_video'] == true,
          conversationId: (extra['conversation_id'] as num?)?.toInt(),
        ));
        break;
      case Event.actionCallDecline:
      case Event.actionCallEnded:
      case Event.actionCallTimeout:
        // If this end-event was caused by our own endCall(uuid) (i.e.
        // the in-app code dismissed the CallKit UI after the user
        // already accepted), skip firing onRejected — otherwise the
        // main.dart listener broadcasts a hangup to the caller and the
        // call dies right after connecting.
        if (_suppressNextEndedFor.remove(uuid)) {
          debugPrint('[CallkitService] suppressed self-triggered '
              '${event.event} for $callId');
          break;
        }
        _rejectedCtrl.add(CallkitRejected(
          callId: callId,
          reason: event.event.toString(),
        ));
        break;
      default:
        break;
    }
  }

  /// flutter_callkit_incoming expects a proper UUID. We derive a stable one
  /// from the callId so reopening the same call doesn't stack UIs.
  static String _uuidFromCallId(String callId) {
    // Uuid v5 needs a namespace — use a fixed one derived from our bundle id.
    const namespace = '6ba7b810-9dad-11d1-80b4-00c04fd430c8'; // DNS namespace
    return const Uuid().v5(namespace, callId);
  }
}

class CallkitAccepted {
  const CallkitAccepted({
    required this.callId,
    required this.callerName,
    required this.isVideo,
    this.callerImage,
    this.callerId,
    this.conversationId,
  });

  final String callId;
  final String callerName;
  final String? callerImage;
  final int? callerId;
  final bool isVideo;
  final int? conversationId;
}

class CallkitRejected {
  const CallkitRejected({required this.callId, required this.reason});
  final String callId;
  final String reason;
}
