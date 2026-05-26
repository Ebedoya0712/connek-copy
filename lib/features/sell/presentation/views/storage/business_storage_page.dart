// ─── Business Storage Page ───────────────────────────────────────────────────
//
// Pantalla de archivos del business: contratos, facturas, imágenes, docs.
// - Lista con cards (thumbnail + icono según tipo)
// - Barra de búsqueda
// - Chips de categorías (General, Contratos, Facturas, Legal, etc.)
// - FAB para subir archivo (file_picker)
// - Tap en archivo → preview sheet con signed URL
// - Long press → opciones (renombrar, eliminar)
// ─────────────────────────────────────────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/services/business_storage_service.dart';
import '../../../data/services/safe_storage_service.dart';
import '../../providers/business_storage_provider.dart';
import '../../providers/safe_storage_provider.dart';
import 'safe_folder_sheets.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessStoragePage extends ConsumerStatefulWidget {
  const BusinessStoragePage({super.key});

  @override
  ConsumerState<BusinessStoragePage> createState() => _BusinessStoragePageState();
}

class _BusinessStoragePageState extends ConsumerState<BusinessStoragePage> {
  final _searchCtrl = TextEditingController();
  bool _uploading = false;

  static final _categories = <(String, String, IconData)>[
    ('all', 'Todos', HugeIcons.strokeRoundedFolder01),
    ('general', 'General', HugeIcons.strokeRoundedFile01),
    ('contract', 'Contratos', HugeIcons.strokeRoundedFileAttachment),
    ('invoice', 'Facturas', HugeIcons.strokeRoundedInvoice01),
    ('legal', 'Legal', HugeIcons.strokeRoundedSecurityCheck),
    ('receipt', 'Recibos', HugeIcons.strokeRoundedReceiptDollar),
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUpload() async {
    if (_uploading) return;
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'gif', 'doc', 'docx', 'xls', 'xlsx', 'txt', 'csv'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    if (file.bytes == null) return;

    setState(() => _uploading = true);
    try {
      final filters = ref.read(businessStorageFiltersProvider);
      await ref.read(businessStorageActionsProvider).upload(
        bytes: file.bytes!,
        filename: file.name,
        category: filters.category ?? 'general',
        safeFolderId: filters.safeFolderId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${file.name} subido',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600, color: CkColors.neutral0)),
          backgroundColor: CkColors.success500,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e', style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0)),
          backgroundColor: CkColors.error500,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final txt = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final sub = isDark ? CkColors.neutral400 : CkColors.neutral500;
    final border = isDark ? CkBnk.bnk1 : CkColors.neutral200;
    const accent = CkColors.primary500;

    final filters = ref.watch(businessStorageFiltersProvider);
    final filesAsync = ref.watch(businessFilesProvider);
    final safeFoldersAsync = ref.watch(safeFoldersProvider);
    final inSafeFolder = filters.safeFolderId != null;
    final SafeFolder? currentSafeFolder = inSafeFolder
        ? (safeFoldersAsync.valueOrNull ?? const []).cast<SafeFolder?>().firstWhere(
            (f) => f!.id == filters.safeFolderId, orElse: () => null)
        : null;

    return Scaffold(
      backgroundColor: bg,
      body: Column(children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(children: [
            // Back button cuando estamos dentro de una safe folder
            if (inSafeFolder)
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                color: txt,
                onPressed: () {
                  ref.read(businessStorageFiltersProvider.notifier).state =
                      filters.copyWith(clearSafeFolder: true);
                },
              )
            else
              Icon(
                inSafeFolder ? HugeIcons.strokeRoundedSecurityLock : HugeIcons.strokeRoundedFolder01,
                color: accent, size: 22,
              ),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                currentSafeFolder?.displayName ?? 'Archivos del Negocio',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w800, color: txt),
              ),
              Text(
                inSafeFolder ? 'Carpeta segura desbloqueada' : 'Contratos, facturas y documentos',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: sub),
              ),
            ])),
            if (inSafeFolder)
              IconButton(
                icon: const Icon(HugeIcons.strokeRoundedSecurityLock),
                color: CkColors.error500,
                tooltip: 'Bloquear',
                onPressed: () {
                  ref.read(safeStorageActionsProvider).lock(filters.safeFolderId!);
                  ref.read(businessStorageFiltersProvider.notifier).state =
                      filters.copyWith(clearSafeFolder: true);
                },
              ),
          ]),
        ),

        // Search bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            decoration: BoxDecoration(
              color: cardBg, borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border),
            ),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) {
                ref.read(businessStorageFiltersProvider.notifier).state =
                    filters.copyWith(query: v.isEmpty ? null : v, clearQuery: v.isEmpty);
              },
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: txt),
              decoration: InputDecoration(
                hintText: 'Buscar archivos...',
                hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: sub, fontSize: 14),
                prefixIcon: Icon(HugeIcons.strokeRoundedSearch01, color: sub, size: 18),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.close_rounded, color: sub, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          ref.read(businessStorageFiltersProvider.notifier).state =
                              filters.copyWith(clearQuery: true);
                        },
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Category chips
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final (key, label, icon) = _categories[i];
              final isSelected = (filters.category ?? 'all') == key;
              return GestureDetector(
                onTap: () {
                  ref.read(businessStorageFiltersProvider.notifier).state =
                      filters.copyWith(
                        category: key == 'all' ? null : key,
                        clearCategory: key == 'all',
                      );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? accent : cardBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: isSelected ? accent : border),
                  ),
                  child: Row(children: [
                    Icon(icon, size: 14, color: isSelected ? CkColors.neutral0 : sub),
                    const SizedBox(width: 6),
                    Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12, fontWeight: FontWeight.w600,
                      color: isSelected ? CkColors.neutral0 : txt,
                    )),
                  ]),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 16),

        // Safe Folders (solo cuando NO estás dentro de una)
        if (!inSafeFolder)
          safeFoldersAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (folders) {
              if (folders.isEmpty) return const SizedBox.shrink();
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(children: [
                    const Icon(HugeIcons.strokeRoundedSecurityLock, size: 14, color: CkColors.error500),
                    const SizedBox(width: 6),
                    Text('CARPETAS SEGURAS', style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 10, fontWeight: FontWeight.w800,
                        color: sub, letterSpacing: 0.8)),
                  ]),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 88,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: folders.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => _SafeFolderCard(
                      folder: folders[i],
                      cardBg: cardBg, border: border, txt: txt, sub: sub,
                      isUnlocked: ref.watch(safeUnlocksProvider)[folders[i].id]?.isValid ?? false,
                      onTap: () => _openSafeFolder(folders[i]),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ]);
            },
          ),

        // File list
        Expanded(
          child: filesAsync.when(
            loading: () => Center(child: CircularProgressIndicator(color: accent, strokeWidth: 2)),
            error: (e, _) => Center(child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text('Error: $e', style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.error500), textAlign: TextAlign.center),
            )),
            data: (files) {
              if (files.isEmpty) {
                return Center(child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(HugeIcons.strokeRoundedFolder01, size: 72, color: sub.withValues(alpha: 0.4)),
                    const SizedBox(height: 12),
                    Text('No hay archivos',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.w700, color: txt)),
                    const SizedBox(height: 4),
                    Text('Toca el botón + para subir tu primer archivo',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: sub)),
                  ],
                ));
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                itemCount: files.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _FileCard(
                  file: files[i],
                  cardBg: cardBg, border: border, txt: txt, sub: sub, accent: accent,
                  onOpen: () => _openFile(files[i]),
                  onDelete: () => _confirmDelete(files[i]),
                ),
              );
            },
          ),
        ),
      ]),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Botón secundario: crear carpeta segura (solo cuando NO estás dentro de una)
          if (!inSafeFolder)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FloatingActionButton.small(
                heroTag: 'safe_folder_fab',
                onPressed: _createSafeFolder,
                backgroundColor: CkColors.error500,
                tooltip: 'Crear carpeta segura',
                child: const Icon(HugeIcons.strokeRoundedSecurityLock, color: CkColors.neutral0, size: 18),
              ),
            ),
          FloatingActionButton.extended(
            heroTag: 'upload_fab',
            onPressed: _uploading ? null : _pickAndUpload,
            backgroundColor: accent,
            icon: _uploading
                ? const SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(color: CkColors.neutral0, strokeWidth: 2))
                : const Icon(Icons.add_rounded, color: CkColors.neutral0),
            label: Text(_uploading ? 'Subiendo...' : 'Subir archivo',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700, color: CkColors.neutral0)),
          ),
        ],
      ),
    );
  }

  Future<void> _openSafeFolder(SafeFolder folder) async {
    // Si ya tiene unlock válido, entrar directo
    final existing = ref.read(safeUnlocksProvider)[folder.id];
    if (existing != null && existing.isValid) {
      ref.read(businessStorageFiltersProvider.notifier).state =
          ref.read(businessStorageFiltersProvider).copyWith(safeFolderId: folder.id);
      return;
    }
    // Sino pedir password
    final ok = await showUnlockSafeFolderSheet(context, ref, folder);
    if (ok == true && mounted) {
      ref.read(businessStorageFiltersProvider.notifier).state =
          ref.read(businessStorageFiltersProvider).copyWith(safeFolderId: folder.id);
    }
  }

  Future<void> _createSafeFolder() async {
    await showCreateSafeFolderSheet(context, ref);
  }

  Future<void> _openFile(BusinessFile file) async {
    // Refresca para obtener signed URL
    final detail = await ref.read(businessFileDetailProvider(file.id).future);
    if (detail?.signedUrl == null) return;
    final uri = Uri.parse(detail!.signedUrl!);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _confirmDelete(BusinessFile file) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final card = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Eliminar archivo'),
        content: Text('¿Eliminar "${file.filename}" permanentemente?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: CkColors.error500),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(businessStorageActionsProvider).delete(file.id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error al eliminar: $e'), backgroundColor: CkColors.error500,
        ));
      }
    }
  }
}

class _SafeFolderCard extends StatelessWidget {
  final SafeFolder folder;
  final Color cardBg, border, txt, sub;
  final bool isUnlocked;
  final VoidCallback onTap;
  const _SafeFolderCard({
    required this.folder, required this.cardBg, required this.border,
    required this.txt, required this.sub, required this.isUnlocked, required this.onTap,
  });

  Color get _color {
    try {
      final clean = folder.color.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) { return CkColors.error500; }
  }

  @override
  Widget build(BuildContext context) {
    final color = _color;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 120,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cardBg, borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isUnlocked ? color.withValues(alpha: 0.4) : border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 28, height: 28,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8)),
              child: Icon(
                isUnlocked ? HugeIcons.strokeRoundedFolderOpen : HugeIcons.strokeRoundedSecurityLock,
                color: color, size: 16,
              ),
            ),
            const Spacer(),
            if (isUnlocked)
              Container(
                width: 7, height: 7,
                decoration: const BoxDecoration(color: CkColors.success500, shape: BoxShape.circle),
              ),
          ]),
          const Spacer(),
          Text(folder.displayName,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w700, color: txt),
              maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(isUnlocked ? 'Desbloqueada' : 'Protegida',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: sub)),
        ]),
      ),
    );
  }
}

class _FileCard extends StatelessWidget {
  final BusinessFile file;
  final Color cardBg, border, txt, sub, accent;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  const _FileCard({
    required this.file,
    required this.cardBg, required this.border, required this.txt,
    required this.sub, required this.accent,
    required this.onOpen, required this.onDelete,
  });

  IconData _iconForMime() {
    if (file.isPdf) return HugeIcons.strokeRoundedPdf01;
    if (file.isImage) return HugeIcons.strokeRoundedImage01;
    if (file.isDoc) return HugeIcons.strokeRoundedFile01;
    return HugeIcons.strokeRoundedFile01;
  }

  Color _colorForMime() {
    if (file.isPdf) return CkColors.error500;
    if (file.isImage) return CkColors.success500;
    if (file.isDoc) return CkColors.info500;
    return accent;
  }

  @override
  Widget build(BuildContext context) {
    final color = _colorForMime();
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg, borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
        ),
        child: Row(children: [
          // Thumbnail / icon
          Container(
            width: 52, height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            clipBehavior: Clip.antiAlias,
            child: file.thumbnailUrl != null
                ? CachedNetworkImage(
                    imageUrl: file.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Icon(_iconForMime(), color: color, size: 24),
                  )
                : Icon(_iconForMime(), color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(file.filename, style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14, fontWeight: FontWeight.w700, color: txt), overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Row(children: [
              Text(file.readableSize, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: sub)),
              if (file.category != 'general') ...[
                Text(' · ', style: TextStyle(color: sub)),
                Text(file.category, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: sub)),
              ],
            ]),
          ])),
          IconButton(
            icon: Icon(Icons.more_vert_rounded, color: sub, size: 20),
            onPressed: onDelete,
            tooltip: 'Eliminar',
          ),
        ]),
      ),
    );
  }
}
