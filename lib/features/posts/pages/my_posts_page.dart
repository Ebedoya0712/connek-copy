import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import '../models/post_model.dart';
import '../providers/posts_provider.dart';
import '../widgets/business_create_post_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class MyPostsPage extends ConsumerWidget {
  const MyPostsPage({super.key});

  Future<void> _openCreate(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const BusinessCreatePostSheet(),
    );
  }

  Future<void> _openEdit(BuildContext context, Post p) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BusinessCreatePostSheet(existing: p),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, Post p) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Text(
          'Eliminar publicación',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        content: Text(
          'Esta acción no se puede deshacer. ¿Quieres continuar?',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 14,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.75)
                : CkColors.neutral1000.withValues(alpha: 0.7),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: CkColors.error500,
              foregroundColor: CkColors.neutral0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (ok == true) {
      final success =
          await ref.read(myBusinessPostsProvider.notifier).deletePost(p.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success
                ? 'Publicación eliminada'
                : 'No se pudo eliminar la publicación'),
            backgroundColor: success ? CkColors.success500 : CkColors.error500,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final postsAsync = ref.watch(myBusinessPostsProvider);

    return Scaffold(
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral50,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(
            HugeIcons.strokeRoundedArrowLeft01,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        title: Text(
          'Mis publicaciones',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: CkColors.primary500,
        foregroundColor: CkColors.neutral0,
        onPressed: () => _openCreate(context),
        icon: const Icon(HugeIcons.strokeRoundedAdd01),
        label: Text(
          'Nueva',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: postsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Error al cargar publicaciones: $e',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.7)
                    : CkColors.neutral1000.withValues(alpha: 0.7),
              ),
            ),
          ),
        ),
        data: (posts) {
          if (posts.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: DsEmptyState.withAction(
                  icon: HugeIcons.strokeRoundedImage02,
                  text: 'Aún no tienes publicaciones',
                  hint: 'Comparte fotos, videos y novedades de tu negocio en el feed Discover.',
                  actionLabel: 'Crear primera publicación',
                  onAction: () => _openCreate(context),
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(myBusinessPostsProvider),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: posts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => _PostCard(
                post: posts[i],
                isDark: isDark,
                onEdit: () => _openEdit(context, posts[i]),
                onDelete: () => _confirmDelete(context, ref, posts[i]),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _PostCard extends StatelessWidget {
  final Post post;
  final bool isDark;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _PostCard({
    required this.post,
    required this.isDark,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.04)
            : CkColors.neutral0,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Media preview
          if (post.hasMedia)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
              child: AspectRatio(
                aspectRatio: 16 / 10,
                child: post.imageUrl != null
                    ? CachedNetworkImage(
                        imageUrl: post.imageUrl!,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.04)
                              : CkColors.neutral1000.withValues(alpha: 0.03),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.04)
                              : CkColors.neutral1000.withValues(alpha: 0.03),
                          child: const Center(
                            child: Icon(Icons.broken_image, size: 28),
                          ),
                        ),
                      )
                    : Container(
                        color: CkColors.neutral1000,
                        child: const Center(
                          child: Icon(
                            HugeIcons.strokeRoundedVideo01,
                            color: CkColors.neutral0,
                            size: 36,
                          ),
                        ),
                      ),
              ),
            ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Tipo + acciones
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: CkColors.primary500.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        post.postType.label.toUpperCase(),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: CkColors.primary500,
                        ),
                      ),
                    ),
                    const Spacer(),
                    _IconBtn(
                      icon: HugeIcons.strokeRoundedPencilEdit01,
                      onTap: onEdit,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 6),
                    _IconBtn(
                      icon: HugeIcons.strokeRoundedDelete02,
                      color: CkColors.error500,
                      onTap: onDelete,
                      isDark: isDark,
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Caption
                Text(
                  post.caption,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13.5,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.85)
                        : CkColors.neutral1000.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 10),

                // Stats
                Row(
                  children: [
                    _Stat(
                      icon: HugeIcons.strokeRoundedFavourite,
                      value: post.likesCount,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 16),
                    _Stat(
                      icon: HugeIcons.strokeRoundedComment01,
                      value: post.commentsCount,
                      isDark: isDark,
                    ),
                    const Spacer(),
                    if (post.createdAt != null)
                      Text(
                        _relativeTime(post.createdAt!),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.4)
                              : CkColors.neutral1000.withValues(alpha: 0.4),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'ahora';
    if (diff.inMinutes < 60) return 'hace ${diff.inMinutes}m';
    if (diff.inHours < 24) return 'hace ${diff.inHours}h';
    if (diff.inDays < 7) return 'hace ${diff.inDays}d';
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}

class _IconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;
  final bool isDark;

  const _IconBtn({
    required this.icon,
    required this.onTap,
    required this.isDark,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: (color ?? (isDark ? CkColors.neutral0 : CkColors.neutral1000))
              .withValues(alpha: isDark ? 0.10 : 0.06),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 16,
          color: color ?? (isDark ? CkColors.neutral0 : CkColors.black87),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final int value;
  final bool isDark;

  const _Stat({
    required this.icon,
    required this.value,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 14,
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.5)
              : CkColors.neutral1000.withValues(alpha: 0.5),
        ),
        const SizedBox(width: 4),
        Text(
          value.toString(),
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.6)
                : CkColors.neutral1000.withValues(alpha: 0.55),
          ),
        ),
      ],
    );
  }
}

