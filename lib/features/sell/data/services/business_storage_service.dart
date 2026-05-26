// ─── Business Storage Service ────────────────────────────────────────────────
//
// API wrapper para el storage del business.
//
// Endpoints:
//   GET    /business/{id}/files              → List
//   POST   /business/{id}/files (multipart)  → Upload
//   GET    /business/{id}/files/{file_id}    → Detail + signed_url + thumbnail_url
//   PATCH  /business/{id}/files/{file_id}    → Update metadata
//   DELETE /business/{id}/files/{file_id}    → Delete
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:io' show File;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../../core/network/api_client.dart';

class BusinessFile {
  final int id;
  final int businessId;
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
  final DateTime createdAt;
  final String? signedUrl;
  final String? thumbnailUrl;

  BusinessFile({
    required this.id,
    required this.businessId,
    required this.filename,
    required this.storagePath,
    this.thumbnailPath,
    required this.mimeType,
    required this.sizeBytes,
    required this.folder,
    required this.category,
    required this.description,
    required this.tags,
    required this.encrypted,
    required this.createdAt,
    this.signedUrl,
    this.thumbnailUrl,
  });

  factory BusinessFile.fromJson(Map<String, dynamic> j) => BusinessFile(
    id: (j['id'] as num).toInt(),
    businessId: (j['business_id'] as num).toInt(),
    filename: j['filename'] as String? ?? 'file',
    storagePath: j['storage_path'] as String? ?? '',
    thumbnailPath: j['thumbnail_path'] as String?,
    mimeType: j['mime_type'] as String? ?? 'application/octet-stream',
    sizeBytes: (j['size_bytes'] as num?)?.toInt() ?? 0,
    folder: j['folder'] as String? ?? '',
    category: j['category'] as String? ?? 'general',
    description: j['description'] as String? ?? '',
    tags: (j['tags'] as List?)?.cast<String>() ?? const [],
    encrypted: j['encrypted'] == true,
    createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ?? DateTime.now(),
    signedUrl: j['signed_url'] as String?,
    thumbnailUrl: j['thumbnail_url'] as String?,
  );

  bool get isImage => mimeType.startsWith('image/');
  bool get isPdf => mimeType == 'application/pdf';
  bool get isDoc =>
      mimeType.contains('word') ||
      mimeType.contains('sheet') ||
      mimeType.contains('excel') ||
      mimeType.startsWith('text/');

  String get readableSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    return '${(sizeBytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

class BusinessStorageService {
  final ApiClient _api;
  BusinessStorageService(this._api);

  Future<List<BusinessFile>> list({
    required int businessId,
    String? folder,
    String? category,
    String? query,
    int? safeFolderId,
    String? unlockToken,
    int limit = 100,
    int offset = 0,
  }) async {
    final params = <String>['limit=$limit', 'offset=$offset'];
    if (folder != null) params.add('folder=${Uri.encodeQueryComponent(folder)}');
    if (category != null) params.add('category=${Uri.encodeQueryComponent(category)}');
    if (query != null && query.isNotEmpty) params.add('query=${Uri.encodeQueryComponent(query)}');
    if (safeFolderId != null) params.add('safe_folder_id=$safeFolderId');
    if (unlockToken != null) params.add('unlock=${Uri.encodeQueryComponent(unlockToken)}');
    final url = '/business/$businessId/files?${params.join('&')}';
    final res = await _api.get(url);
    final list = (res?['data'] as List?) ?? const [];
    return list.cast<Map<String, dynamic>>().map(BusinessFile.fromJson).toList();
  }

  Future<BusinessFile?> detail({
    required int businessId,
    required int fileId,
    String? unlockToken,
  }) async {
    final q = unlockToken != null ? '?unlock=${Uri.encodeQueryComponent(unlockToken)}' : '';
    final res = await _api.get('/business/$businessId/files/$fileId$q');
    if (res?['success'] != true || res?['data'] == null) return null;
    return BusinessFile.fromJson(res!['data'] as Map<String, dynamic>);
  }

  Future<BusinessFile> uploadBytes({
    required int businessId,
    required Uint8List bytes,
    required String filename,
    String folder = '',
    String category = 'general',
    String description = '',
    List<String> tags = const [],
    int? uploadedBy,
    int? safeFolderId,
    String? unlockToken,
  }) async {
    final files = [
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    ];
    final fields = {
      'folder': folder,
      'category': category,
      'description': description,
      'tags': tags.join(','),
      if (uploadedBy != null) 'uploaded_by': '$uploadedBy',
      if (safeFolderId != null) 'safe_folder_id': '$safeFolderId',
    };
    final q = unlockToken != null ? '?unlock=${Uri.encodeQueryComponent(unlockToken)}' : '';
    final res = await _api.postForm(
      '/business/$businessId/files$q',
      fields: fields,
      files: files,
    );
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'Upload failed');
    }
    return BusinessFile.fromJson(res!['data'] as Map<String, dynamic>);
  }

  Future<BusinessFile> uploadFile({
    required int businessId,
    required File file,
    String folder = '',
    String category = 'general',
    String description = '',
    List<String> tags = const [],
    int? uploadedBy,
  }) async {
    final bytes = await file.readAsBytes();
    final name = file.uri.pathSegments.isNotEmpty ? file.uri.pathSegments.last : 'file';
    return uploadBytes(
      businessId: businessId, bytes: bytes, filename: name,
      folder: folder, category: category, description: description, tags: tags,
      uploadedBy: uploadedBy,
    );
  }

  Future<BusinessFile?> update({
    required int businessId,
    required int fileId,
    String? filename,
    String? folder,
    String? category,
    String? description,
    List<String>? tags,
  }) async {
    final body = <String, dynamic>{};
    if (filename != null) body['filename'] = filename;
    if (folder != null) body['folder'] = folder;
    if (category != null) body['category'] = category;
    if (description != null) body['description'] = description;
    if (tags != null) body['tags'] = tags.join(',');
    if (body.isEmpty) return null;
    final res = await _api.patch('/business/$businessId/files/$fileId', body: body);
    if (res?['data'] == null) return null;
    return BusinessFile.fromJson(res!['data'] as Map<String, dynamic>);
  }

  Future<void> delete({required int businessId, required int fileId}) async {
    final res = await _api.delete('/business/$businessId/files/$fileId');
    if (res?['success'] != true) {
      throw Exception(res?['error']?.toString() ?? 'Delete failed');
    }
  }
}

final businessStorageServiceProvider = Provider<BusinessStorageService>((ref) {
  return BusinessStorageService(ref.read(apiClientProvider));
});
