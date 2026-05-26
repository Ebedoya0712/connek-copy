import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:connek_frontend/features/auth/providers/accounts_provider.dart'
    show businessIdProvider, clientIdProvider;
import 'package:connek_frontend/core/services/safe_storage_service.dart';
import 'package:connek_frontend/core/services/storage_service.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_bottom_sheet.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/empty_space.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/texts.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

const _indigo = CkColors.primary500;
const _green = CkColors.success500;
const _red = CkColors.error500;

// ═══════════════════════════════════════════════════════════════════════════════
// Safe Storage Page
// ═══════════════════════════════════════════════════════════════════════════════

class SafeStoragePage extends ConsumerStatefulWidget {
  const SafeStoragePage({super.key});

  @override
  ConsumerState<SafeStoragePage> createState() => _SafeStoragePageState();
}

class _SafeStoragePageState extends ConsumerState<SafeStoragePage> {
  List<SafeFolder>? _folders;
  bool _loading = true;
  String? _error;

  // Unlocked folder state
  SafeFolder? _openFolder;
  SafeUnlockToken? _unlockToken;
  List<StorageFile>? _folderFiles;
  bool _loadingFiles = false;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _loadFolders();
  }

  // ── Data loading ──────────────────────────────────────────────────────────

  Future<void> _loadFolders() async {
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) {
      setState(() {
        _loading = false;
        _error = 'No business selected';
      });
      return;
    }
    try {
      final safe = ref.read(safeStorageServiceProvider);
      final folders = await safe.listFolders(businessId: businessId);
      if (mounted)
        setState(() {
          _folders = folders;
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

  Future<void> _loadFolderFiles() async {
    if (_openFolder == null || _unlockToken == null) return;
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    setState(() => _loadingFiles = true);
    try {
      final storage = ref.read(storageServiceProvider);
      final files = await storage.list(
        bucket: 'business',
        businessId: businessId,
        safeFolderId: _openFolder!.id,
        unlockToken: _unlockToken!.token,
      );
      if (mounted)
        setState(() {
          _folderFiles = files;
          _loadingFiles = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          _loadingFiles = false;
        });
    }
  }

  // ── Create folder ─────────────────────────────────────────────────────────

  void _showCreateSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CreateFolderSheet(
        onCreated: (folder) {
          _loadFolders();
          if (mounted) {
            showAppDialog(
              context: context,
              title: 'Folder created',
              description: '"${folder.displayName}" is ready.',
              icon: HugeIcons.strokeRoundedCheckmarkCircle02,
              accentColor: _green,
            );
          }
        },
      ),
    );
  }

  // ── Unlock folder ─────────────────────────────────────────────────────────

  void _showUnlockSheet(SafeFolder folder) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _UnlockFolderSheet(
        folder: folder,
        onUnlocked: (token) {
          setState(() {
            _openFolder = folder;
            _unlockToken = token;
            _folderFiles = null;
          });
          _loadFolderFiles();
        },
      ),
    );
  }

  // ── Lock / back ───────────────────────────────────────────────────────────

  void _lockFolder() {
    setState(() {
      _openFolder = null;
      _unlockToken = null;
      _folderFiles = null;
    });
  }

  // ── Upload to safe folder ─────────────────────────────────────────────────

  Future<void> _pickAndUpload() async {
    if (_openFolder == null || _unlockToken == null) return;
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    final result = await FilePicker.platform.pickFiles(withData: true);
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.first;
    if (picked.bytes == null) return;

    setState(() => _uploading = true);
    try {
      final storage = ref.read(storageServiceProvider);
      final clientId = ref.read(clientIdProvider);
      await storage.upload(
        bucket: 'business',
        path: '$businessId/safe-files',
        bytes: picked.bytes!,
        filename: picked.name,
        businessId: businessId,
        uploadedBy: clientId,
        safeFolderId: _openFolder!.id,
        unlockToken: _unlockToken!.token,
      );
      await _loadFolderFiles();
      if (mounted) {
        showAppDialog(
          context: context,
          title: 'Upload complete',
          description: '${picked.name} uploaded.',
          icon: HugeIcons.strokeRoundedCheckmarkCircle02,
          accentColor: _green,
        );
      }
    } catch (e) {
      if (mounted) {
        showAppDialog(
          context: context,
          title: 'Upload failed',
          description: e.toString(),
          icon: HugeIcons.strokeRoundedAlert02,
          accentColor: _red,
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  // ── Download ──────────────────────────────────────────────────────────────

  Future<void> _downloadFile(StorageFile file) async {
    final businessId = ref.read(businessIdProvider);
    try {
      final storage = ref.read(storageServiceProvider);
      final url = await storage.getDownloadUrl(
        bucket: 'business',
        path: file.storagePath,
        businessId: businessId,
      );
      if (url != null && mounted) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (mounted) {
        showAppDialog(
          context: context,
          title: 'Download failed',
          description: e.toString(),
          icon: HugeIcons.strokeRoundedAlert02,
          accentColor: _red,
        );
      }
    }
  }

  // ── Delete file ───────────────────────────────────────────────────────────

  Future<void> _deleteFile(StorageFile file) async {
    if (file.id == null || _unlockToken == null) return;
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    await showAppDialog(
      context: context,
      title: 'Delete file?',
      description: 'Delete "${file.filename}"? This cannot be undone.',
      icon: HugeIcons.strokeRoundedDelete02,
      destructive: true,
      okText: 'Delete',
      okCallback: () async {
        if (!mounted) return;
        await showAppAsyncDialog(
          context: context,
          loadingTitle: 'Deleting...',
          loadingDescription: file.filename,
          future: () async {
            final storage = ref.read(storageServiceProvider);
            await storage.deleteFile(
              bucket: 'business',
              businessId: businessId,
              fileId: file.id,
              unlockToken: _unlockToken!.token,
            );
            await _loadFolderFiles();
            return true;
          },
          successTitle: 'File deleted',
          successDescription: '${file.filename} was deleted.',
          failTitle: 'Delete failed',
        );
      },
    );
  }

  void _showEditSheet(StorageFile file) {
    if (file.id == null || _unlockToken == null) return;
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    showAppBottomSheet(
      context: context,
      heightFactor: 0.65,
      child: _SafeEditFileSheet(
        file: file,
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
                unlockToken: _unlockToken!.token,
              );
              await _loadFolderFiles();
              return true;
            },
            successTitle: 'File updated',
            successDescription: '$filename updated successfully.',
            failTitle: 'Update failed',
          );
        },
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral50;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final border = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final labelClr = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final t = ref.watch(translationProvider).value ?? <String, String>{};
    final mutedClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.42)
        : CkColors.neutral1000.withValues(alpha: 0.42);

    return Material(
      color: bg,
      child: Stack(
        children: [
          Column(
            children: [
              const EmptySpace(),

              // ── Header ──
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: HeaderText(
                        _openFolder?.displayName ??
                            (t['safe_storage'] ?? 'Safe Storage'),
                      ),
                    ),
                    if (_openFolder != null)
                      IconButton(
                        onPressed: _lockFolder,
                        icon: const Icon(
                          HugeIcons.strokeRoundedSquareLock01,
                          size: 20,
                          color: _red,
                        ),
                        tooltip: 'Lock',
                      ),
                  ],
                ),
              ),

              // ── Content ──
              Expanded(
                child: _openFolder != null
                    ? _buildFolderFiles(
                        cardBg,
                        border,
                        labelClr,
                        mutedClr,
                        isDark,
                      )
                    : _buildFolderList(
                        cardBg,
                        border,
                        labelClr,
                        mutedClr,
                        isDark,
                      ),
              ),
            ],
          ),

          // ── Upload FAB (only when inside an unlocked folder) ──
          if (_openFolder != null)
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

  // ── Folder list view ──────────────────────────────────────────────────────

  Widget _buildFolderList(
    Color cardBg,
    Color border,
    Color labelClr,
    Color mutedClr,
    bool isDark,
  ) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Text(_error!, style: TextStyle(fontFamily: 'GoogleSansFlex', color: mutedClr)),
      );
    }

    final folders = _folders ?? [];

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      children: [
        // Info card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _indigo.withValues(alpha: isDark ? 0.10 : 0.05),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _indigo.withValues(alpha: 0.15)),
          ),
          child: Row(
            children: [
              const Icon(
                HugeIcons.strokeRoundedShield01,
                size: 18,
                color: _indigo,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Safe folders are password-protected. Files inside are only accessible after unlocking.',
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
        const SizedBox(height: 20),

        // Folder cards
        if (folders.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Column(
              children: [
                Icon(
                  HugeIcons.strokeRoundedSquareLock01,
                  size: 48,
                  color: mutedClr,
                ),
                const SizedBox(height: 12),
                Text(
                  'No safe folders yet',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: mutedClr),
                ),
                const SizedBox(height: 4),
                Text(
                  'Create one to protect your files',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: mutedClr),
                ),
              ],
            ),
          ),

        for (final folder in folders) ...[
          _SafeFolderCard(
            folder: folder,
            cardBg: cardBg,
            border: border,
            labelClr: labelClr,
            mutedClr: mutedClr,
            isDark: isDark,
            onTap: () => _showUnlockSheet(folder),
          ),
          const SizedBox(height: 10),
        ],

        const SizedBox(height: 16),

        // Create button
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: _showCreateSheet,
            icon: const Icon(HugeIcons.strokeRoundedAdd01, size: 18),
            label: Text(
              'Create Safe Folder',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: _indigo,
              side: BorderSide(color: _indigo.withValues(alpha: 0.4)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Files inside unlocked folder ──────────────────────────────────────────

  Widget _buildFolderFiles(
    Color cardBg,
    Color border,
    Color labelClr,
    Color mutedClr,
    bool isDark,
  ) {
    if (_loadingFiles) {
      return const Center(child: CircularProgressIndicator());
    }

    final files = _folderFiles ?? [];

    if (files.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(HugeIcons.strokeRoundedFile01, size: 48, color: mutedClr),
            const SizedBox(height: 12),
            Text(
              'No files in this folder',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: mutedClr),
            ),
            const SizedBox(height: 4),
            Text(
              'Tap + to upload a file',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: mutedClr),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      children: [
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: Column(
            children: [
              for (int i = 0; i < files.length; i++) ...[
                _SafeFileRow(
                  file: files[i],
                  isDark: isDark,
                  labelClr: labelClr,
                  mutedClr: mutedClr,
                  onDownload: () => _downloadFile(files[i]),
                  onEdit: () => _showEditSheet(files[i]),
                  onDelete: () => _deleteFile(files[i]),
                ),
                if (i < files.length - 1)
                  Divider(
                    height: 1,
                    thickness: 0.5,
                    indent: 16,
                    endIndent: 16,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.05)
                        : CkColors.neutral1000.withValues(alpha: 0.05),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 80),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Safe folder card
// ═══════════════════════════════════════════════════════════════════════════════

class _SafeFolderCard extends StatelessWidget {
  final SafeFolder folder;
  final Color cardBg, border, labelClr, mutedClr;
  final bool isDark;
  final VoidCallback onTap;

  const _SafeFolderCard({
    required this.folder,
    required this.cardBg,
    required this.border,
    required this.labelClr,
    required this.mutedClr,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = _parseColor(folder.color);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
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
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                HugeIcons.strokeRoundedSquareLock01,
                color: color,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    folder.displayName,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: labelClr,
                    ),
                  ),
                  Text(
                    'Tap to unlock',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: mutedClr),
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
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// File row inside safe folder
// ═══════════════════════════════════════════════════════════════════════════════

class _SafeFileRow extends StatelessWidget {
  final StorageFile file;
  final bool isDark;
  final Color labelClr, mutedClr;
  final VoidCallback onDownload;
  final VoidCallback onDelete;
  final VoidCallback? onEdit;

  const _SafeFileRow({
    required this.file,
    required this.isDark,
    required this.labelClr,
    required this.mutedClr,
    required this.onDownload,
    required this.onDelete,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final iconInfo = _fileIcon(file);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconInfo.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(iconInfo.icon, color: iconInfo.color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.filename,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: labelClr,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  file.readableSize,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: mutedClr),
                ),
              ],
            ),
          ),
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
          IconButton(
            onPressed: onDelete,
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
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Create folder bottom sheet
// ═══════════════════════════════════════════════════════════════════════════════

class _CreateFolderSheet extends ConsumerStatefulWidget {
  final void Function(SafeFolder folder) onCreated;
  const _CreateFolderSheet({required this.onCreated});

  @override
  ConsumerState<_CreateFolderSheet> createState() => _CreateFolderSheetState();
}

class _CreateFolderSheetState extends ConsumerState<_CreateFolderSheet> {
  final _nameCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final pass = _passCtrl.text;
    final confirm = _confirmCtrl.text;
    if (name.isEmpty) return setState(() => _error = 'Name is required');
    if (pass.length < 4)
      return setState(() => _error = 'Password must be at least 4 characters');
    if (pass != confirm)
      return setState(() => _error = 'Passwords do not match');

    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final safe = ref.read(safeStorageServiceProvider);
      final folder = await safe.createFolder(
        businessId: businessId,
        name: name.toLowerCase().replaceAll(' ', '_'),
        displayName: name,
        password: pass,
      );
      if (mounted) {
        Navigator.pop(context);
        widget.onCreated(folder);
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final cardField = isDark
        ? CkBnk.bnk2
        : CkColors.neutral100;
    final txt = isDark ? CkColors.neutral200 : CkColors.neutral800;
    final sub = isDark ? CkColors.neutral400 : CkColors.neutral500;
    final borderClr = isDark
        ? CkBnk.bnk2
        : CkColors.neutral200;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: borderClr,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _indigo.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    HugeIcons.strokeRoundedSquareLock01,
                    color: _indigo,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Create Safe Folder',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: txt,
                        ),
                      ),
                      Text(
                        'Protected with a password',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: sub),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Fields
            _sheetInput(
              _nameCtrl,
              'Folder name',
              cardField,
              borderClr,
              txt,
              sub,
            ),
            const SizedBox(height: 10),
            _sheetInput(
              _passCtrl,
              'Password',
              cardField,
              borderClr,
              txt,
              sub,
              obscure: _obscure,
              suffix: IconButton(
                icon: Icon(
                  _obscure
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                  color: sub,
                  size: 18,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            const SizedBox(height: 10),
            _sheetInput(
              _confirmCtrl,
              'Confirm password',
              cardField,
              borderClr,
              txt,
              sub,
              obscure: _obscure,
            ),

            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: _red),
              ),
            ],

            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _loading ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: _indigo,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: CkColors.neutral0,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        'Create folder',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Unlock folder bottom sheet
// ═══════════════════════════════════════════════════════════════════════════════

class _UnlockFolderSheet extends ConsumerStatefulWidget {
  final SafeFolder folder;
  final void Function(SafeUnlockToken token) onUnlocked;
  const _UnlockFolderSheet({required this.folder, required this.onUnlocked});

  @override
  ConsumerState<_UnlockFolderSheet> createState() => _UnlockFolderSheetState();
}

class _UnlockFolderSheetState extends ConsumerState<_UnlockFolderSheet> {
  final _passCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_passCtrl.text.isEmpty) return;
    final businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final safe = ref.read(safeStorageServiceProvider);
      final token = await safe.verifyPassword(
        businessId: businessId,
        folderId: widget.folder.id,
        password: _passCtrl.text,
      );
      if (mounted) {
        Navigator.pop(context);
        widget.onUnlocked(token);
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final cardField = isDark
        ? CkBnk.bnk2
        : CkColors.neutral100;
    final txt = isDark ? CkColors.neutral200 : CkColors.neutral800;
    final sub = isDark ? CkColors.neutral400 : CkColors.neutral500;
    final borderClr = isDark
        ? CkBnk.bnk2
        : CkColors.neutral200;
    final color = _parseColor(widget.folder.color);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: borderClr,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                HugeIcons.strokeRoundedSquareLock01,
                color: color,
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.folder.displayName,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: txt,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Enter password to unlock',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: sub),
            ),
            const SizedBox(height: 20),
            _sheetInput(
              _passCtrl,
              'Password',
              cardField,
              borderClr,
              txt,
              sub,
              obscure: _obscure,
              autofocus: true,
              onSubmitted: (_) => _submit(),
              suffix: IconButton(
                icon: Icon(
                  _obscure
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                  color: sub,
                  size: 18,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: _red),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: _loading ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: CkColors.neutral0,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        'Unlock',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Edit file bottom sheet (safe folder variant)
// ═══════════════════════════════════════════════════════════════════════════════

class _SafeEditFileSheet extends StatefulWidget {
  final StorageFile file;
  final Future<void> Function(
    String filename,
    String description,
    List<String> tags,
  )
  onUpdate;

  const _SafeEditFileSheet({required this.file, required this.onUpdate});

  @override
  State<_SafeEditFileSheet> createState() => _SafeEditFileSheetState();
}

class _SafeEditFileSheetState extends State<_SafeEditFileSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _tagsCtrl;
  late final String _extension;
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    final name = widget.file.filename;
    final dotIndex = name.lastIndexOf('.');
    if (dotIndex > 0) {
      _extension = name.substring(dotIndex);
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
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: mutedClr,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Edit File',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: labelClr,
              ),
            ),
            const SizedBox(height: 24),
            _field(
              'Name',
              _nameCtrl,
              fieldBg,
              fieldBorder,
              labelClr,
              suffix: Text(
                _extension,
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: mutedClr),
              ),
            ),
            const SizedBox(height: 16),
            _field(
              'Description',
              _descCtrl,
              fieldBg,
              fieldBorder,
              labelClr,
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            _field(
              'Tags',
              _tagsCtrl,
              fieldBg,
              fieldBorder,
              labelClr,
              hint: 'comma separated, e.g. tax, 2026',
            ),
            const Spacer(),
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
                        'Update',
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

  Widget _field(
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
            suffixIconConstraints: const BoxConstraints(
              minHeight: 0,
              minWidth: 0,
            ),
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

// ═══════════════════════════════════════════════════════════════════════════════
// Shared helpers
// ═══════════════════════════════════════════════════════════════════════════════

Widget _sheetInput(
  TextEditingController c,
  String hint,
  Color card,
  Color border,
  Color txt,
  Color sub, {
  bool obscure = false,
  bool autofocus = false,
  Widget? suffix,
  void Function(String)? onSubmitted,
}) {
  return Container(
    decoration: BoxDecoration(
      color: card,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: border),
    ),
    child: TextField(
      controller: c,
      obscureText: obscure,
      autofocus: autofocus,
      onSubmitted: onSubmitted,
      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: txt),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: sub),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        suffixIcon: suffix,
      ),
    ),
  );
}

({IconData icon, Color color}) _fileIcon(StorageFile file) {
  if (file.isPdf)
    return (icon: HugeIcons.strokeRoundedPdf01, color: CkColors.error500);
  if (file.isImage)
    return (
      icon: HugeIcons.strokeRoundedImage01,
      color: CkColors.info500,
    );
  if (file.isDoc)
    return (
      icon: HugeIcons.strokeRoundedFile01,
      color: CkColors.success500,
    );
  final ext = file.filename.split('.').last.toLowerCase();
  return switch (ext) {
    'xls' || 'xlsx' || 'csv' => (
      icon: HugeIcons.strokeRoundedChartColumn,
      color: CkColors.success500,
    ),
    'mp4' || 'mov' || 'avi' => (
      icon: HugeIcons.strokeRoundedPlayCircle,
      color: CkColors.secondary500,
    ),
    _ => (icon: HugeIcons.strokeRoundedFile01, color: CkColors.warning500),
  };
}

Color _parseColor(String hex) {
  try {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  } catch (_) {
    return CkColors.error500;
  }
}
