import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/ui/componentes/widgets/empty_space.dart';
import '../models/post_model.dart';
import '../providers/business_metrics_provider.dart';
import '../providers/posts_provider.dart';
import '../widgets/business_create_post_sheet.dart';
import '../widgets/metrics_donut_chart.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Social — vista compacta: header + grid de métricas + lista de posts.
/// Sin Scaffold, sin AppBar, sin TabBar. Un solo scroll limpio.
class SocialPage extends ConsumerWidget {
  const SocialPage({super.key});

  Future<void> _openCreate(BuildContext context) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const BusinessCreatePostSheet(),
      );

  Future<void> _openEdit(BuildContext context, Post p) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => BusinessCreatePostSheet(existing: p),
      );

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
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        content: Text(
          'Esta acción no se puede deshacer.',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13.5,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.7)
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
            content: Text(
              success ? 'Publicación eliminada' : 'No se pudo eliminar',
            ),
            backgroundColor: success ? CkColors.success500 : CkColors.error500,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metrics =
        ref.watch(businessMetricsProvider).valueOrNull ?? BusinessMetrics.empty;
    final postsAsync = ref.watch(myBusinessPostsProvider);
    final posts = postsAsync.valueOrNull ?? const [];

    final totalEngagement = posts.fold<int>(
      0,
      (s, p) => s + p.likesCount + p.commentsCount + p.sharesCount,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EmptySpace(height: 170),

          // ── Header: title + Nueva button ────────────────────────────────
          Row(
            children: [
              Expanded(
                child: Text(
                  'Social',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
              ),
              _NewBtn(onTap: () => _openCreate(context)),
            ],
          ),
          const SizedBox(height: 14),

          // ── Compact 2x2 metrics grid ────────────────────────────────────
          GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.55,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _Kpi(
                label: 'Vistas al perfil',
                value: metrics.profileViews.toString(),
                icon: HugeIcons.strokeRoundedEye,
                color: CkColors.primary500,
                isDark: isDark,
              ),
              _Kpi(
                label: 'Publicaciones',
                value: posts.length.toString(),
                icon: HugeIcons.strokeRoundedImage02,
                color: CkColors.secondary500,
                isDark: isDark,
              ),
              _Kpi(
                label: 'Engagement',
                value: totalEngagement.toString(),
                icon: HugeIcons.strokeRoundedFavourite,
                color: CkColors.error500,
                isDark: isDark,
              ),
              _Kpi(
                label: 'Reservas',
                value: metrics.totalBookings.toString(),
                icon: HugeIcons.strokeRoundedCalendarCheckOut01,
                color: CkColors.success500,
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // ── Rendimiento (donut chart) ───────────────────────────────────
          MetricsDonutChart(
            title: 'Rendimiento',
            subtitle: 'Engagement total',
            centerLabel: 'Interacciones',
            segments: [
              DonutSegment(
                label: 'Likes',
                value: posts.fold<int>(0, (s, p) => s + p.likesCount).toDouble(),
                color: CkColors.error500,
              ),
              DonutSegment(
                label: 'Comentarios',
                value: posts.fold<int>(0, (s, p) => s + p.commentsCount).toDouble(),
                color: CkColors.info500,
              ),
              DonutSegment(
                label: 'Shares',
                value: posts.fold<int>(0, (s, p) => s + p.sharesCount).toDouble(),
                color: CkColors.success500,
              ),
              DonutSegment(
                label: 'Vistas',
                value: metrics.profileViews.toDouble(),
                color: CkColors.primary500,
              ),
            ],
          ),
          const SizedBox(height: 18),

          // ── Posts list (compact) ────────────────────────────────────────
          postsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => _Empty(
              icon: HugeIcons.strokeRoundedAlert02,
              text: 'Error al cargar',
              isDark: isDark,
            ),
            data: (items) {
              if (items.isEmpty) {
                return _Empty(
                  icon: HugeIcons.strokeRoundedImage02,
                  text: 'Sin publicaciones aún',
                  isDark: isDark,
                );
              }
              return Column(
                children: [
                  for (final p in items) ...[
                    _PostRow(
                      post: p,
                      isDark: isDark,
                      onEdit: () => _openEdit(context, p),
                      onDelete: () => _confirmDelete(context, ref, p),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// New post button
// ─────────────────────────────────────────────────────────────────────────────

class _NewBtn extends StatelessWidget {
  final VoidCallback onTap;
  const _NewBtn({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [CkColors.primary500, CkColors.primary700],
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              HugeIcons.strokeRoundedAdd01,
              size: 15,
              color: CkColors.neutral0,
            ),
            const SizedBox(width: 5),
            Text(
              'Nueva',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: CkColors.neutral0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// KPI tile (compact grid)
// ─────────────────────────────────────────────────────────────────────────────

class _Kpi extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final bool isDark;

  const _Kpi({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.5)
                      : CkColors.neutral1000.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Compact post row
// ─────────────────────────────────────────────────────────────────────────────

class _PostRow extends StatelessWidget {
  final Post post;
  final bool isDark;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _PostRow({
    required this.post,
    required this.isDark,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Thumbnail
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 56,
              height: 56,
              child: post.imageUrl != null
                  ? CachedNetworkImage(
                      imageUrl: post.imageUrl!,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.05)
                            : CkColors.neutral1000.withValues(alpha: 0.04),
                      ),
                      errorWidget: (_, __, ___) => Container(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.05)
                            : CkColors.neutral1000.withValues(alpha: 0.04),
                        child: const Icon(Icons.broken_image, size: 18),
                      ),
                    )
                  : Container(
                      color: CkColors.primary500.withValues(alpha: 0.10),
                      child: Icon(
                        post.isVideo
                            ? HugeIcons.strokeRoundedVideo01
                            : HugeIcons.strokeRoundedImage01,
                        size: 22,
                        color: CkColors.primary500,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 10),

          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  post.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12.5,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.88)
                        : CkColors.neutral1000.withValues(alpha: 0.82),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _MiniStat(
                      icon: HugeIcons.strokeRoundedFavourite,
                      value: post.likesCount,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 10),
                    _MiniStat(
                      icon: HugeIcons.strokeRoundedComment01,
                      value: post.commentsCount,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 10),
                    _MiniStat(
                      icon: HugeIcons.strokeRoundedShare05,
                      value: post.sharesCount,
                      isDark: isDark,
                    ),
                    if (post.createdAt != null) ...[
                      const Spacer(),
                      Text(
                        _relativeTime(post.createdAt!),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 10.5,
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.4)
                              : CkColors.neutral1000.withValues(alpha: 0.4),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Actions menu
          const SizedBox(width: 6),
          _Menu(onEdit: onEdit, onDelete: onDelete, isDark: isDark),
        ],
      ),
    );
  }

  static String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${dt.day}/${dt.month}';
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final int value;
  final bool isDark;

  const _MiniStat({
    required this.icon,
    required this.value,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final col = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.black45;
    return Row(
      children: [
        Icon(icon, size: 12, color: col),
        const SizedBox(width: 3),
        Text(
          value.toString(),
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: col,
          ),
        ),
      ],
    );
  }
}

class _Menu extends StatelessWidget {
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final bool isDark;

  const _Menu({
    required this.onEdit,
    required this.onDelete,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: Icon(
        HugeIcons.strokeRoundedMoreVerticalCircle01,
        size: 18,
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.55)
            : CkColors.black45,
      ),
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'edit',
          child: Row(
            children: [
              const Icon(HugeIcons.strokeRoundedPencilEdit01, size: 16),
              const SizedBox(width: 10),
              Text('Editar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              const Icon(
                HugeIcons.strokeRoundedDelete02,
                size: 16,
                color: CkColors.error500,
              ),
              const SizedBox(width: 10),
              Text(
                'Eliminar',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.error500),
              ),
            ],
          ),
        ),
      ],
      onSelected: (v) {
        if (v == 'edit') onEdit();
        if (v == 'delete') onDelete();
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty state (compact)
// ─────────────────────────────────────────────────────────────────────────────

class _Empty extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool isDark;

  const _Empty({
    required this.icon,
    required this.text,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.03) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 28,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.35)
                  : CkColors.neutral1000.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 10),
            Text(
              text,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.5)
                    : CkColors.neutral1000.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
