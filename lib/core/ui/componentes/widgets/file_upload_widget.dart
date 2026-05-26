import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'picked_file_data.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
export 'picked_file_data.dart';

/// A reusable file upload widget that picks files, validates them,
/// and optionally uploads to Supabase storage immediately.
///
/// When [autoUpload] is false (default), files are held in memory
/// and the parent must call [uploadFiles] on save.
///
/// When [autoUpload] is true, files are uploaded on pick and
/// [PickedFileData.uploadedUrl] is populated automatically.
class FileUploadWidget extends StatefulWidget {
  /// Allowed file extensions (e.g. `['jpg', 'png', 'mp4']`).
  /// Ignored when [mediaOnly] is true.
  final List<String> allowedExtensions;

  /// Max file size in megabytes per file.
  final int maxFileSizeMB;

  /// Max number of files.
  final int maxFiles;

  /// Supabase storage bucket name.
  final String bucket;

  /// Upload path prefix (e.g. `'135/services/42'`).
  final String pathPrefix;

  /// If true, files upload immediately on pick.
  final bool autoUpload;

  /// When true, only image extensions are allowed (jpg, jpeg, png, webp).
  final bool mediaOnly;

  /// Pre-existing file URLs to display as already-uploaded thumbnails.
  final List<String> initialUrls;

  /// Called every time the file list changes (add/remove/upload).
  final ValueChanged<List<PickedFileData>>? onChanged;

  /// Called when a pre-existing URL from [initialUrls] is removed.
  final ValueChanged<String>? onRemoveUrl;

  const FileUploadWidget({
    super.key,
    this.allowedExtensions = const [],
    this.maxFileSizeMB = 3,
    this.maxFiles = 5,
    required this.bucket,
    required this.pathPrefix,
    this.autoUpload = false,
    this.mediaOnly = false,
    this.initialUrls = const [],
    this.onChanged,
    this.onRemoveUrl,
  });

  /// Uploads a list of pending [PickedFileData] to Supabase storage.
  /// Returns the list of public URLs. Updates [PickedFileData.uploadedUrl]
  /// in place for each successfully uploaded file.
  static Future<List<String>> uploadFiles(
    List<PickedFileData> files, {
    required String bucket,
    required String pathPrefix,
  }) async {
    final storage = Supabase.instance.client.storage.from(bucket);
    final urls = <String>[];

    for (final file in files) {
      if (file.isUploaded) {
        urls.add(file.uploadedUrl!);
        continue;
      }
      try {
        final safeName = file.name
            .replaceAll(RegExp(r'[^\w\-.]'), '_')
            .toLowerCase();
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final path = '$pathPrefix/${timestamp}_$safeName';

        await storage.uploadBinary(
          path,
          file.bytes,
          fileOptions: FileOptions(
            upsert: true,
            contentType: file.mimeType,
          ),
        );

        final publicUrl = storage.getPublicUrl(path);
        file.uploadedUrl = publicUrl;
        urls.add(publicUrl);
      } catch (e) {
        debugPrint('FileUploadWidget: upload failed for ${file.name}: $e');
      }
    }
    return urls;
  }

  @override
  State<FileUploadWidget> createState() => _FileUploadWidgetState();
}

class _FileUploadWidgetState extends State<FileUploadWidget> {
  final List<PickedFileData> _files = [];
  final Set<int> _uploading = {}; // indices currently uploading
  late List<String> _existingUrls;
  final Set<String> _removedUrls = {};

  List<String> get _visibleUrls =>
      _existingUrls.where((u) => !_removedUrls.contains(u)).toList();

  int get _totalCount => _visibleUrls.length + _files.length;
  bool get _canAddMore => _totalCount < widget.maxFiles;

  List<String> get _resolvedExtensions => widget.mediaOnly
      ? const ['jpg', 'jpeg', 'png', 'webp', 'gif', 'mp4', 'mov']
      : widget.allowedExtensions;

  @override
  void initState() {
    super.initState();
    _existingUrls = List<String>.from(widget.initialUrls);
  }

  Future<void> _pickFiles() async {
    if (!_canAddMore) {
      _showSnack('Maximum ${widget.maxFiles} files allowed');
      return;
    }

    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: _resolvedExtensions,
      withData: true,
    );

    if (result == null) return;

    for (final platformFile in result.files) {
      if (!_canAddMore) break;
      if (platformFile.bytes == null) continue;

      final ext = platformFile.extension?.toLowerCase() ?? '';
      final sizeMB = platformFile.size / (1024 * 1024);

      if (sizeMB > widget.maxFileSizeMB) {
        _showSnack('${platformFile.name} exceeds ${widget.maxFileSizeMB}MB limit');
        continue;
      }

      final picked = PickedFileData(
        name: platformFile.name,
        extension: ext,
        bytes: platformFile.bytes!,
      );

      setState(() => _files.add(picked));

      if (widget.autoUpload) {
        _autoUploadFile(_files.length - 1);
      }
    }

    _notifyChanged();
  }

  Future<void> _autoUploadFile(int index) async {
    setState(() => _uploading.add(index));

    try {
      final file = _files[index];
      final urls = await FileUploadWidget.uploadFiles(
        [file],
        bucket: widget.bucket,
        pathPrefix: widget.pathPrefix,
      );
      if (urls.isNotEmpty) {
        _notifyChanged();
      }
    } finally {
      if (mounted) {
        setState(() => _uploading.remove(index));
      }
    }
  }

  void _removeFile(int index) {
    setState(() => _files.removeAt(index));
    _uploading.removeWhere((i) => i >= _files.length);
    _notifyChanged();
  }

  void _removeExistingUrl(String url) {
    setState(() => _removedUrls.add(url));
    widget.onRemoveUrl?.call(url);
  }

  void _notifyChanged() {
    widget.onChanged?.call(List.unmodifiable(_files));
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const kIndigo = CkColors.primary500;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final cardColor = isDark ? CkBnk.bnk1 : CkColors.neutral50;
    final mutedColor = isDark ? CkColors.white38 : CkColors.black38;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;

    final visible = _visibleUrls;
    final totalVisible = visible.length + _files.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // File count badge
        if (totalVisible > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '$totalVisible/${widget.maxFiles}',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: mutedColor,
              ),
            ),
          ),

        // Thumbnails row + add button
        SizedBox(
          height: totalVisible == 0 ? 100 : 90,
          child: totalVisible == 0
              ? _buildEmptyState(cardColor, borderColor, textColor, mutedColor, kIndigo)
              : ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: totalVisible + (_canAddMore ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    // Existing URL thumbnails first
                    if (index < visible.length) {
                      return _buildUrlThumbnail(
                        visible[index],
                        isDark,
                        borderColor,
                      );
                    }
                    // Then picked file thumbnails
                    final fileIndex = index - visible.length;
                    if (fileIndex < _files.length) {
                      return _buildFileThumbnail(
                        fileIndex,
                        isDark,
                        borderColor,
                        kIndigo,
                      );
                    }
                    // Add button
                    return _buildAddButton(cardColor, borderColor, kIndigo);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildUrlThumbnail(String url, bool isDark, Color borderColor) {
    final isPdf = url.toLowerCase().endsWith('.pdf');

    return Stack(
      children: [
        Container(
          width: 90,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: CkColors.success500.withValues(alpha: 0.4),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: isPdf
                ? Container(
                    width: 90,
                    height: 90,
                    color: isDark ? CkBnk.bnk2 : CkColors.neutral200,
                    child: const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(HugeIcons.strokeRoundedPdf01, size: 28, color: CkColors.error500),
                          SizedBox(height: 4),
                          Text('PDF', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  )
                : Image.network(
                    url,
                    width: 90,
                    height: 90,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 90,
                      height: 90,
                      color: isDark ? CkBnk.bnk2 : CkColors.neutral200,
                      child: const Center(
                        child: Icon(HugeIcons.strokeRoundedImageNotFound01, size: 24),
                      ),
                    ),
                  ),
          ),
        ),
        // Remove button
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: () => _removeExistingUrl(url),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: CkColors.neutral1000.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 12, color: CkColors.neutral0),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(
    Color cardColor,
    Color borderColor,
    Color textColor,
    Color mutedColor,
    Color accent,
  ) {
    return GestureDetector(
      onTap: _pickFiles,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(HugeIcons.strokeRoundedImage01, size: 28, color: accent),
            const SizedBox(height: 8),
            Text(
              'Upload images or videos',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: FontWeight.w600,
                color: textColor,
                fontSize: 13,
              ),
            ),
            Text(
              'Max ${widget.maxFiles} files (${widget.maxFileSizeMB}MB each)',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: mutedColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddButton(Color cardColor, Color borderColor, Color accent) {
    return GestureDetector(
      onTap: _pickFiles,
      child: Container(
        width: 90,
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(HugeIcons.strokeRoundedAdd01, size: 24, color: accent),
            const SizedBox(height: 4),
            Text(
              'Add',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFileThumbnail(
    int index,
    bool isDark,
    Color borderColor,
    Color accent,
  ) {
    final file = _files[index];
    final isUploading = _uploading.contains(index);

    return Stack(
      children: [
        Container(
          width: 90,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: file.isUploaded
                  ? CkColors.success500.withValues(alpha: 0.4)
                  : borderColor,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: _buildPreview(file, isDark),
          ),
        ),

        // Upload indicator
        if (isUploading)
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: CkColors.black45,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: CkColors.neutral0,
                  ),
                ),
              ),
            ),
          ),

        // Uploaded check
        if (file.isUploaded && !isUploading)
          Positioned(
            bottom: 4,
            right: 4,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: CkColors.success500,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, size: 10, color: CkColors.neutral0),
            ),
          ),

        // Remove button
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: () => _removeFile(index),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: CkColors.neutral1000.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 12, color: CkColors.neutral0),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPreview(PickedFileData file, bool isDark) {
    if (file.isImage) {
      return Image.memory(
        file.bytes,
        fit: BoxFit.cover,
        width: 90,
        height: 90,
      );
    }

    if (file.isVideo) {
      return Container(
        color: isDark ? CkBnk.bnk2 : CkColors.neutral200,
        child: const Center(
          child: Icon(
            HugeIcons.strokeRoundedVideo01,
            size: 28,
            color: CkColors.primary500,
          ),
        ),
      );
    }

    if (file.isPdf) {
      return Container(
        color: isDark ? CkBnk.bnk2 : CkColors.neutral200,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(HugeIcons.strokeRoundedPdf01, size: 24, color: CkColors.error500),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Generic file
    return Container(
      color: isDark ? CkBnk.bnk2 : CkColors.neutral200,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(HugeIcons.strokeRoundedFile01, size: 24),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                file.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
