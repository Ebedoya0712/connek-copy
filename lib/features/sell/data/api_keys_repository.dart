import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

/// Thin wrapper over `GET /business/{id}/api-key` (JWT-authenticated).
///
/// The product model is "una key por negocio, gratis, no cambia nunca",
/// so this repository exposes a single read. The backend lazy-creates
/// the key on the first call and returns the same `(key_id, secret)`
/// pair on every subsequent call.
class ApiKeysRepository {
  ApiKeysRepository(this._api);
  final ApiClient _api;

  /// Fetch (or lazy-create) the singleton API key for a business.
  /// Returns the full payload including `secret` in plaintext.
  Future<Map<String, dynamic>> get(int businessId) async {
    final res = await _api.get('/business/$businessId/api-key');
    return _unwrap(res);
  }

  Map<String, dynamic> _unwrap(dynamic res) {
    if (res is Map) {
      final m = Map<String, dynamic>.from(res);
      if (m['success'] == false) {
        // Surface the backend's actual error string. The owner endpoint
        // wraps low-level exceptions as "ClassName: message" so the user
        // can tell apart "table missing" from "missing env var" without
        // looking at server logs.
        final err = m['error']?.toString();
        throw ApiKeyException(
          err == null || err.isEmpty ? 'Request failed' : err,
        );
      }
      final inner = m['data'];
      if (inner is Map) return Map<String, dynamic>.from(inner);
      return m;
    }
    throw ApiKeyException('Unexpected response: $res');
  }
}

/// Carries the backend's error message intact so the UI can show
/// something more useful than the generic "Exception: HTTP Exception".
class ApiKeyException implements Exception {
  ApiKeyException(this.message);
  final String message;
  @override
  String toString() => message;
}

final apiKeysRepositoryProvider = Provider<ApiKeysRepository>((ref) {
  return ApiKeysRepository(ref.read(apiClientProvider));
});
