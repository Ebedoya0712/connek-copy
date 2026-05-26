import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import '../models/post_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Visor fullscreen de los posts de un negocio (modo TikTok vertical).
/// No reproduce videos por ahora — los marca con icono y muestra el caption.
/// La pantalla principal Discover sí tiene reproducción real.
class BusinessPostViewer extends StatefulWidget {
  final List<Post> posts;
  final int initialIndex;

  const BusinessPostViewer({
    super.key,
    required this.posts,
    this.initialIndex = 0,
  });

  @override
  State<BusinessPostViewer> createState() => _BusinessPostViewerState();
}

class _BusinessPostViewerState extends State<BusinessPostViewer> {
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: CkColors.neutral1000,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            scrollDirection: Axis.vertical,
            itemCount: widget.posts.length,
            itemBuilder: (_, i) => _PostSlide(post: widget.posts[i]),
          ),

          // Close button
          Positioned(
            top: topPad + 12,
            left: 16,
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: CkColors.black45,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: CkColors.neutral0.withValues(alpha: 0.15),
                  ),
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedArrowLeft01,
                  color: CkColors.neutral0,
                  size: 18,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PostSlide extends StatelessWidget {
  final Post post;
  const _PostSlide({required this.post});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Media de fondo
        if (post.imageUrl != null)
          CachedNetworkImage(
            imageUrl: post.imageUrl!,
            fit: BoxFit.cover,
            placeholder: (_, __) => const ColoredBox(color: CkColors.neutral900),
            errorWidget: (_, __, ___) => const ColoredBox(color: CkColors.neutral900),
          )
        else
          Container(
            color: CkBnk.bnk1,
            child: Center(
              child: Icon(
                post.isVideo
                    ? HugeIcons.strokeRoundedVideo01
                    : HugeIcons.strokeRoundedImage01,
                color: CkColors.neutral0.withValues(alpha: 0.25),
                size: 64,
              ),
            ),
          ),

        // Gradient para legibilidad
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  CkColors.neutral1000.withValues(alpha: 0.4),
                  Colors.transparent,
                  Colors.transparent,
                  CkColors.neutral1000.withValues(alpha: 0.85),
                ],
                stops: const [0, 0.18, 0.55, 1.0],
              ),
            ),
          ),
        ),

        // Caption + business
        Positioned(
          left: 18,
          right: 80,
          bottom: 30,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (post.businessName != null) ...[
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: CkColors.neutral0.withValues(alpha: 0.4),
                          width: 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: post.businessImageUrl != null
                          ? CachedNetworkImage(
                              imageUrl: post.businessImageUrl!,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              color: CkColors.neutral0.withValues(alpha: 0.15),
                              child: Center(
                                child: Text(
                                  post.businessName!.isNotEmpty
                                      ? post.businessName![0]
                                      : 'B',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    color: CkColors.neutral0,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        post.businessName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: CkColors.neutral0,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (post.businessVerified) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.verified,
                        color: CkColors.info400,
                        size: 16,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
              ],
              Text(
                post.caption,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.neutral0,
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),

        // Side actions
        Positioned(
          right: 14,
          bottom: 40,
          child: Column(
            children: [
              _SideAction(
                icon: HugeIcons.strokeRoundedFavourite,
                label: post.likesCount.toString(),
              ),
              const SizedBox(height: 18),
              _SideAction(
                icon: HugeIcons.strokeRoundedComment01,
                label: post.commentsCount.toString(),
              ),
              const SizedBox(height: 18),
              _SideAction(
                icon: HugeIcons.strokeRoundedShare05,
                label: 'Share',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SideAction extends StatelessWidget {
  final IconData icon;
  final String label;
  const _SideAction({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: CkColors.neutral1000.withValues(alpha: 0.4),
            shape: BoxShape.circle,
            border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.18)),
          ),
          child: Icon(icon, color: CkColors.neutral0, size: 20),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: CkColors.neutral0,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
