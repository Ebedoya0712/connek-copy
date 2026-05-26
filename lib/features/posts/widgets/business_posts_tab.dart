import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../models/post_model.dart';
import '../providers/posts_provider.dart';
import 'business_post_viewer.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Grid estilo Instagram (3 columnas) con todos los posts de un negocio.
/// Tap → abre el visor fullscreen con el feed del negocio.
class BusinessPostsTab extends ConsumerWidget {
  final int businessId;
  const BusinessPostsTab({super.key, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final postsAsync = ref.watch(businessPostsProvider(businessId));

    return postsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No se pudieron cargar las publicaciones',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.6)
                  : CkColors.neutral1000.withValues(alpha: 0.6),
            ),
          ),
        ),
      ),
      data: (posts) {
        if (posts.isEmpty) return _Empty(isDark: isDark);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 80),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 2,
            crossAxisSpacing: 2,
            childAspectRatio: 1,
          ),
          itemCount: posts.length,
          itemBuilder: (_, i) {
            final p = posts[i];
            return _GridTile(
              post: p,
              isDark: isDark,
              onTap: () => _openViewer(context, posts, i),
            );
          },
        );
      },
    );
  }

  void _openViewer(BuildContext context, List<Post> posts, int initialIndex) {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => BusinessPostViewer(
          posts: posts,
          initialIndex: initialIndex,
        ),
      ),
    );
  }
}

class _GridTile extends StatelessWidget {
  final Post post;
  final bool isDark;
  final VoidCallback onTap;

  const _GridTile({
    required this.post,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final url = post.imageUrl;
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (url != null)
            CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, __) => Container(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.04)
                    : CkColors.neutral1000.withValues(alpha: 0.04),
              ),
              errorWidget: (_, __, ___) => Container(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.04)
                    : CkColors.neutral1000.withValues(alpha: 0.04),
                child: const Center(
                  child: Icon(Icons.broken_image, size: 24),
                ),
              ),
            )
          else
            Container(
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.05)
                  : CkColors.neutral1000.withValues(alpha: 0.05),
              child: Center(
                child: Icon(
                  HugeIcons.strokeRoundedDocumentAttachment,
                  size: 22,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.4)
                      : CkColors.neutral1000.withValues(alpha: 0.35),
                ),
              ),
            ),
          // Video badge
          if (post.isVideo)
            const Positioned(
              top: 6,
              right: 6,
              child: Icon(
                HugeIcons.strokeRoundedVideo01,
                size: 16,
                color: CkColors.neutral0,
                shadows: [
                  Shadow(blurRadius: 4, color: CkColors.black54),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final bool isDark;
  const _Empty({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.06)
                    : CkColors.neutral1000.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
              child: Icon(
                HugeIcons.strokeRoundedImage02,
                size: 28,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.5)
                    : CkColors.neutral1000.withValues(alpha: 0.4),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Sin publicaciones aún',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.6)
                    : CkColors.neutral1000.withValues(alpha: 0.55),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
