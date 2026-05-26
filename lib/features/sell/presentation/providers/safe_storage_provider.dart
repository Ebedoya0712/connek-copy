// ─── Safe Storage Provider ───────────────────────────────────────────────────

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../features/auth/providers/accounts_provider.dart';
import '../../data/services/safe_storage_service.dart';

/// Lista de carpetas seguras del business activo.
final safeFoldersProvider = FutureProvider<List<SafeFolder>>((ref) async {
  final bizId = ref.watch(businessIdProvider);
  if (bizId == null) return const [];
  return ref.read(safeStorageServiceProvider).list(businessId: bizId);
});

/// Estado de unlock tokens activos por folder_id.
/// Se mantiene en memoria — se pierde al cerrar la app (seguridad).
class SafeUnlockNotifier extends StateNotifier<Map<int, SafeUnlockToken>> {
  SafeUnlockNotifier() : super({});

  void add(SafeUnlockToken token) {
    state = {...state, token.folderId: token};
  }

  SafeUnlockToken? get(int folderId) {
    final t = state[folderId];
    if (t == null) return null;
    if (!t.isValid) {
      // Expirado — limpiar
      final copy = {...state}..remove(folderId);
      state = copy;
      return null;
    }
    return t;
  }

  void lock(int folderId) {
    final copy = {...state}..remove(folderId);
    state = copy;
  }

  void lockAll() {
    state = {};
  }
}

final safeUnlocksProvider =
    StateNotifierProvider<SafeUnlockNotifier, Map<int, SafeUnlockToken>>(
  (_) => SafeUnlockNotifier(),
);

/// Actions para crear/verificar/eliminar carpetas.
class SafeStorageActions {
  final Ref ref;
  SafeStorageActions(this.ref);

  Future<SafeFolder> create({
    required String name,
    required String displayName,
    required String password,
    String icon = 'lock',
    String color = '#EF4444',
  }) async {
    final bizId = ref.read(businessIdProvider);
    if (bizId == null) throw Exception('No active business');
    final folder = await ref.read(safeStorageServiceProvider).create(
      businessId: bizId, name: name, displayName: displayName,
      password: password, icon: icon, color: color,
    );
    ref.invalidate(safeFoldersProvider);
    return folder;
  }

  /// Verifica password y guarda el unlock token en memoria.
  Future<bool> unlock(int folderId, String password) async {
    final bizId = ref.read(businessIdProvider);
    if (bizId == null) return false;
    final token = await ref.read(safeStorageServiceProvider).verifyPassword(
      businessId: bizId, folderId: folderId, password: password,
    );
    ref.read(safeUnlocksProvider.notifier).add(token);
    return true;
  }

  void lock(int folderId) {
    ref.read(safeUnlocksProvider.notifier).lock(folderId);
  }

  Future<void> changePassword(int folderId, String current, String newP) async {
    final bizId = ref.read(businessIdProvider);
    if (bizId == null) return;
    await ref.read(safeStorageServiceProvider).changePassword(
      businessId: bizId, folderId: folderId,
      currentPassword: current, newPassword: newP,
    );
  }

  Future<void> deleteFolder(int folderId, String password, {bool deleteFiles = false}) async {
    final bizId = ref.read(businessIdProvider);
    if (bizId == null) return;
    await ref.read(safeStorageServiceProvider).delete(
      businessId: bizId, folderId: folderId,
      password: password, deleteFiles: deleteFiles,
    );
    ref.read(safeUnlocksProvider.notifier).lock(folderId);
    ref.invalidate(safeFoldersProvider);
  }
}

final safeStorageActionsProvider =
    Provider<SafeStorageActions>((ref) => SafeStorageActions(ref));
