import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/services/storage_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Compact list of recent [StorageFile] entries.
/// Shows file-type icon, name, and size per row.
/// Swipe left to reveal Edit and Delete actions.
class RecentFilesList extends StatelessWidget {
  final List<StorageFile> files;
  final void Function(StorageFile file)? onTap;
  final void Function(StorageFile file)? onEdit;
  final void Function(StorageFile file)? onDelete;

  const RecentFilesList({
    super.key,
    required this.files,
    this.onTap,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    if (files.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Text(
          'No files yet',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.42)
                : CkColors.neutral1000.withValues(alpha: 0.42),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor),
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
              _SwipeableFileRow(
                file: files[i],
                isDark: isDark,
                onTap: onTap != null ? () => onTap!(files[i]) : null,
                onEdit: onEdit != null ? () => onEdit!(files[i]) : null,
                onDelete: onDelete != null ? () => onDelete!(files[i]) : null,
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
    );
  }
}

// ─── Swipeable file row ─────────────────────────────────────────────────────

class _SwipeableFileRow extends StatefulWidget {
  final StorageFile file;
  final bool isDark;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _SwipeableFileRow({
    required this.file,
    required this.isDark,
    this.onTap,
    this.onEdit,
    this.onDelete,
  });

  @override
  State<_SwipeableFileRow> createState() => _SwipeableFileRowState();
}

class _SwipeableFileRowState extends State<_SwipeableFileRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;

  static const _actionWidth = 120.0; // total width of both buttons

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _slideAnimation = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-_actionWidth, 0),
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0;
    _controller.value -= delta / _actionWidth;
  }

  void _onDragEnd(DragEndDetails details) {
    if (_controller.value > 0.4 ||
        (details.primaryVelocity ?? 0) < -300) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  void _close() => _controller.reverse();

  @override
  Widget build(BuildContext context) {
    final labelClr = widget.isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedClr = widget.isDark
        ? CkColors.neutral0.withValues(alpha: 0.42)
        : CkColors.neutral1000.withValues(alpha: 0.42);
    final iconInfo = _iconFor(widget.file);

    return SizedBox(
      height: 60,
      child: Stack(
        children: [
          // ── Action buttons (behind) ──
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: _actionWidth,
            child: Row(
              children: [
                // Edit
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      _close();
                      widget.onEdit?.call();
                    },
                    child: Container(
                      color: CkColors.info500,
                      alignment: Alignment.center,
                      child: const Icon(
                        HugeIcons.strokeRoundedEdit01,
                        color: CkColors.neutral0,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                // Delete
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      _close();
                      widget.onDelete?.call();
                    },
                    child: Container(
                      color: CkColors.error500,
                      alignment: Alignment.center,
                      child: const Icon(
                        HugeIcons.strokeRoundedDelete02,
                        color: CkColors.neutral0,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Foreground content (slides left) ──
          ListenableBuilder(
            listenable: _controller,
            builder: (context, child) => Transform.translate(
              offset: _slideAnimation.value,
              child: child!,
            ),
            child: GestureDetector(
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              onTap: () {
                if (_controller.value > 0) {
                  _close();
                } else {
                  widget.onTap?.call();
                }
              },
              child: Container(
                color: widget.isDark
                    ? CkBnk.bnk1
                    : CkColors.neutral0,
                padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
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
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.file.filename,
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
                            widget.file.readableSize,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: mutedClr),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Icon resolver ──────────────────────────────────────────────────────────

({IconData icon, Color color}) _iconFor(StorageFile file) {
  if (file.isPdf) {
    return (icon: HugeIcons.strokeRoundedPdf01, color: CkColors.error500);
  }
  if (file.isImage) {
    return (icon: HugeIcons.strokeRoundedImage01, color: CkColors.info500);
  }
  if (file.isDoc) {
    return (icon: HugeIcons.strokeRoundedFile01, color: CkColors.success500);
  }
  final ext = file.filename.split('.').last.toLowerCase();
  return switch (ext) {
    'xls' || 'xlsx' || 'csv' => (
      icon: HugeIcons.strokeRoundedChartColumn,
      color: CkColors.success500
    ),
    'mp4' || 'mov' || 'avi' => (
      icon: HugeIcons.strokeRoundedPlayCircle,
      color: CkColors.secondary500
    ),
    'zip' || 'rar' || '7z' => (
      icon: HugeIcons.strokeRoundedFolder01,
      color: CkColors.warning500
    ),
    _ => (
      icon: HugeIcons.strokeRoundedFile01,
      color: CkColors.warning500
    ),
  };
}
