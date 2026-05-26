import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:connek_frontend/core/config/api_config.dart';
import 'package:connek_frontend/core/services/connectivity_service.dart';
import 'package:connek_frontend/core/services/offline_queue_service.dart';
import 'package:connek_frontend/core/network/websocket_client.dart';
import 'package:connek_frontend/features/auth/services/auth_service.dart';

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(ref));

class _RpcFallback {}

class ApiClient {
  final Ref ref;
  final String baseUrl;

  /// Completes when the backend health-check succeeds (or gives up after 35s).
  /// All API calls await this before making their first attempt so that Heroku
  /// eco dynos have time to wake from sleep before real data requests run.
  late final Future<void> _backendReady;

  ApiClient(this.ref) : baseUrl = ApiConfig.baseUrl {
    debugPrint('🌐 ApiClient initialized with baseUrl: $baseUrl');
    _backendReady = _warmupBackend();
    _initSync();
  }

  // base URL resolution logic moved to ApiConfig for consistency

  void _log(String message) => debugPrint(message);

  void _initSync() {
    ref.listen(connectivityServiceProvider, (previous, next) {
      if (next == ConnectivityStatus.online) {
        _log('🌐 Back online! Triggering background sync...');
        syncQueue();
      }
    });
  }

  /// Pings /health until the dyno responds (up to 15 s).
  /// Eco dynos sleep after 30 min of inactivity and need ~10-15 s to wake.
  Future<void> _warmupBackend() async {
    const maxWait = Duration(seconds: 15);
    final deadline = DateTime.now().add(maxWait);

    while (DateTime.now().isBefore(deadline)) {
      try {
        await http
            .get(Uri.parse('$baseUrl/health'))
            .timeout(const Duration(seconds: 5));
        _log('✅ Backend ready (dyno warm)');
        return;
      } catch (_) {
        // Dyno not ready yet — brief pause then retry
        await Future.delayed(const Duration(seconds: 1));
      }
    }
    _log('⚠️ Backend warmup timed out — proceeding anyway');
  }

  Map<String, String> _convertFields(Map<String, dynamic> fields) {
    return fields.map((key, value) {
      if (value is List || value is Map) {
        return MapEntry(key, jsonEncode(value));
      }
      return MapEntry(key, value.toString());
    });
  }

  Future<void> syncQueue() async {
    // On Flutter Web, hot-reload can leave Riverpod's top-level provider
    // symbol pointing to a stale JS interop object — `ref.read` then throws
    // a TypeError ("LegacyJavaScriptObject is not a subtype of ProviderBase").
    // That exception used to cascade through the connectivity listener and
    // bring down HeroControllerScope, leaving the chat list blank even though
    // the API had returned the data. Catch it here so syncQueue silently
    // skips on a stale provider instead of crashing the widget tree.
    final OfflineQueueService queueService;
    try {
      queueService = ref.read(offlineQueueServiceProvider);
    } catch (e) {
      _log('⚠️ syncQueue: offlineQueueServiceProvider unavailable, skipping ($e)');
      return;
    }
    final queue = await queueService.getQueue();
    if (queue.isEmpty) return;

    _log('🔄 Syncing ${queue.length} queued requests...');
    for (final request in queue) {
      try {
        await _dispatchRequest(
          request.method,
          request.endpoint,
          request.body,
          extraHeaders: request.extraHeaders,
        );
        await queueService.removeFromQueue(request);
        _log('✅ Synced: ${request.method} ${request.endpoint}');
      } catch (e) {
        _log('❌ Failed to sync: ${request.method} ${request.endpoint} - $e');
      }
    }
  }

  Future<dynamic> _dispatchRequest(
    String method,
    String endpoint,
    Map<String, dynamic>? body, {
    Map<String, String>? extraHeaders,
  }) async {
    switch (method) {
      case 'POST':
        return post(
          endpoint,
          body: body,
          bypassQueue: true,
          extraHeaders: extraHeaders,
        );
      case 'PUT':
        return put(endpoint, body: body, bypassQueue: true);
      case 'PATCH':
        return patch(endpoint, body: body, bypassQueue: true);
      case 'DELETE':
        return delete(endpoint, body: body, bypassQueue: true);
      default:
        throw Exception('Unsupported sync method: $method');
    }
  }

  /// Headers para cada request. El token de auth se delega a
  /// [AuthService.currentToken] — esta capa NO conoce Supabase.
  /// Si AuthService devuelve `null` (sesión cerrada o expirada sin
  /// poder refrescar), enviamos la request sin Authorization y el
  /// backend responde 401 que `_processResponse` mapea a la UI.
  Future<Map<String, String>> _getHeaders({bool isMultipart = false}) async {
    final token = await ref.read(authServiceProvider).currentToken();
    return {
      if (!isMultipart) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Future<dynamic> _tryRpcRoute(
    String method,
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? extraHeaders,
  }) async {
    final sockets = ref.read(maxVSocketsProvider);
    if (!sockets.isConnected) return _RpcFallback();

    try {
      final headers = await _getHeaders();
      if (extraHeaders != null) headers.addAll(extraHeaders);

      // Build the full endpoint with query parameters.
      // Always use Uri.splitQueryString + Uri.replace to avoid double-encoding
      // when the endpoint already contains embedded query params.
      final String fullEndpoint;
      if (queryParameters != null && queryParameters.isNotEmpty) {
        final baseUri = Uri.parse(endpoint);
        final merged = <String, String>{
          ...baseUri.queryParameters,
          ...queryParameters.map((k, v) => MapEntry(k, v?.toString() ?? '')),
        };
        fullEndpoint = baseUri.replace(queryParameters: merged).toString();
      } else {
        fullEndpoint = endpoint;
      }

      _log('🚀 API $method (vía RPC): $fullEndpoint');

      final result = await sockets.sendRpc('universal_api', {
        'method': method,
        'endpoint': fullEndpoint,
        'headers': headers,
        if (body != null) 'body': body,
      });

      // The backend includes the real HTTP status code in its RPC response.
      // Mirror the same error-handling logic as _processResponse() so callers
      // always get identical behaviour regardless of which transport was used.
      final httpStatus = result['http_status'] as int?;

      if (result['status'] == 'success') {
        return result['data'];
      } else {
        final errorMsg = result['error']?.toString() ?? 'API Error (WebSocket)';
        if (httpStatus == 401) {
          throw Exception('Sesión expirada. Por favor vuelve a iniciar sesión.');
        }
        if (httpStatus == 503) {
          throw Exception('El servidor está temporalmente fuera de servicio (503). Reintentando...');
        }
        throw Exception(errorMsg);
      }
    } on TimeoutException {
      _log('⏱️ API $method RPC timeout ($endpoint) → fallback HTTP');
      return _RpcFallback();
    } catch (e) {
      // Captura amplia (no sólo `on Exception`) porque el legacy
      // `completeError(String)` y otros throws non-Exception se
      // escapaban de `on Exception` y bubblean al UI. Mantenemos la
      // lista de errores "reales" que sí deben rethrow para que el
      // UI los muestre como mensaje del backend.
      final msg = e.toString();
      if (msg.contains('Sesión expirada') ||
          msg.contains('fuera de servicio') ||
          msg.contains('API Error')) {
        rethrow;
      }
      _log('⚠️ RPC fallido ($endpoint) → fallback HTTP: $msg');
      return _RpcFallback();
    }
  }

  Future<dynamic> get(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
  }) async {
    final baseUri = Uri.parse('$baseUrl$endpoint');
    final mergedParams = <String, String>{...baseUri.queryParameters};
    if (queryParameters != null) {
      queryParameters.forEach((key, value) {
        if (value == null) return;
        mergedParams[key] = value.toString();
      });
    }
    final url = mergedParams.isEmpty
        ? baseUri
        : baseUri.replace(queryParameters: mergedParams);

    // [New] Try extreme speed RPC WebSocket path first
    final rpcResult = await _tryRpcRoute('GET', endpoint, queryParameters: queryParameters);
    if (rpcResult is! _RpcFallback) return rpcResult;

    // Don't block on warmup — just fire the request immediately.
    // If backend is cold, the request will fail and we retry once.
    const maxAttempts = 2;
    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final headers = await _getHeaders();
        // if (attempt == 1) _log('GET: $url');

        final response = await http
            .get(url, headers: headers)
            .timeout(const Duration(seconds: 12));
        return _processResponse(response, method: 'GET', endpoint: endpoint);
      } on TimeoutException {
        _log('⏱️ API GET Timeout ($endpoint)');
        throw Exception(
          'La solicitud tardó demasiado (GET $endpoint). Verifica tu conexión.',
        );
      } catch (e) {
        final isColdStart = e.toString().contains('Failed to fetch') ||
            e.toString().contains('ClientException');
        if (isColdStart && attempt < maxAttempts) {
          _log('🔄 API GET retry ($endpoint) after cold-start error');
          await Future.delayed(const Duration(milliseconds: 500));
          continue;
        }
        _log('❌ API GET Error ($endpoint): $e');
        rethrow;
      }
    }
    throw Exception('GET $endpoint: max retries exceeded');
  }

  Future<dynamic> post(
    String endpoint, {
    Map<String, dynamic>? body,
    bool bypassQueue = false,
    Duration timeout = const Duration(seconds: 30),
    Map<String, String>? extraHeaders,
  }) async {
    if (!bypassQueue &&
        ref.read(connectivityServiceProvider) == ConnectivityStatus.offline) {
      await ref
          .read(offlineQueueServiceProvider)
          .queueRequest('POST', endpoint, body, extraHeaders: extraHeaders);
      return {
        'success': true,
        'queued': true,
        'message': 'Petición en cola (Offline)',
      };
    }

    final rpcResult = await _tryRpcRoute(
      'POST',
      endpoint,
      body: body,
      extraHeaders: extraHeaders,
    );
    if (rpcResult is! _RpcFallback) return rpcResult;

    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final headers = await _getHeaders();
      if (extraHeaders != null) headers.addAll(extraHeaders);
      _log('🚀 API POST: $url');
      final encodedBody = body != null ? json.encode(body) : null;
      final response = await http
          .post(url, headers: headers, body: encodedBody)
          .timeout(timeout);
      return _processResponse(response, method: 'POST', endpoint: endpoint);
    } on TimeoutException {
      _log('⏱️ API POST Timeout ($endpoint)');
      throw Exception(
        'La solicitud tardó demasiado (POST $endpoint). Verifica tu conexión.',
      );
    } catch (e) {
      if (!bypassQueue &&
          (e.toString().contains('SocketException') ||
              e.toString().contains('Network is unreachable'))) {
        await ref
            .read(offlineQueueServiceProvider)
            .queueRequest('POST', endpoint, body, extraHeaders: extraHeaders);
        return {
          'success': true,
          'queued': true,
          'message': 'Petición en cola (Error de red)',
        };
      }
      _log('❌ API POST Error ($endpoint): $e');
      rethrow;
    }
  }

  Future<dynamic> put(
    String endpoint, {
    Map<String, dynamic>? body,
    bool bypassQueue = false,
  }) async {
    if (!bypassQueue &&
        ref.read(connectivityServiceProvider) == ConnectivityStatus.offline) {
      await ref
          .read(offlineQueueServiceProvider)
          .queueRequest('PUT', endpoint, body);
      return {
        'success': true,
        'queued': true,
        'message': 'Petición en cola (Offline)',
      };
    }
    
    final rpcResult = await _tryRpcRoute('PUT', endpoint, body: body);
    if (rpcResult is! _RpcFallback) return rpcResult;
    
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final headers = await _getHeaders();
      _log('🚀 API PUT: $url');
      final response = await http
          .put(
            url,
            headers: headers,
            body: body != null ? json.encode(body) : null,
          )
          .timeout(const Duration(seconds: 30));
      return _processResponse(response, method: 'PUT', endpoint: endpoint);
    } on TimeoutException {
      _log('⏱️ API PUT Timeout ($endpoint)');
      throw Exception(
        'La solicitud tardó demasiado (PUT $endpoint). Verifica tu conexión.',
      );
    } catch (e) {
      if (!bypassQueue &&
          (e.toString().contains('SocketException') ||
              e.toString().contains('Network is unreachable'))) {
        await ref
            .read(offlineQueueServiceProvider)
            .queueRequest('PUT', endpoint, body);
        return {
          'success': true,
          'queued': true,
          'message': 'Petición en cola (Error de red)',
        };
      }
      _log('❌ API PUT Error ($endpoint): $e');
      rethrow;
    }
  }

  Future<dynamic> patch(
    String endpoint, {
    Map<String, dynamic>? body,
    bool bypassQueue = false,
  }) async {
    if (!bypassQueue &&
        ref.read(connectivityServiceProvider) == ConnectivityStatus.offline) {
      await ref
          .read(offlineQueueServiceProvider)
          .queueRequest('PATCH', endpoint, body);
      return {
        'success': true,
        'queued': true,
        'message': 'Petición en cola (Offline)',
      };
    }
    
    final rpcResult = await _tryRpcRoute('PATCH', endpoint, body: body);
    if (rpcResult is! _RpcFallback) return rpcResult;
    
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final headers = await _getHeaders();
      _log('🚀 API PATCH: $url');
      final encodedBody = body != null ? json.encode(body) : null;
      final response = await http
          .patch(url, headers: headers, body: encodedBody)
          .timeout(const Duration(seconds: 30));
      return _processResponse(response, method: 'PATCH', endpoint: endpoint);
    } on TimeoutException {
      _log('⏱️ API PATCH Timeout ($endpoint)');
      throw Exception(
        'La solicitud tardó demasiado (PATCH $endpoint). Verifica tu conexión.',
      );
    } catch (e) {
      if (!bypassQueue &&
          (e.toString().contains('SocketException') ||
              e.toString().contains('Network is unreachable'))) {
        await ref
            .read(offlineQueueServiceProvider)
            .queueRequest('PATCH', endpoint, body);
        return {
          'success': true,
          'queued': true,
          'message': 'Petición en cola (Error de red)',
        };
      }
      _log('❌ API PATCH Error ($endpoint): $e');
      rethrow;
    }
  }

  Future<dynamic> delete(
    String endpoint, {
    Map<String, dynamic>? body,
    bool bypassQueue = false,
    Map<String, String>? extraHeaders,
  }) async {
    if (!bypassQueue &&
        ref.read(connectivityServiceProvider) == ConnectivityStatus.offline) {
      await ref
          .read(offlineQueueServiceProvider)
          .queueRequest('DELETE', endpoint, body);
      return {
        'success': true,
        'queued': true,
        'message': 'Petición en cola (Offline)',
      };
    }

    final rpcResult = await _tryRpcRoute('DELETE', endpoint, body: body);
    if (rpcResult is! _RpcFallback) return rpcResult;

    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final headers = await _getHeaders();
      if (extraHeaders != null) headers.addAll(extraHeaders);
      _log('🚀 API DELETE: $url');
      final response = await http
          .delete(
            url,
            headers: headers,
            body: body != null ? json.encode(body) : null,
          )
          .timeout(const Duration(seconds: 30));
      return _processResponse(response, method: 'DELETE', endpoint: endpoint);
    } on TimeoutException {
      _log('⏱️ API DELETE Timeout ($endpoint)');
      throw Exception(
        'La solicitud tardó demasiado (DELETE $endpoint). Verifica tu conexión.',
      );
    } catch (e) {
      if (!bypassQueue &&
          (e.toString().contains('SocketException') ||
              e.toString().contains('Network is unreachable'))) {
        await ref
            .read(offlineQueueServiceProvider)
            .queueRequest('DELETE', endpoint, body);
        return {
          'success': true,
          'queued': true,
          'message': 'Petición en cola (Error de red)',
        };
      }
      _log('❌ API DELETE Error ($endpoint): $e');
      rethrow;
    }
  }

  Future<dynamic> postForm(
    String endpoint, {
    Map<String, dynamic>? fields,
    List<http.MultipartFile>? files,
    Map<String, String>? extraHeaders,
  }) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final headers = await _getHeaders(isMultipart: true);
      if (extraHeaders != null) headers.addAll(extraHeaders);
      final request = http.MultipartRequest('POST', url);
      request.headers.addAll(headers);
      if (fields != null) {
        request.fields.addAll(_convertFields(fields));
      }
      if (files != null) {
        request.files.addAll(files);
      }
      _log('🚀 API POST Form: $url');
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 45),
      );
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(
        response,
        method: 'POST_FORM',
        endpoint: endpoint,
      );
    } on TimeoutException {
      _log('⏱️ API POST Form Timeout ($endpoint)');
      throw Exception(
        'La subida de archivos tardó demasiado (POST Form $endpoint).',
      );
    } catch (e) {
      _log('❌ API POST Form Error ($endpoint): $e');
      rethrow;
    }
  }

  Future<dynamic> putForm(
    String endpoint, {
    Map<String, dynamic>? fields,
    List<http.MultipartFile>? files,
  }) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final headers = await _getHeaders(isMultipart: true);
      final request = http.MultipartRequest('PUT', url);
      request.headers.addAll(headers);
      if (fields != null) {
        request.fields.addAll(_convertFields(fields));
      }
      if (files != null) {
        request.files.addAll(files);
      }
      _log('🚀 API PUT Form: $url');
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 45),
      );
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(response, method: 'PUT_FORM', endpoint: endpoint);
    } on TimeoutException {
      _log('⏱️ API PUT Form Timeout ($endpoint)');
      throw Exception(
        'La subida de archivos tardó demasiado (PUT Form $endpoint).',
      );
    } catch (e) {
      _log('❌ API PUT Form Error ($endpoint): $e');
      rethrow;
    }
  }

  Future<dynamic> patchForm(
    String endpoint, {
    Map<String, dynamic>? fields,
    List<http.MultipartFile>? files,
    Map<String, String>? extraHeaders,
  }) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final headers = await _getHeaders(isMultipart: true);
      if (extraHeaders != null) headers.addAll(extraHeaders);
      final request = http.MultipartRequest('PATCH', url);
      request.headers.addAll(headers);
      if (fields != null) {
        request.fields.addAll(_convertFields(fields));
      }
      if (files != null) {
        request.files.addAll(files);
      }
      _log('🚀 API PATCH Form: $url');
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 45),
      );
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(
        response,
        method: 'PATCH_FORM',
        endpoint: endpoint,
      );
    } on TimeoutException {
      _log('⏱️ API PATCH Form Timeout ($endpoint)');
      throw Exception(
        'La subida de archivos tardó demasiado (PATCH Form $endpoint).',
      );
    } catch (e) {
      _log('❌ API PATCH Form Error ($endpoint): $e');
      rethrow;
    }
  }

  Future<Uint8List> getBytes(String endpoint) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final headers = await _getHeaders();
      _log('GET Bytes: $url');
      final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 30));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.bodyBytes;
      }
      throw Exception('Error downloading bytes: ${response.statusCode}');
    } catch (e) {
      _log('❌ API GET Bytes Error: $e');
      throw Exception('API GET Bytes Error: $e');
    }
  }

  Future<dynamic> postUrlEncoded(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final token = await ref.read(authServiceProvider).currentToken();
      final headers = {
        'Content-Type': 'application/x-www-form-urlencoded',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      _log('🚀 API POST URL Encoded: $url');
      final response = await http
          .post(url, headers: headers, body: _convertFields(body))
          .timeout(const Duration(seconds: 30));
      return _processResponse(response);
    } catch (e) {
      _log('❌ API POST URL Encoded Error: $e');
      throw Exception('API POST URL Encoded Error: $e');
    }
  }

  Future<dynamic> putUrlEncoded(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      final token = await ref.read(authServiceProvider).currentToken();
      final headers = {
        'Content-Type': 'application/x-www-form-urlencoded',
        if (token != null) 'Authorization': 'Bearer $token',
      };
      _log('🚀 API PUT URL Encoded: $url');
      final response = await http
          .put(url, headers: headers, body: _convertFields(body))
          .timeout(const Duration(seconds: 30));
      return _processResponse(response);
    } catch (e) {
      _log('❌ API PUT URL Encoded Error: $e');
      throw Exception('API PUT URL Encoded Error: $e');
    }
  }

  dynamic _processResponse(
    http.Response response, {
    String? method,
    String? endpoint,
  }) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isEmpty) return null;
      try {
        return json.decode(response.body);
      } catch (e) {
        return response.body;
      }
    } else {
      String message = 'API Error (${response.statusCode})';
      try {
        final decoded = json.decode(response.body);
        if (decoded is Map) {
          message = (decoded['detail'] ?? decoded['message'] ?? decoded['error'])
                  ?.toString() ??
              message;
        }
      } catch (_) {
        final errorBody = response.body.length > 200
            ? '${response.body.substring(0, 200)}...'
            : response.body;
        _log('❌ Raw Error Body [$method $endpoint]: $errorBody');
      }

      if (response.statusCode == 401) {
        throw Exception('Sesión expirada. Por favor vuelve a iniciar sesión.');
      }

      if (response.statusCode == 503) {
        throw Exception(
          'El servidor está temporalmente fuera de servicio (503). Reintentando...',
        );
      }

      if (response.statusCode >= 500) {
        throw Exception(message);
      }

      throw Exception(message);
    }
  }
}
