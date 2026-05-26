import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart'
    show businessIdProvider, clientIdProvider;
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/services/storage_service.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─── LOCAL UI MODELS (no backend) ───────────────────────────────────────────

class _FileEntry {
  String name;
  String type;
  String size;
  String? folder;
  DateTime uploadedAt;
  _FileEntry({
    required this.name,
    required this.type,
    this.size = '',
    this.folder,
    DateTime? uploadedAt,
  }) : uploadedAt = uploadedAt ?? DateTime.now();
}

// ─── CONSTANTS ──────────────────────────────────────────────────────────────

const _indigo = CkColors.primary500;
const _green = CkColors.success500;
const _amber = CkColors.warning500;
const _red = CkColors.error500;
const _blue = CkColors.info500;
const _purple = CkColors.secondary500;

String _readableBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(1)} GB';
}

// ─── PAGE ───────────────────────────────────────────────────────────────────

class StoragePage extends ConsumerStatefulWidget {
  const StoragePage({super.key});

  @override
  ConsumerState<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends ConsumerState<StoragePage> {
  List<StorageFile>? _files;
  bool _loading = true;
  String? _error;

  Map<String, dynamic> get t => ref.read(translationProvider).value ?? {};

  @override
  void initState() {
    super.initState();
    _loadFiles();
  }

  Future<void> _loadFiles() async {
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) {
      setState(() {
        _loading = false;
        _error = 'No business selected';
      });
      return;
    }
    try {
      final storage = ref.read(storageServiceProvider);
      final files = await storage.list(
        bucket: 'business',
        businessId: businessId,
        limit: 5,
      );
      if (mounted)
        setState(() {
          _files = files;
          _loading = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _error = e.toString();
          _loading = false;
        });
    }
  }

  bool _uploading = false;

  Future<void> _pickAndUpload() async {
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    final result = await FilePicker.platform.pickFiles(withData: true);
    if (result == null || result.files.isEmpty) return;

    final picked = result.files.first;
    if (picked.bytes == null || picked.name.isEmpty) return;

    setState(() => _uploading = true);
    try {
      final storage = ref.read(storageServiceProvider);
      final clientId = ref.read(clientIdProvider);
      await storage.upload(
        bucket: 'business',
        path: '$businessId/files',
        bytes: picked.bytes!,
        filename: picked.name,
        businessId: businessId,
        uploadedBy: clientId,
      );
      await _loadFiles();
      if (mounted) {
        showAppDialog(
          context: context,
          title: t['upload_complete'] ?? 'Upload complete',
          description: '${picked.name} ${t['uploaded_success'] ?? 'uploaded successfully.'}',
          icon: HugeIcons.strokeRoundedCheckmarkCircle02,
          accentColor: _green,
        );
      }
    } catch (e) {
      debugPrint('[Storage] upload error: $e');
      if (mounted) {
        showAppDialog(
          context: context,
          title: t['upload_failed'] ?? 'Upload failed',
          description: e.toString(),
          icon: HugeIcons.strokeRoundedAlert02,
          accentColor: _red,
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deleteFile(StorageFile file) async {
    if (file.id == null) return;
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    await showAppDialog(
      context: context,
      title: t['delete_file'] ?? 'Delete file?',
      description:
          '${t['delete_file_confirm'] ?? 'Are you sure you want to delete this file? This cannot be undone.'}',
      icon: HugeIcons.strokeRoundedDelete02,
      destructive: true,
      okText: t['delete'] ?? 'Delete',
      okCallback: () async {
        if (!mounted) return;
        await showAppAsyncDialog(
          context: context,
          loadingTitle: t['deleting'] ?? 'Deleting...',
          loadingDescription: file.filename,
          future: () async {
            final storage = ref.read(storageServiceProvider);
            await storage.deleteFile(
              bucket: 'business',
              businessId: businessId,
              fileId: file.id,
            );
            await _loadFiles();
            return true;
          },
          successTitle: t['file_deleted'] ?? 'File deleted',
          successDescription: '${file.filename} ${t['was_deleted'] ?? 'was deleted.'}',
          failTitle: t['delete_failed'] ?? 'Delete failed',
        );
      },
    );
  }

  Future<void> _downloadFile(StorageFile file) async {
    final storage = ref.read(storageServiceProvider);
    final businessId = ref.read(businessIdProvider);
    try {
      final url = await storage.getDownloadUrl(
        bucket: 'business',
        path: file.storagePath,
        businessId: businessId,
      );
      if (url != null && mounted) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('[Storage] download error: $e');
      if (mounted) {
        showAppDialog(
          context: context,
          title: t['download_failed'] ?? 'Download failed',
          description: e.toString(),
          icon: HugeIcons.strokeRoundedAlert02,
          accentColor: _red,
        );
      }
    }
  }

  void _showEditSheet(StorageFile file) {
    if (file.id == null) return;
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    showAppBottomSheet(
      context: context,
      heightFactor: 0.65,
      child: _EditFileSheet(
        file: file,
        t: t,
        onUpdate: (filename, description, tags) async {
          if (mounted) Navigator.of(context, rootNavigator: true).pop();
          if (!mounted) return;
          await showAppAsyncDialog(
            context: context,
            loadingTitle: 'Updating...',
            loadingDescription: filename,
            future: () async {
              final storage = ref.read(storageServiceProvider);
              await storage.updateFile(
                businessId: businessId,
                fileId: file.id!,
                filename: filename,
                description: description,
                tags: tags,
              );
              await _loadFiles();
              return true;
            },
            successTitle: t['file_updated'] ?? 'File updated',
            successDescription: '$filename ${t['updated_success'] ?? 'updated successfully.'}',
            failTitle: t['update_failed'] ?? 'Update failed',
          );
        },
      ),
    );
  }

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    ref.watch(translationProvider); // rebuild on language change
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final border = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final divider = isDark
        ? CkColors.neutral0.withValues(alpha: 0.05)
        : CkColors.neutral1000.withValues(alpha: 0.05);
    final labelClr = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.42)
        : CkColors.neutral1000.withValues(alpha: 0.42);

    // Map StorageFile → _FileEntry for the existing UI widgets
    final safeFiles = _files ?? [];
    final fileEntries = safeFiles
        .map(
          (f) => _FileEntry(
            name: f.filename,
            type: f.isImage ? 'image' : (f.isPdf ? 'pdf' : 'file'),
            size: f.readableSize,
            folder: f.folder.isNotEmpty ? f.folder : null,
            uploadedAt: f.createdAt,
          ),
        )
        .toList();

    // Compute stats from real data
    final fileCount = safeFiles.length;
    final totalBytes = safeFiles.fold<int>(0, (sum, f) => sum + f.sizeBytes);
    final totalSize = _readableBytes(totalBytes);

    return Material(
      color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
      child: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    const EmptySpace(),
                    _PageHeader(isDark: isDark, t: t),
                    const SizedBox(height: 8),

                    // ── Storage overview ──
                    _StorageOverview(
                      cardBg: cardBg,
                      border: border,
                      isDark: isDark,
                      labelClr: labelClr,
                      mutedClr: mutedClr,
                      fileCount: fileCount,
                      totalSize: totalSize,
                      t: t,
                    ),
                    const SizedBox(height: 8),

                    // ── Safe Folders ──
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: GestureDetector(
                        onTap: () => context.push('/office/safe-storage'),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: border),
                            boxShadow: [
                              BoxShadow(
                                color: CkColors.neutral1000.withValues(
                                  alpha: isDark ? 0.18 : 0.04,
                                ),
                                blurRadius: 12,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              _iconPill(
                                HugeIcons.strokeRoundedSquareLock01,
                                _indigo,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t['safe_storage_title'] ?? 'Safe Storage',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: labelClr,
                                      ),
                                    ),
                                    Text(
                                      t['safe_storage_subtitle'] ?? 'Password-protected files',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 12,
                                        color: mutedClr,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                HugeIcons.strokeRoundedArrowRight01,
                                size: 18,
                                color: mutedClr,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ── Recent Files ──
                    DsSectionHeader(
                      text: t['recent_files'] ?? 'Recent Files',
                      small: true,
                      horizontalPadding: 24,
                    ),
                    const SizedBox(height: 8),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_error != null)
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          _error!,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', color: mutedClr, fontSize: 13),
                        ),
                      )
                    else
                      _FilesSection(
                        files: fileEntries,
                        cardBg: cardBg,
                        border: border,
                        divider: divider,
                        labelClr: labelClr,
                        mutedClr: mutedClr,
                        isDark: isDark,
                        t: t,
                        onRemove: (i) {
                          if (_files != null && i < _files!.length)
                            _deleteFile(_files![i]);
                        },
                        onEdit: (i) {
                          if (_files != null && i < _files!.length)
                            _showEditSheet(_files![i]);
                        },
                        onDownload: (i) {
                          if (_files != null && i < _files!.length)
                            _downloadFile(_files![i]);
                        },
                      ),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ],
          ),

          // ── Upload FAB ──
          Positioned(
            bottom: AppComponents.bottomNavBarHeight + 20,
            right: 20,
            child: FloatingActionButton(
              onPressed: _uploading ? null : _pickAndUpload,
              backgroundColor: _indigo,
              child: _uploading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: CkColors.neutral0,
                      ),
                    )
                  : const Icon(
                      HugeIcons.strokeRoundedUpload04,
                      color: CkColors.neutral0,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── PAGE HEADER ────────────────────────────────────────────────────────────

class _PageHeader extends StatelessWidget {
  final bool isDark;
  final Map<String, dynamic> t;

  const _PageHeader({required this.isDark, required this.t});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HeaderText(t['storage'] ?? 'Storage'),
          const SizedBox(height: 3),
          Text(
            t['storage_desc'] ?? 'Store and organize your important business documents.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
          ),
        ],
      ),
    );
  }
}

// ─── STORAGE OVERVIEW ───────────────────────────────────────────────────────

class _StorageOverview extends StatelessWidget {
  final Color cardBg, border, labelClr, mutedClr;
  final bool isDark;
  final int fileCount;
  final String totalSize;
  final Map<String, dynamic> t;

  const _StorageOverview({
    required this.cardBg,
    required this.border,
    required this.isDark,
    required this.labelClr,
    required this.mutedClr,
    required this.fileCount,
    required this.totalSize,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: isDark ? 0.18 : 0.04),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            // Info banner
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              decoration: BoxDecoration(
                color: _indigo.withValues(alpha: isDark ? 0.10 : 0.05),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    HugeIcons.strokeRoundedShield01,
                    size: 16,
                    color: _indigo,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t['docs_encrypted'] ?? 'Your documents are securely stored and encrypted.',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        color: _indigo,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _StatCard(
                    icon: HugeIcons.strokeRoundedFile01,
                    label: t['files'] ?? 'Files',
                    value: '$fileCount',
                    color: _blue,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 12),
                  _StatCard(
                    icon: HugeIcons.strokeRoundedHardDrive,
                    label: t['used'] ?? 'Used',
                    value: totalSize,
                    color: _green,
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final bool isDark;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.10 : 0.06),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.5)
                    : CkColors.black45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── FILES SECTION ──────────────────────────────────────────────────────────

class _FilesSection extends StatelessWidget {
  final List<_FileEntry> files;
  final Color cardBg, border, divider, labelClr, mutedClr;
  final bool isDark;
  final void Function(int) onRemove;
  final void Function(int)? onEdit;
  final void Function(int)? onDownload;
  final Map<String, dynamic> t;

  const _FilesSection({
    required this.files,
    required this.cardBg,
    required this.border,
    required this.divider,
    required this.labelClr,
    required this.mutedClr,
    required this.isDark,
    required this.onRemove,
    required this.t,
    this.onEdit,
    this.onDownload,
  });

  IconData _fileIcon(String type) {
    return switch (type) {
      'pdf' => HugeIcons.strokeRoundedPdf01,
      'image' => HugeIcons.strokeRoundedImage01,
      'spreadsheet' => HugeIcons.strokeRoundedChartColumn,
      _ => HugeIcons.strokeRoundedFile01,
    };
  }

  Color _fileColor(String type) {
    return switch (type) {
      'pdf' => _red,
      'image' => _blue,
      'spreadsheet' => _green,
      _ => _amber,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: isDark ? 0.18 : 0.04),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            for (int i = 0; i < files.length; i++) ...[
              _FileRow(
                entry: files[i],
                icon: _fileIcon(files[i].type),
                iconColor: _fileColor(files[i].type),
                labelClr: labelClr,
                mutedClr: mutedClr,
                isDark: isDark,
                onRemove: () => onRemove(i),
                onEdit: onEdit != null ? () => onEdit!(i) : null,
                onDownload: onDownload != null ? () => onDownload!(i) : null,
              ),
              if (i < files.length - 1)
                Divider(
                  height: 1,
                  thickness: 0.5,
                  indent: 16,
                  endIndent: 16,
                  color: divider,
                ),
            ],

            if (files.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    t['no_files'] ?? 'No files yet',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: mutedClr),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  final _FileEntry entry;
  final IconData icon;
  final Color iconColor, labelClr, mutedClr;
  final bool isDark;
  final VoidCallback onRemove;
  final VoidCallback? onEdit;
  final VoidCallback? onDownload;

  const _FileRow({
    required this.entry,
    required this.icon,
    required this.iconColor,
    required this.labelClr,
    required this.mutedClr,
    required this.isDark,
    required this.onRemove,
    this.onEdit,
    this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          _iconPill(icon, iconColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: labelClr,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  children: [
                    Text(
                      entry.size,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: mutedClr),
                    ),
                    if (entry.folder != null) ...[
                      Text(
                        '  ·  ',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: mutedClr),
                      ),
                      Text(
                        entry.folder!,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: mutedClr),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (onDownload != null)
            IconButton(
              onPressed: onDownload,
              icon: Icon(
                HugeIcons.strokeRoundedDownload04,
                size: 18,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.25)
                    : CkColors.neutral1000.withValues(alpha: 0.22),
              ),
              splashRadius: 18,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            ),
          if (onEdit != null)
            IconButton(
              onPressed: onEdit,
              icon: Icon(
                HugeIcons.strokeRoundedEdit01,
                size: 18,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.25)
                    : CkColors.neutral1000.withValues(alpha: 0.22),
              ),
              splashRadius: 18,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            ),
          _RemoveButton(onTap: onRemove, isDark: isDark),
        ],
      ),
    );
  }
}

// ─── SHARED WIDGETS ─────────────────────────────────────────────────────────

Widget _iconPill(IconData icon, Color color) {
  return Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(icon, color: color, size: 18),
  );
}

class _AddRow extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _AddRow({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(HugeIcons.strokeRoundedAdd01, size: 16, color: _indigo),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _indigo,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemoveButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool isDark;

  const _RemoveButton({required this.onTap, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      icon: Icon(
        HugeIcons.strokeRoundedDelete02,
        size: 18,
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.25)
            : CkColors.neutral1000.withValues(alpha: 0.22),
      ),
      splashRadius: 18,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
    );
  }
}

// ─── EDIT FILE BOTTOM SHEET ────────────────────────────────────────────────

class _EditFileSheet extends StatefulWidget {
  final StorageFile file;
  final Map<String, dynamic> t;
  final Future<void> Function(
    String filename,
    String description,
    List<String> tags,
  )
  onUpdate;

  const _EditFileSheet({required this.file, required this.t, required this.onUpdate});

  @override
  State<_EditFileSheet> createState() => _EditFileSheetState();
}

class _EditFileSheetState extends State<_EditFileSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _tagsCtrl;
  late final String _extension; // preserved, not editable
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    final name = widget.file.filename;
    final dotIndex = name.lastIndexOf('.');
    if (dotIndex > 0) {
      _extension = name.substring(dotIndex); // e.g. ".pdf"
      _nameCtrl = TextEditingController(text: name.substring(0, dotIndex));
    } else {
      _extension = '';
      _nameCtrl = TextEditingController(text: name);
    }
    _descCtrl = TextEditingController(text: widget.file.description);
    _tagsCtrl = TextEditingController(text: widget.file.tags.join(', '));
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_updating) return;
    setState(() => _updating = true);
    final tags = _tagsCtrl.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final fullName = '${_nameCtrl.text.trim()}$_extension';
    await widget.onUpdate(fullName, _descCtrl.text.trim(), tags);
    if (mounted) setState(() => _updating = false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final labelClr = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.42)
        : CkColors.neutral1000.withValues(alpha: 0.42);
    final fieldBg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral1000.withValues(alpha: 0.04);
    final fieldBorder = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.08);

    return Scaffold(
      backgroundColor: bg,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          children: [
            // Drag handle
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: mutedClr,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),

            // Title
            Text(
              widget.t['edit_file'] ?? 'Edit File',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: labelClr,
              ),
            ),
            const SizedBox(height: 24),

            // Fields
            _buildField(
              widget.t['field_name'] ?? 'Name',
              _nameCtrl,
              fieldBg,
              fieldBorder,
              labelClr,
              suffix: Text(
                _extension,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  color: mutedClr,
                ),
              ),
            ),
            const SizedBox(height: 16),
            _buildField(
              widget.t['field_description'] ?? 'Description',
              _descCtrl,
              fieldBg,
              fieldBorder,
              labelClr,
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            _buildField(
              widget.t['field_tags'] ?? 'Tags',
              _tagsCtrl,
              fieldBg,
              fieldBorder,
              labelClr,
              hint: widget.t['field_tags_hint'] ?? 'comma separated, e.g. tax, 2026',
            ),
            const Spacer(),

            // Update button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: _updating ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: _indigo,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _updating
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: CkColors.neutral0,
                        ),
                      )
                    : Text(
                        widget.t['update'] ?? 'Update',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: CkColors.neutral0,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildField(
    String label,
    TextEditingController controller,
    Color bg,
    Color border,
    Color labelClr, {
    int maxLines = 1,
    String? hint,
    Widget? suffix,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: labelClr,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          maxLines: maxLines,
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: labelClr),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: labelClr.withValues(alpha: 0.3),
            ),
            suffixIcon: suffix != null
                ? Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: suffix,
                  )
                : null,
            suffixIconConstraints: const BoxConstraints(minHeight: 0, minWidth: 0),
            filled: true,
            fillColor: bg,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _indigo),
            ),
          ),
        ),
      ],
    );
  }
}
