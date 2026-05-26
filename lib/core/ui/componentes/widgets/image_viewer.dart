import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';


/// Opens a fullscreen image viewer with pinch-to-zoom and Hero animation.
///
/// Usage:
///   AppImageViewer.show(context, imageUrl);
///   AppImageViewer.show(context, imageUrl, heroTag: 'my_tag');
///
/// Or wrap a widget:
///   AppImageViewer.wrap(child: myImage, url: imageUrl, context: context)
class AppImageViewer {
  AppImageViewer._();

  /// Shows the fullscreen viewer for a network image.
  static void show(
    BuildContext context,
    String imageUrl, {
    String? heroTag,
  }) {
    final tag = heroTag ?? 'img_$imageUrl';
    showDialog(
      context: context,
      barrierColor: CkColors.black87,
      builder: (ctx) => _FullscreenImageDialog(url: imageUrl, heroTag: tag),
    );
  }

  /// Wraps [child] in a GestureDetector that opens the fullscreen viewer on tap.
  static Widget wrap({
    required Widget child,
    required String url,
    required BuildContext context,
    String? heroTag,
  }) {
    final tag = heroTag ?? 'img_$url';
    return GestureDetector(
      onTap: () => show(context, url, heroTag: tag),
      child: Hero(tag: tag, child: child),
    );
  }
}

class _FullscreenImageDialog extends StatefulWidget {
  final String url;
  final String heroTag;

  const _FullscreenImageDialog({required this.url, required this.heroTag});

  @override
  State<_FullscreenImageDialog> createState() => _FullscreenImageDialogState();
}

class _FullscreenImageDialogState extends State<_FullscreenImageDialog> {
  final _transformCtrl = TransformationController();
  bool _zoomed = false;

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  void _resetZoom() {
    _transformCtrl.value = Matrix4.identity();
    setState(() => _zoomed = false);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // Tap on background (not on image) to close
      onTap: () => Navigator.pop(context),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            // Full dark background
            Container(color: CkColors.black87),

            // Image
            Center(
              child: GestureDetector(
                // Prevent tap on image from closing (handled by InteractiveViewer)
                onTap: _zoomed ? _resetZoom : null,
                child: InteractiveViewer(
                  transformationController: _transformCtrl,
                  minScale: 0.5,
                  maxScale: 5.0,
                  onInteractionEnd: (details) {
                    final scale = _transformCtrl.value.getMaxScaleOnAxis();
                    setState(() => _zoomed = scale > 1.05);
                  },
                  child: Hero(
                    tag: widget.heroTag,
                    child: CachedNetworkImage(
                      imageUrl: widget.url,
                      fit: BoxFit.contain,
                      placeholder: (_, _) => const SizedBox(
                        width: 60,
                        height: 60,
                        child: CircularProgressIndicator(
                          color: CkColors.white54,
                          strokeWidth: 2,
                        ),
                      ),
                      errorWidget: (_, _, error) => const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(HugeIcons.strokeRoundedImageNotFound01,
                              color: CkColors.white54, size: 48),
                          SizedBox(height: 8),
                          Text('No se pudo cargar',
                              style: TextStyle(color: CkColors.white54)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Close button
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              right: 12,
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: CkColors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(HugeIcons.strokeRoundedCancel01, color: CkColors.neutral0, size: 22),
                ),
              ),
            ),

            // Hint for zoomed state
            if (_zoomed)
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 16,
                left: 0,
                right: 0,
                child: const Center(
                  child: Text(
                    'Toca para restablecer zoom',
                    style: TextStyle(color: CkColors.white54, fontSize: 12),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
