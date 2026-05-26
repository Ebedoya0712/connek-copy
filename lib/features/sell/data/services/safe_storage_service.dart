// ─── Safe Storage Service ────────────────────────────────────────────────────
//
// API wrapper para carpetas seguras con password.
//
// Endpoints:
//   GET    /business/{id}/safe-folders                   → list
//   POST   /business/{id}/safe-folders                   → create (name, password, ...)
//   POST   /business/{id}/safe-folders/{id}/verify       → verify password → unlock token
//   PATCH  /business/{id}/safe-folders/{id}/password     → change password
//   DELETE /business/{id}/safe-folders/{id}              → delete (requires password)
//
// Unlock tokens duran 15 min y se pasan en el header X-Safe-Unlock en las
// llamadas al endpoint /business/{id}/files.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_client.dart';

class SafeFolder {
  final int id;
  final String name;
  final String displayName;
  final String icon;
  final String color;
  final DateTime createdAt;

  SafeFolder({
    required this.id,
    required this.name,
    required this.displayName,
    required this.icon,
    required this.color,
    required this.createdAt,
  });

  factory SafeFolder.fromJson(Map<String, dynamic> j) => SafeFolder(
    id: (j['id'] as num).toInt(),
    name: j['name'] as String? ?? '',
    displayName: j['display_name'] as String? ?? '',
    icon: j['icon'] as String? ?? 'lock',
    color: j['color'] as String? ?? '#EF4444',
    createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ?? DateTime.now(),
  );
}

class SafeUnlockToken {
  final String token;
  final int folderId;
  final DateTime expiresAt;

  SafeUnlockToken({required this.token, required this.folderId, required this.expiresAt});

  bool get isValid => DateTime.now().isBefore(expiresAt);
}

class SafeStorageService {
  final ApiClient _api;
  SafeStorageService(this._api);

  Future<List<SafeFolder>> list({required int businessId}) async {
    final res = await _api.get('/business/$businessId/safe-folders');
    final list = (res?['data'] as List?) ?? const [];
    return list.cast<Map<String, dynamic>>().map(SafeFolder.fromJson).toList();
  }

  Future<SafeFolder> create({
    required int businessId,
    required String name,
    required String displayName,
    required String password,
    String icon = 'lock',
    String color = '#EF4444',
  }) async {
    final res = await _api.postForm(
      '/business/$businessId/safe-folders',
      fields: {
        'name': name,
        'display_name': displayName,
        'password': password,
        'icon': icon,
        'color': color,
      },
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'No se pudo crear carpeta');
    }
    return SafeFolder.fromJson(res!['data'] as Map<String, dynamic>);
  }

  /// Verifica password y devuelve un unlock token (15 min de validez).
  Future<SafeUnlockToken> verifyPassword({
    required int businessId,
    required int folderId,
    required String password,
  }) async {
    final res = await _api.post(
      '/business/$businessId/safe-folders/$folderId/verify',
      body: {'password': password},
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'Contraseña incorrecta');
    }
    final data = res!['data'] as Map<String, dynamic>;
    final ttl = (data['expires_in_seconds'] as num?)?.toInt() ?? 900;
    return SafeUnlockToken(
      token: data['unlock_token'] as String,
      folderId: folderId,
      expiresAt: DateTime.now().add(Duration(seconds: ttl - 10)), // margen de 10s
    );
  }

  Future<bool> changePassword({
    required int businessId,
    required int folderId,
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await _api.patch(
      '/business/$businessId/safe-folders/$folderId/password',
      body: {
        'current_password': currentPassword,
        'new_password': newPassword,
      },
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'No se pudo cambiar contraseña');
    }
    return true;
  }

  Future<void> delete({
    required int businessId,
    required int folderId,
    required String password,
    bool deleteFiles = false,
  }) async {
    final res = await _api.delete(
      '/business/$businessId/safe-folders/$folderId',
      body: {'password': password, 'delete_files': deleteFiles},
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'No se pudo eliminar carpeta');
    }
  }
}

final safeStorageServiceProvider = Provider<SafeStorageService>((ref) {
  return SafeStorageService(ref.read(apiClientProvider));
});
