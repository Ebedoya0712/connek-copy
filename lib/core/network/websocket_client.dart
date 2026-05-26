import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/config/api_config.dart';

final maxVSocketsProvider = Provider<MaxVSocketsClient>((ref) {
  final client = MaxVSocketsClient();
  ref.onDispose(client.dispose);
  return client;
});

class MaxVSocketsClient {
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  DateTime? _lastMessageTime;

  final Map<String, Completer<Map<String, dynamic>>> _completers = {};
  int _requestIdCounter = 0;

  final StreamController<Map<String, dynamic>> _messageController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get messageStream => _messageController.stream;

  /// Emits true on successful (re)connect and false on disconnect. Listeners
  /// (e.g. TasksProvider) use the rising edge to re-sync state from the DB
  /// since events that fired while the socket was down are lost.
  final StreamController<bool> _connectionStateController =
      StreamController<bool>.broadcast();

  Stream<bool> get connectionStateStream => _connectionStateController.stream;

  bool _isConnected = false;
  bool _connecting = false;
  int _reconnectAttempts = 0;
  // Capped exponential backoff: 3s, 6s, 12s, 24s, 30s (max). Reconnect loops
  // forever — Doze / network drops on Android can outlast any fixed cap, and
  // the only safe behavior is to keep trying until the user signs out.
  static const Duration _maxBackoff = Duration(seconds: 30);

  /// True only after the WebSocket handshake has been confirmed.
  bool get isConnected => _isConnected;

  String? _currentClientId;

  MaxVSocketsClient() {
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) connect(user.id);

    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final session = data.session;
      if (session != null) {
        if (_currentClientId != session.user.id) connect(session.user.id);
      } else {
        disconnect();
      }
    });

    // When the device regains connectivity (wifi back, plane mode off, cell
    // tower hand-off) reconnect immediately instead of waiting for the next
    // backoff slot — otherwise the user can stare at a stale screen for up to
    // 30 seconds after their network comes back.
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final hasNetwork = results.any((r) => r != ConnectivityResult.none);
      if (!hasNetwork) return;
      if (_currentClientId == null) return;
      if (_isConnected || _connecting) return;
      debugPrint('📶 [Max-V-Sockets] Connectivity restored — forcing reconnect');
      forceReconnect();
    });
  }

  void connect(String clientId) {
    if (_isConnected || _connecting) return;
    _connecting = true;
    _currentClientId = clientId;
    _connectAsync(clientId);
  }

  Future<void> _connectAsync(String clientId) async {
    // Use the same base URL as the rest of the app
    final baseUrl = ApiConfig.baseUrl;
    final wsUrl = baseUrl
        .replaceFirst('https://', 'wss://')
        .replaceFirst('http://', 'ws://');
    final uri = Uri.parse('$wsUrl/max-v-sockets/ws/$clientId');

    debugPrint('🔌 [Max-V-Sockets] Connecting to $uri');

    WebSocketChannel? channel;
    try {
      channel = WebSocketChannel.connect(uri);

      // Wait for the actual handshake — prevents false "connected" state
      await channel.ready.timeout(const Duration(seconds: 10));

      // Abort if disconnect() was called while we were waiting
      if (_currentClientId == null || _currentClientId != clientId) {
        channel.sink.close();
        _connecting = false;
        return;
      }

      _channel = channel;
      _isConnected = true;
      _connecting = false;
      _reconnectAttempts = 0;
      if (!_connectionStateController.isClosed) {
        _connectionStateController.add(true);
      }
      _startHeartbeat();
      debugPrint('✅ [Max-V-Sockets] Connected: $uri');

      _subscription = _channel!.stream.listen(
        (message) {
          _lastMessageTime = DateTime.now();
          _onMessage(message);
        },
        onDone: () {
          debugPrint('🔌 [Max-V-Sockets] Connection closed. Reconnecting...');
          _scheduleReconnect();
        },
        onError: (error) {
          debugPrint('🔴 [Max-V-Sockets] Connection error: $error');
          _scheduleReconnect();
        },
        cancelOnError: true,
      );
    } catch (e) {
      debugPrint('🔴 [Max-V-Sockets] Connection failed: $e');
      _connecting = false;
      channel?.sink.close();
      _reconnectAttempts++;
      _reconnectTimer?.cancel();
      final delay = _backoffFor(_reconnectAttempts);
      debugPrint('🔁 [Max-V-Sockets] Retry in ${delay.inSeconds}s '
          '(attempt $_reconnectAttempts)');
      _reconnectTimer = Timer(delay, () {
        if (_currentClientId != null) connect(_currentClientId!);
      });
    }
  }

  Duration _backoffFor(int attempt) {
    final seconds = 3 * (1 << (attempt - 1).clamp(0, 5));
    return seconds >= _maxBackoff.inSeconds
        ? _maxBackoff
        : Duration(seconds: seconds);
  }

  void _onMessage(dynamic raw) {
    try {
      final data = jsonDecode(raw as String) as Map<String, dynamic>;

      if (data['type'] == 'pong') return;

      if (data['type'] == 'rpc_response') {
        final requestId = data['request_id'] as String?;
        if (requestId != null && _completers.containsKey(requestId)) {
          _completers[requestId]!.complete(data);
          _completers.remove(requestId);
        }
        return;
      }

      _messageController.add(data);
    } catch (e) {
      debugPrint('⚠️ [Max-V-Sockets] Error decoding message: $e');
    }
  }

  /// Sends an RPC action and waits for the response.
  Future<Map<String, dynamic>> sendRpc(
    String action,
    Map<String, dynamic> payload,
  ) async {
    if (!_isConnected || _channel == null) {
      throw Exception('Not connected to max-v-sockets');
    }

    final requestId = (++_requestIdCounter).toString();
    final completer = Completer<Map<String, dynamic>>();
    _completers[requestId] = completer;

    try {
      _channel!.sink.add(jsonEncode({
        'type': 'rpc',
        'request_id': requestId,
        'action': action,
        'payload': payload,
      }));
    } catch (e) {
      _completers.remove(requestId);
      rethrow;
    }

    return completer.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        _completers.remove(requestId);
        throw TimeoutException('RPC timed out: $action');
      },
    );
  }

  void send(Map<String, dynamic> data) {
    if (_isConnected && _channel != null) {
      _channel!.sink.add(jsonEncode(data));
    } else {
      debugPrint('⚠️ [Max-V-Sockets] Cannot send — not connected.');
    }
  }

  void _startHeartbeat() {
    _pingTimer?.cancel();
    _lastMessageTime = DateTime.now();
    _pingTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      if (!_isConnected) return;

      // If we haven't received ANY message (including pongs) in the last 35 seconds,
      // the connection is dead (half-open).
      if (_lastMessageTime != null &&
          DateTime.now().difference(_lastMessageTime!).inSeconds > 35) {
        debugPrint('⚠️ [Max-V-Sockets] Heartbeat timeout. Connection dead.');
        forceReconnect();
        return;
      }

      try {
        _channel?.sink.add(jsonEncode({'type': 'ping'}));
      } catch (_) {
        forceReconnect();
      }
    });
  }

  void _scheduleReconnect() {
    final wasConnected = _isConnected;
    _isConnected = false;
    _connecting = false;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();

    // Cancel subscription BEFORE closing channel so onDone doesn't fire again
    _subscription?.cancel();
    _subscription = null;

    final old = _channel;
    _channel = null;
    old?.sink.close();

    // Reject all pending RPCs immediately so callers fall back to HTTP.
    // CRITICAL: el error tiene que ser una `Exception` real — si se pasa
    // un `String`, el `on Exception catch` de `api_client._tryRpcRoute`
    // no lo captura y el error bubblea hasta el UI ("Error: Socket
    // disconnected" en el chat list) en lugar de caer al fallback HTTP.
    for (final c in _completers.values) {
      if (!c.isCompleted) {
        c.completeError(const SocketDisconnectedException('Socket disconnected'));
      }
    }
    _completers.clear();

    if (wasConnected && !_connectionStateController.isClosed) {
      _connectionStateController.add(false);
    }

    _reconnectAttempts++;
    final delay = _backoffFor(_reconnectAttempts);
    debugPrint('🔁 [Max-V-Sockets] Reconnect in ${delay.inSeconds}s '
        '(attempt $_reconnectAttempts)');
    _reconnectTimer = Timer(delay, () {
      if (_currentClientId != null) connect(_currentClientId!);
    });
  }

  /// Force an immediate reconnect — used when the OS resumes the app and we
  /// don't want to wait for the heartbeat to discover the socket died.
  void forceReconnect() {
    if (_currentClientId == null) return;
    debugPrint('🔁 [Max-V-Sockets] forceReconnect requested');
    _reconnectAttempts = 0;
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _subscription?.cancel();
    _subscription = null;
    final old = _channel;
    _channel = null;
    old?.sink.close();
    _isConnected = false;
    _connecting = false;
    connect(_currentClientId!);
  }

  void disconnect() {
    final wasConnected = _isConnected;
    _isConnected = false;
    _connecting = false;
    _currentClientId = null;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    if (wasConnected && !_connectionStateController.isClosed) {
      _connectionStateController.add(false);
    }

    _subscription?.cancel();
    _subscription = null;

    for (final c in _completers.values) {
      if (!c.isCompleted) {
        c.completeError(
          const SocketDisconnectedException('Socket disconnected manually'),
        );
      }
    }
    _completers.clear();

    _channel?.sink.close();
    _channel = null;
    debugPrint('🔌 [Max-V-Sockets] Disconnected.');
  }

  void dispose() {
    _connectivitySub?.cancel();
    _connectivitySub = null;
    disconnect();
    _messageController.close();
    _connectionStateController.close();
  }
}

/// Lanzada cuando una RPC pendiente se cancela por desconexión del socket.
/// `api_client._tryRpcRoute` la captura en su `on Exception catch` y cae
/// al fallback HTTP — antes era un `String` y se filtraba al UI.
class SocketDisconnectedException implements Exception {
  final String message;
  const SocketDisconnectedException(this.message);

  @override
  String toString() => 'SocketDisconnectedException: $message';
}
