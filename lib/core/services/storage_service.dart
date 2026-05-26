// ─── Core Storage Service ────────────────────────────────────────────────────
//
// Generic storage API wrapper usable from anywhere in the app.
// Maps 1:1 to the backend /storage router.
//
// Endpoints:
//   POST   /storage/upload     → Upload file (multipart)
//   GET    /storage/list       → List files (with filters)
//   GET    /storage/file       → Get file detail + signed URLs
//   GET    /storage/download   → Get signed download URL
//   PATCH  /storage/file       → Update file metadata
//   DELETE /storage/delete     → Delete file
// ─────────────────────────────────────────────────────────────────────────────


import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:connek_frontend/core/network/api_client.dart';

// ─── Model ──────────────────────────────────────────────────────────────────

class StorageFile {
  final int? id;
  final int? businessId;
  final String filename;
  final String storagePath;
  final String? thumbnailPath;
  final String mimeType;
  final int sizeBytes;
  final String folder;
  final String category;
  final String description;
  final List<String> tags;
  final bool encrypted;
  final int? safeFolderId;
  final DateTime createdAt;
  final String? signedUrl;
  final String? thumbnailUrl;

  StorageFile({
    this.id,
    this.businessId,
    required this.filename,
    required this.storagePath,
    this.thumbnailPath,
    required this.mimeType,
    required this.sizeBytes,
    this.folder = '',
    this.category = 'general',
    this.description = '',
    this.tags = const [],
    this.encrypted = false,
    this.safeFolderId,
    required this.createdAt,
    this.signedUrl,
    this.thumbnailUrl,
  });

  /// Parses both upload responses (with nested `business_file`) and
  /// list/detail responses (flat business_files rows).
  factory StorageFile.fromJson(Map<String, dynamic> j) {
    // Upload response nests the full row in `business_file`
    final bf = j['business_file'] as Map<String, dynamic>?;
    final src = bf ?? j;

    return StorageFile(
      id: (src['id'] as num?)?.toInt(),
      businessId: (src['business_id'] as num?)?.toInt(),
      filename: src['filename'] as String? ?? j['original_filename'] as String? ?? 'file',
      storagePath: src['storage_path'] as String? ?? j['path'] as String? ?? '',
      thumbnailPath: src['thumbnail_path'] as String? ?? j['thumbnail_path'] as String?,
      mimeType: src['mime_type'] as String? ?? j['mime_type'] as String? ?? 'application/octet-stream',
      sizeBytes: (src['size_bytes'] as num?)?.toInt() ?? (j['size_bytes'] as num?)?.toInt() ?? 0,
      folder: src['folder'] as String? ?? '',
      category: src['category'] as String? ?? 'general',
      description: src['description'] as String? ?? '',
      tags: (src['tags'] as List?)?.cast<String>() ?? const [],
      encrypted: src['encrypted'] == true,
      safeFolderId: (src['safe_folder_id'] as num?)?.toInt(),
      createdAt: DateTime.tryParse(src['created_at']?.toString() ?? '') ?? DateTime.now(),
      signedUrl: src['signed_url'] as String? ?? j['signed_url'] as String?,
      thumbnailUrl: src['thumbnail_url'] as String? ?? j['thumbnail_url'] as String?,
    );
  }

  bool get isImage => mimeType.startsWith('image/');
  bool get isPdf => mimeType == 'application/pdf';
  bool get isDoc =>
      mimeType.contains('word') ||
      mimeType.contains('sheet') ||
      mimeType.contains('excel') ||
      mimeType.startsWith('text/');

  String get readableSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

// ─── Service ────────────────────────────────────────────────────────────────

class StorageService {
  final ApiClient _api;
  StorageService(this._api);

  // ── Upload ──────────────────────────────────────────────────────────────

  /// Upload bytes to a storage bucket.
  ///
  /// For the `business` bucket, [businessId] is required.
  /// Optional business-only fields: [folder], [category], [description],
  /// [tags], [uploadedBy] (client_id of who uploaded).
  Future<StorageFile> upload({
    required String bucket,
    required String path,
    required Uint8List bytes,
    required String filename,
    int? businessId,
    bool optimizeImages = true,
    String? folder,
    String category = 'general',
    String? description,
    List<String>? tags,
    int? uploadedBy,
    int? safeFolderId,
    String? unlockToken,
  }) async {
    final files = [
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    ];
    final fields = <String, String>{
      'bucket': bucket,
      'path': path,
      'optimize_images': optimizeImages.toString(),
    };
    // Business-only fields
    if (businessId != null) fields['business_id'] = businessId.toString();
    if (folder != null && folder.isNotEmpty) fields['folder'] = folder;
    fields['category'] = category;
    if (description != null && description.isNotEmpty) fields['description'] = description;
    if (tags != null && tags.isNotEmpty) fields['tags'] = tags.join(',');
    if (uploadedBy != null) fields['uploaded_by'] = uploadedBy.toString();
    if (safeFolderId != null) fields['safe_folder_id'] = safeFolderId.toString();

    final extra = <String, String>{};
    if (unlockToken != null) extra['X-Safe-Unlock'] = unlockToken;
    final res = await _api.postForm(
      '/storage/upload',
      fields: fields,
      files: files,
      extraHeaders: extra.isNotEmpty ? extra : null,
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'Upload failed');
    }
    final data = res!['data'];
    if (data is Map<String, dynamic>) return StorageFile.fromJson(data);
    return StorageFile(
      filename: filename,
      storagePath: '$bucket/$path/$filename',
      mimeType: 'application/octet-stream',
      sizeBytes: bytes.length,
      createdAt: DateTime.now(),
    );
  }

  // ── List ────────────────────────────────────────────────────────────────

  /// List files in a bucket. Supports business-specific filters.
  Future<List<StorageFile>> list({
    required String bucket,
    String path = '',
    int? businessId,
    String? folder,
    String? category,
    String? query,
    int? safeFolderId,
    String? unlockToken,
    int limit = 100,
    int offset = 0,
  }) async {
    final params = <String>[
      'bucket=${Uri.encodeQueryComponent(bucket)}',
      'path=${Uri.encodeQueryComponent(path)}',
      'limit=$limit',
      'offset=$offset',
    ];
    if (businessId != null) params.add('business_id=$businessId');
    if (folder != null) params.add('folder=${Uri.encodeQueryComponent(folder)}');
    if (category != null) params.add('category=${Uri.encodeQueryComponent(category)}');
    if (query != null && query.isNotEmpty) {
      params.add('query=${Uri.encodeQueryComponent(query)}');
    }
    if (safeFolderId != null) params.add('safe_folder_id=$safeFolderId');
    if (unlockToken != null) {
      params.add('unlock=${Uri.encodeQueryComponent(unlockToken)}');
    }

    final res = await _api.get('/storage/list?${params.join('&')}');
    final items = (res?['data'] as List?) ?? const [];
    return items
        .cast<Map<String, dynamic>>()
        .map(StorageFile.fromJson)
        .toList();
  }

  // ── File detail ─────────────────────────────────────────────────────────

  /// Get a single file's detail including signed URLs.
  Future<StorageFile?> getFile({
    required String bucket,
    String path = '',
    int? businessId,
    int? fileId,
    String? unlockToken,
  }) async {
    final params = <String>[
      'bucket=${Uri.encodeQueryComponent(bucket)}',
      'path=${Uri.encodeQueryComponent(path)}',
    ];
    if (businessId != null) params.add('business_id=$businessId');
    if (fileId != null) params.add('file_id=$fileId');
    if (unlockToken != null) {
      params.add('unlock=${Uri.encodeQueryComponent(unlockToken)}');
    }

    final res = await _api.get('/storage/file?${params.join('&')}');
    if (res?['success'] != true || res?['data'] == null) return null;
    return StorageFile.fromJson(res!['data'] as Map<String, dynamic>);
  }

  // ── Download URL ────────────────────────────────────────────────────────

  /// Get a signed download URL (valid ~1 hour).
  Future<String?> getDownloadUrl({
    required String bucket,
    required String path,
    int? businessId,
  }) async {
    final params = [
      'bucket=${Uri.encodeQueryComponent(bucket)}',
      'path=${Uri.encodeQueryComponent(path)}',
    ];
    if (businessId != null) params.add('business_id=$businessId');
    final res = await _api.get('/storage/download?${params.join('&')}');
    if (res?['success'] != true) return null;
    return res?['data']?['signed_url'] as String?;
  }

  // ── Update metadata ─────────────────────────────────────────────────────

  /// Update file metadata (rename, move, retag). Business bucket only.
  Future<StorageFile?> updateFile({
    required int businessId,
    required int fileId,
    String? filename,
    String? folder,
    String? category,
    String? description,
    List<String>? tags,
    String? unlockToken,
  }) async {
    final fields = <String, String>{};
    if (filename != null) fields['filename'] = filename;
    if (folder != null) fields['folder'] = folder;
    if (category != null) fields['category'] = category;
    if (description != null) fields['description'] = description;
    if (tags != null) fields['tags'] = tags.join(',');
    if (fields.isEmpty) return null;

    final endpoint = '/storage/file?business_id=$businessId&file_id=$fileId';
    final extra = <String, String>{};
    if (unlockToken != null) extra['X-Safe-Unlock'] = unlockToken;

    debugPrint('[StorageService.updateFile] fields: $fields');
    debugPrint('[StorageService.updateFile] endpoint: $endpoint');
    final res = await _api.patchForm(
      endpoint,
      fields: fields,
      extraHeaders: extra.isNotEmpty ? extra : null,
    );
    debugPrint('[StorageService.updateFile] response: $res');
    if (res?['success'] != true || res?['data'] == null) return null;
    return StorageFile.fromJson(res!['data'] as Map<String, dynamic>);
  }

  // ── Delete ──────────────────────────────────────────────────────────────

  /// Delete a file from storage.
  /// For business bucket, use [businessId] + [fileId] (path is ignored).
  Future<void> deleteFile({
    required String bucket,
    String path = '',
    int? businessId,
    int? fileId,
    String? unlockToken,
  }) async {
    final params = <String>[
      'bucket=${Uri.encodeQueryComponent(bucket)}',
    ];
    if (businessId != null) params.add('business_id=$businessId');
    if (fileId != null) params.add('file_id=$fileId');
    if (path.isNotEmpty && fileId == null) {
      params.add('path=${Uri.encodeQueryComponent(path)}');
    }

    final extra = <String, String>{};
    if (unlockToken != null) extra['X-Safe-Unlock'] = unlockToken;

    final res = await _api.delete(
      '/storage/delete?${params.join('&')}',
      extraHeaders: extra.isNotEmpty ? extra : null,
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'Delete failed');
    }
  }
}

// ─── Provider ───────────────────────────────────────────────────────────────

/// Global storage service — usable from any feature.
///
/// ```dart
/// final storage = ref.read(storageServiceProvider);
///
/// // Upload (business bucket)
/// await storage.upload(
///   bucket: 'business', path: '42/files', bytes: data, filename: 'contract.pdf',
///   businessId: 42, category: 'contract', uploadedBy: clientId,
/// );
///
/// // List
/// final files = await storage.list(bucket: 'business', businessId: 42, category: 'invoice');
///
/// // Detail + signed URL
/// final file = await storage.getFile(bucket: 'business', businessId: 42, fileId: 7);
///
/// // Download URL (1hr)
/// final url = await storage.getDownloadUrl(bucket: 'business', path: '42/docs/contract.pdf');
///
/// // Update metadata
/// await storage.updateFile(businessId: 42, fileId: 7, folder: 'archived');
///
/// // Delete
/// await storage.deleteFile(bucket: 'business', businessId: 42, fileId: 7);
/// ```
final storageServiceProvider = Provider<StorageService>((ref) {
  return StorageService(ref.read(apiClientProvider));
});
