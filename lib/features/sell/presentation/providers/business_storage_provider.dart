// ─── Business Storage Provider ───────────────────────────────────────────────

import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../features/auth/providers/accounts_provider.dart';
import '../../data/services/business_storage_service.dart';
import 'safe_storage_provider.dart';

class BusinessStorageFilters {
  final String? folder;
  final String? category;
  final String? query;
  final int? safeFolderId; // si está set, lista archivos DENTRO de una safe folder
  const BusinessStorageFilters({this.folder, this.category, this.query, this.safeFolderId});

  BusinessStorageFilters copyWith({
    String? folder, String? category, String? query, int? safeFolderId,
    bool clearFolder = false, bool clearCategory = false, bool clearQuery = false,
    bool clearSafeFolder = false,
  }) => BusinessStorageFilters(
    folder: clearFolder ? null : (folder ?? this.folder),
    category: clearCategory ? null : (category ?? this.category),
    query: clearQuery ? null : (query ?? this.query),
    safeFolderId: clearSafeFolder ? null : (safeFolderId ?? this.safeFolderId),
  );
}

final businessStorageFiltersProvider =
    StateProvider<BusinessStorageFilters>((_) => const BusinessStorageFilters(folder: ''));

/// Lista de archivos del business con los filtros actuales.
/// Si hay safeFolderId, requiere un unlock token activo para esa carpeta.
final businessFilesProvider = FutureProvider<List<BusinessFile>>((ref) async {
  final bizId = ref.watch(businessIdProvider);
  if (bizId == null) return const [];
  final filters = ref.watch(businessStorageFiltersProvider);
  final service = ref.read(businessStorageServiceProvider);

  String? unlockToken;
  if (filters.safeFolderId != null) {
    final token = ref.watch(safeUnlocksProvider)[filters.safeFolderId!];
    if (token == null || !token.isValid) return const [];
    unlockToken = token.token;
  }

  return service.list(
    businessId: bizId,
    folder: filters.folder,
    category: filters.category,
    query: filters.query,
    safeFolderId: filters.safeFolderId,
    unlockToken: unlockToken,
  );
});

/// Detalle de un archivo (incluye signed_url). Pasa unlock si aplica.
final businessFileDetailProvider =
    FutureProvider.family<BusinessFile?, int>((ref, fileId) async {
  final bizId = ref.watch(businessIdProvider);
  if (bizId == null) return null;
  final filters = ref.read(businessStorageFiltersProvider);
  String? unlock;
  if (filters.safeFolderId != null) {
    final tk = ref.read(safeUnlocksProvider)[filters.safeFolderId!];
    if (tk != null && tk.isValid) unlock = tk.token;
  }
  return ref.read(businessStorageServiceProvider)
      .detail(businessId: bizId, fileId: fileId, unlockToken: unlock);
});

/// Actions (upload / delete / update) que invalidan la lista.
class BusinessStorageActions {
  final Ref ref;
  BusinessStorageActions(this.ref);

  Future<BusinessFile> upload({
    required Uint8List bytes,
    required String filename,
    String folder = '',
    String category = 'general',
    String description = '',
    List<String> tags = const [],
    int? safeFolderId,
  }) async {
    final bizId = ref.read(businessIdProvider);
    if (bizId == null) throw Exception('No active business');
    final clientId = ref.read(clientIdProvider);
    final service = ref.read(businessStorageServiceProvider);

    String? unlock;
    if (safeFolderId != null) {
      final tk = ref.read(safeUnlocksProvider)[safeFolderId];
      if (tk == null || !tk.isValid) {
        throw Exception('Carpeta segura bloqueada — desbloquea primero');
      }
      unlock = tk.token;
    }

    final file = await service.uploadBytes(
      businessId: bizId, bytes: bytes, filename: filename,
      folder: folder, category: category, description: description, tags: tags,
      uploadedBy: clientId, safeFolderId: safeFolderId, unlockToken: unlock,
    );
    ref.invalidate(businessFilesProvider);
    return file;
  }

  Future<void> delete(int fileId) async {
    final bizId = ref.read(businessIdProvider);
    if (bizId == null) return;
    await ref.read(businessStorageServiceProvider).delete(businessId: bizId, fileId: fileId);
    ref.invalidate(businessFilesProvider);
  }

  Future<void> update(int fileId, {
    String? filename, String? folder, String? category,
    String? description, List<String>? tags,
  }) async {
    final bizId = ref.read(businessIdProvider);
    if (bizId == null) return;
    await ref.read(businessStorageServiceProvider).update(
      businessId: bizId, fileId: fileId,
      filename: filename, folder: folder, category: category,
      description: description, tags: tags,
    );
    ref.invalidate(businessFilesProvider);
    ref.invalidate(businessFileDetailProvider(fileId));
  }
}

final businessStorageActionsProvider =
    Provider<BusinessStorageActions>((ref) => BusinessStorageActions(ref));
