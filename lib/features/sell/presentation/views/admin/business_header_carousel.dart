import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Media type detection from URL / path.
enum _MediaKind { image, video }

_MediaKind _kindFor(String url) {
  final lower = url.toLowerCase().split('?').first;
  if (lower.endsWith('.mp4') ||
      lower.endsWith('.mov') ||
      lower.endsWith('.webm') ||
      lower.endsWith('.m4v') ||
      lower.endsWith('.avi')) {
    return _MediaKind.video;
  }
  return _MediaKind.image;
}

/// Header carousel — swipes through images & autoplaying videos.
class BusinessHeaderCarousel extends StatefulWidget {
  final List<String> mediaUrls;
  final String fallbackName;
  final VoidCallback? onAdd;

  const BusinessHeaderCarousel({
    super.key,
    required this.mediaUrls,
    required this.fallbackName,
    this.onAdd,
  });

  @override
  State<BusinessHeaderCarousel> createState() => _BusinessHeaderCarouselState();
}

class _BusinessHeaderCarouselState extends State<BusinessHeaderCarousel> {
  late PageController _pageCtrl;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController();
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.mediaUrls.isEmpty) {
      return _NamePlaceholder(name: widget.fallbackName, onAdd: widget.onAdd);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _pageCtrl,
          itemCount: widget.mediaUrls.length,
          onPageChanged: (i) => setState(() => _currentIndex = i),
          itemBuilder: (_, i) {
            final url = widget.mediaUrls[i];
            if (_kindFor(url) == _MediaKind.video) {
              return _VideoItem(url: url, isActive: _currentIndex == i);
            }
            return CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => _NamePlaceholder(name: widget.fallbackName),
            );
          },
        ),

        // Dots indicator (only if more than 1 item)
        if (widget.mediaUrls.length > 1)
          Positioned(
            bottom: 12, left: 0, right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(widget.mediaUrls.length, (i) {
                final active = _currentIndex == i;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active ? CkColors.neutral0 : CkColors.neutral0.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(3),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Autoplay video item
// ─────────────────────────────────────────────────────────────────────────────

class _VideoItem extends StatefulWidget {
  final String url;
  final bool isActive;
  const _VideoItem({required this.url, required this.isActive});

  @override
  State<_VideoItem> createState() => _VideoItemState();
}

class _VideoItemState extends State<_VideoItem> {
  VideoPlayerController? _ctrl;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      _ctrl = VideoPlayerController.networkUrl(Uri.parse(widget.url))
        ..setVolume(0) // muted autoplay
        ..setLooping(true);
      await _ctrl!.initialize();
      if (!mounted) return;
      setState(() => _initialized = true);
      if (widget.isActive) _ctrl!.play();
    } catch (_) {
      if (mounted) setState(() => _initialized = false);
    }
  }

  @override
  void didUpdateWidget(covariant _VideoItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ctrl == null || !_initialized) return;
    if (widget.isActive && !_ctrl!.value.isPlaying) _ctrl!.play();
    if (!widget.isActive && _ctrl!.value.isPlaying) _ctrl!.pause();
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized || _ctrl == null) {
      return Container(
        color: CkColors.neutral1000,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation(CkColors.neutral0),
          strokeWidth: 2,
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: _ctrl!.value.size.width,
            height: _ctrl!.value.size.height,
            child: VideoPlayer(_ctrl!),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Placeholder when no media
// ─────────────────────────────────────────────────────────────────────────────

class _NamePlaceholder extends StatelessWidget {
  final String name;
  final VoidCallback? onAdd;
  const _NamePlaceholder({required this.name, this.onAdd});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onAdd,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [CkColors.primary500, CkColors.primary600, CkColors.primary700],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.fromLTRB(32, 40, 32, 90),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 34,
                fontWeight: FontWeight.w900,
                color: CkColors.neutral0,
                letterSpacing: -0.5,
                height: 1.1,
                shadows: [
                  Shadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.3),
                    blurRadius: 14,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
            ),
            if (onAdd != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: CkColors.neutral0.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(HugeIcons.strokeRoundedAdd01, size: 14, color: CkColors.neutral0),
                    const SizedBox(width: 6),
                    Text(
                      'Agregar foto o video',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: CkColors.neutral0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
