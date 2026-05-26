// ─── Core Safe Storage Service ───────────────────────────────────────────────
//
// Password-protected folders for business storage.
// Maps 1:1 to the backend /storage/safe router.
//
// Endpoints:
//   GET    /storage/safe/{businessId}/safe-folders                    → List folders
//   POST   /storage/safe/{businessId}/safe-folders                    → Create folder
//   POST   /storage/safe/{businessId}/safe-folders/{folderId}/verify  → Verify password → unlock token
//   PATCH  /storage/safe/{businessId}/safe-folders/{folderId}/password → Change password
//   DELETE /storage/safe/{businessId}/safe-folders/{folderId}          → Delete folder
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/network/api_client.dart';

// ─── Models ─────────────────────────────────────────────────────────────────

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
    this.icon = 'lock',
    this.color = '#EF4444',
    required this.createdAt,
  });

  factory SafeFolder.fromJson(Map<String, dynamic> j) => SafeFolder(
        id: (j['id'] as num).toInt(),
        name: j['name'] as String? ?? '',
        displayName: j['display_name'] as String? ?? '',
        icon: j['icon'] as String? ?? 'lock',
        color: j['color'] as String? ?? '#EF4444',
        createdAt:
            DateTime.tryParse(j['created_at']?.toString() ?? '') ?? DateTime.now(),
      );
}

class SafeUnlockToken {
  final String token;
  final int folderId;
  final DateTime expiresAt;

  SafeUnlockToken({
    required this.token,
    required this.folderId,
    required this.expiresAt,
  });

  bool get isValid => DateTime.now().isBefore(expiresAt);
}

// ─── Service ────────────────────────────────────────────────────────────────

class SafeStorageService {
  final ApiClient _api;
  SafeStorageService(this._api);

  static const _base = '/storage/safe';

  // ── List folders ────────────────────────────────────────────────────────

  /// List all safe folders for a business (no password hashes returned).
  Future<List<SafeFolder>> listFolders({required int businessId}) async {
    final res = await _api.get('$_base/$businessId/safe-folders');
    final items = (res?['data'] as List?) ?? const [];
    return items
        .cast<Map<String, dynamic>>()
        .map(SafeFolder.fromJson)
        .toList();
  }

  // ── Create folder ──────────────────────────────────────────────────────

  /// Create a new password-protected folder.
  Future<SafeFolder> createFolder({
    required int businessId,
    required String name,
    required String displayName,
    required String password,
    String icon = 'lock',
    String color = '#EF4444',
  }) async {
    final res = await _api.postForm(
      '$_base/$businessId/safe-folders',
      fields: {
        'name': name,
        'display_name': displayName,
        'password': password,
        'icon': icon,
        'color': color,
      },
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'Create folder failed');
    }
    return SafeFolder.fromJson(res!['data'] as Map<String, dynamic>);
  }

  // ── Verify password (unlock) ───────────────────────────────────────────

  /// Verify password and get an unlock token (valid 15 min).
  Future<SafeUnlockToken> verifyPassword({
    required int businessId,
    required int folderId,
    required String password,
  }) async {
    final res = await _api.post(
      '$_base/$businessId/safe-folders/$folderId/verify',
      body: {'password': password},
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'Verification failed');
    }
    final data = res!['data'] as Map<String, dynamic>;
    final expiresIn = (data['expires_in_seconds'] as num?)?.toInt() ?? 900;
    return SafeUnlockToken(
      token: data['unlock_token'] as String,
      folderId: (data['folder_id'] as num).toInt(),
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
    );
  }

  // ── Change password ────────────────────────────────────────────────────

  /// Change the password of an existing safe folder.
  Future<void> changePassword({
    required int businessId,
    required int folderId,
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await _api.patch(
      '$_base/$businessId/safe-folders/$folderId/password',
      body: {
        'current_password': currentPassword,
        'new_password': newPassword,
      },
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'Change password failed');
    }
  }

  // ── Delete folder ──────────────────────────────────────────────────────

  /// Delete a safe folder (requires password).
  /// If [deleteFiles] is true, also deletes all files inside.
  /// If false, files remain but lose their safe_folder_id.
  Future<void> deleteFolder({
    required int businessId,
    required int folderId,
    required String password,
    bool deleteFiles = false,
  }) async {
    final res = await _api.delete(
      '$_base/$businessId/safe-folders/$folderId',
      body: {
        'password': password,
        'delete_files': deleteFiles,
      },
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'Delete folder failed');
    }
  }
}

// ─── Provider ───────────────────────────────────────────────────────────────

/// Safe storage service — password-protected folders.
///
/// ```dart
/// final safe = ref.read(safeStorageServiceProvider);
///
/// // List folders
/// final folders = await safe.listFolders(businessId: 42);
///
/// // Create folder
/// await safe.createFolder(businessId: 42, name: 'taxes', displayName: 'Tax Docs', password: '1234');
///
/// // Unlock (get 15-min token)
/// final unlock = await safe.verifyPassword(businessId: 42, folderId: 1, password: '1234');
/// // Pass unlock.token to storageService.list(unlockToken: unlock.token) to access files
///
/// // Change password
/// await safe.changePassword(businessId: 42, folderId: 1, currentPassword: '1234', newPassword: '5678');
///
/// // Delete folder
/// await safe.deleteFolder(businessId: 42, folderId: 1, password: '1234', deleteFiles: true);
/// ```
final safeStorageServiceProvider = Provider<SafeStorageService>((ref) {
  return SafeStorageService(ref.read(apiClientProvider));
});
