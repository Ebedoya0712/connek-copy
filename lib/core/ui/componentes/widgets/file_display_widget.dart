import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// A reusable widget to display a horizontal row of file thumbnails
/// from a list of URLs. Detects type from extension and shows
/// appropriate preview (image, video, PDF, generic file).
class FileDisplayWidget extends StatelessWidget {
  /// List of file URLs to display.
  final List<String> urls;

  /// Height of each thumbnail.
  final double height;

  /// Whether tapping opens the file (fullscreen image or external URL).
  final bool allowOpen;

  /// Border radius for each thumbnail.
  final BorderRadius borderRadius;

  const FileDisplayWidget({
    super.key,
    required this.urls,
    this.height = 100,
    this.allowOpen = true,
    BorderRadius? borderRadius,
  }) : borderRadius = borderRadius ?? const BorderRadius.all(Radius.circular(14));

  static String _ext(String url) {
    try {
      final path = Uri.parse(url).pathSegments.last;
      final dot = path.lastIndexOf('.');
      if (dot == -1) return '';
      return path.substring(dot + 1).toLowerCase();
    } catch (_) {
      return '';
    }
  }

  static bool _isImage(String ext) {
    const exts = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'bmp'};
    return exts.contains(ext);
  }

  static bool _isVideo(String ext) {
    const exts = {'mp4', 'mov', 'avi', 'mkv', 'webm'};
    return exts.contains(ext);
  }

  static bool _isPdf(String ext) => ext == 'pdf';

  void _openFile(BuildContext context, String url, String ext) {
    if (!allowOpen) return;

    if (_isImage(ext)) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => _FullscreenImageViewer(url: url),
      ));
      return;
    }

    // Video, PDF, or other: launch externally
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final url = urls[index];
          final ext = _ext(url);

          return GestureDetector(
            onTap: () => _openFile(context, url, ext),
            child: Container(
              width: height,
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                border: Border.all(
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.08)
                      : CkColors.neutral1000.withValues(alpha: 0.06),
                ),
              ),
              child: ClipRRect(
                borderRadius: borderRadius,
                child: _buildThumbnail(url, ext, isDark),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildThumbnail(String url, String ext, bool isDark) {
    final bgColor = isDark ? CkBnk.bnk2 : CkColors.neutral200;

    if (_isImage(ext)) {
      return CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        width: height,
        height: height,
        placeholder: (_, _) => Container(
          color: bgColor,
          child: const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
        errorWidget: (_, _, _) => Container(
          color: bgColor,
          child: const Center(
            child: Icon(HugeIcons.strokeRoundedImage01, size: 24, color: CkColors.neutral500),
          ),
        ),
      );
    }

    if (_isVideo(ext)) {
      return Container(
        color: bgColor,
        child: const Center(
          child: Icon(
            HugeIcons.strokeRoundedPlayCircle,
            size: 32,
            color: CkColors.primary500,
          ),
        ),
      );
    }

    if (_isPdf(ext)) {
      return Container(
        color: bgColor,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(HugeIcons.strokeRoundedPdf01, size: 28, color: CkColors.error500),
              const SizedBox(height: 4),
              Text(
                'PDF',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: CkColors.neutral500,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Generic file
    return Container(
      color: bgColor,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(HugeIcons.strokeRoundedFile01, size: 28, color: CkColors.neutral500),
            const SizedBox(height: 4),
            Text(
              ext.toUpperCase(),
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: CkColors.neutral500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Simple fullscreen image viewer with pinch-to-zoom.
class _FullscreenImageViewer extends StatelessWidget {
  final String url;
  const _FullscreenImageViewer({required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CkColors.neutral1000,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: CkColors.neutral0),
      ),
      body: Center(
        child: InteractiveViewer(
          child: CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.contain,
            placeholder: (_, _) => const Center(
              child: CircularProgressIndicator(color: CkColors.neutral0),
            ),
            errorWidget: (_, _, _) => const Center(
              child: Icon(Icons.broken_image, color: CkColors.white54, size: 48),
            ),
          ),
        ),
      ),
    );
  }
}
