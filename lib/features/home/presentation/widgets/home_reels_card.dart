import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../../discover/discover_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class HomeReelsCard extends StatefulWidget {
  final DiscoverPost post;

  const HomeReelsCard({super.key, required this.post});

  @override
  State<HomeReelsCard> createState() => _HomeReelsCardState();
}

class _HomeReelsCardState extends State<HomeReelsCard>
    with SingleTickerProviderStateMixin {
  bool _liked = false;
  bool _bookmarked = false;
  bool _showHeartOverlay = false;
  bool _isDescriptionExpanded = false;

  VideoPlayerController? _videoController;
  bool _videoInitialized = false;
  bool _videoError = false;

  late AnimationController _heartAnimCtrl;
  late Animation<double> _heartScale;

  @override
  void initState() {
    super.initState();
    _heartAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _heartScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.3), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.3, end: 1.0), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
    ]).animate(CurvedAnimation(parent: _heartAnimCtrl, curve: Curves.easeOut));

    if (widget.post.isVideo) {
      _initVideo();
    }
  }

  Future<void> _initVideo() async {
    _videoController = VideoPlayerController.networkUrl(
      Uri.parse(widget.post.videoUrl!),
    );

    try {
      await _videoController!.initialize();
      _videoController!.setLooping(true);
      _videoController!.setVolume(1.0); // Full volume for reels
      if (mounted) {
        setState(() => _videoInitialized = true);
      }
    } catch (_) {
      if (mounted) setState(() => _videoError = true);
    }
  }

  @override
  void dispose() {
    _heartAnimCtrl.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  void _doubleTapLike() {
    if (!_liked) setState(() => _liked = true);
    setState(() => _showHeartOverlay = true);
    _heartAnimCtrl.forward(from: 0).then((_) {
      if (mounted) setState(() => _showHeartOverlay = false);
    });
  }

  void _onVisibilityChanged(VisibilityInfo info) {
    if (_videoController == null || !_videoInitialized) return;
    final visible = info.visibleFraction > 0.5;
    if (visible) {
      _videoController!.play();
    } else {
      _videoController!.pause();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Media background
    Widget background;
    if (widget.post.isVideo) {
      background = VisibilityDetector(
        key: Key('reels_video_${widget.post.id}'),
        onVisibilityChanged: _onVisibilityChanged,
        child: _videoInitialized && _videoController != null
            ? Container(
                color: CkColors.neutral1000,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: SizedBox(
                    width: _videoController!.value.size.width,
                    height: _videoController!.value.size.height,
                    child: VideoPlayer(_videoController!),
                  ),
                ),
              )
            : Container(
                color: CkColors.neutral1000,
                child: _videoError
                    ? const Center(
                        child: Icon(
                          HugeIcons.strokeRoundedAlert02,
                          color: CkColors.white54,
                          size: 40,
                        ),
                      )
                    : const Center(
                        child: CircularProgressIndicator(color: CkColors.neutral0),
                      ),
              ),
      );
    } else {
      background = Container(
        color: CkColors.neutral1000,
        child: CachedNetworkImage(
          imageUrl: widget.post.imageUrl ?? '',
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorWidget: (context, _, __) => const Center(
            child: Icon(
              HugeIcons.strokeRoundedImage01,
              color: CkColors.white54,
              size: 40,
            ),
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // Responsive full background media
        GestureDetector(onDoubleTap: _doubleTapLike, child: background),

        // Gradient overlay for bottom readability
        const Align(
          alignment: Alignment.bottomCenter,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.transparent, CkColors.black87, CkColors.neutral1000],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: SizedBox(width: double.infinity, height: 250),
          ),
        ),

        // Heart animation
        if (_showHeartOverlay)
          Center(
            child: ScaleTransition(
              scale: _heartScale,
              child: Icon(
                HugeIcons.strokeRoundedFavourite,
                size: 100,
                color: CkColors.neutral0.withOpacity(0.9),
              ),
            ),
          ),

        // Main UI Overlay — positioned at bottom, no SafeArea (parent Scaffold handles it)
        Positioned(
          left: 16,
          right: 20,
          bottom: 80,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Info Section (Left) — uses Flexible to prevent overflow
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header User / Business Info
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: widget.post.avatarGradient,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              widget.post.businessInitial,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: CkColors.neutral0,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      widget.post.businessName,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: CkColors.neutral0,
                                        shadows: [
                                          const Shadow(
                                            color: CkColors.black45,
                                            blurRadius: 2,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (widget.post.verified) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      HugeIcons.strokeRoundedCheckmarkBadge01,
                                      size: 14,
                                      color: CkColors.info500,
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                '${widget.post.category} · ${widget.post.timeAgo}',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 12,
                                  color: CkColors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Description — expands on tap. When expanded the
                    // description is wrapped in a bounded scroll so very
                    // long captions can be read without pushing the CTA
                    // off-screen and without fighting the parent PageView
                    // (BouncingScrollPhysics overflows back to the parent
                    // when the inner scroll hits its bounds).
                    GestureDetector(
                      onTap: () => setState(
                        () => _isDescriptionExpanded = !_isDescriptionExpanded,
                      ),
                      child: _isDescriptionExpanded
                          ? ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight:
                                    MediaQuery.sizeOf(context).height * 0.35,
                              ),
                              child: SingleChildScrollView(
                                physics: const BouncingScrollPhysics(
                                  parent: AlwaysScrollableScrollPhysics(),
                                ),
                                child: Text(
                                  widget.post.description,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 14,
                                    color: CkColors.neutral0,
                                    shadows: [
                                      const Shadow(
                                          color: CkColors.black45,
                                          blurRadius: 3),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : Text(
                              widget.post.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 14,
                                color: CkColors.neutral0,
                                shadows: [
                                  const Shadow(
                                      color: CkColors.black45, blurRadius: 3),
                                ],
                              ),
                            ),
                    ),

                    const SizedBox(height: 14),

                    // CTA Button
                    GestureDetector(
                      onTap: () {
                        final post = widget.post;
                        if (post.businessId != null && post.businessId! > 0) {
                          context.push('/public/business/${post.businessId}');
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: widget.post.postType.gradient,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.post.ctaLabel,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: CkColors.neutral0,
                              ),
                            ),
                            if (widget.post.price != null) ...[
                              const SizedBox(width: 6),
                              Container(
                                width: 4,
                                height: 4,
                                decoration: const BoxDecoration(
                                  color: CkColors.neutral0,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                widget.post.price!,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: CkColors.neutral0,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),

              // Actions Section (Right)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ActionIcon(
                    icon: _liked
                        ? Icons.favorite
                        : HugeIcons.strokeRoundedFavourite,
                    label: '${widget.post.likes + (_liked ? 1 : 0)}',
                    color: _liked ? CkColors.error500 : CkColors.neutral0,
                    onTap: () => setState(() => _liked = !_liked),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionIcon({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Icon(
            icon,
            size: 32,
            color: color,
            shadows: const [Shadow(color: CkColors.black45, blurRadius: 4)],
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: CkColors.neutral0,
              shadows: const [Shadow(color: CkColors.black54, blurRadius: 2)],
            ),
          ),
        ],
      ),
    );
  }
}
