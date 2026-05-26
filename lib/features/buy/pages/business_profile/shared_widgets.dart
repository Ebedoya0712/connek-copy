import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ── Design tokens ─────────────────────────────────────────────────────────────
const kBpIndigo = CkColors.primary500;
const kBpViolet = CkColors.secondary500;
const kBpGreen  = CkColors.success500;
const kBpGradient = LinearGradient(
  colors: [kBpIndigo, kBpViolet],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

// ── Stat item ─────────────────────────────────────────────────────────────────
class BpStatItem extends StatelessWidget {
  final String value;
  final String label;
  const BpStatItem(this.value, this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 11,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.5)
                : CkColors.black45,
          ),
        ),
      ],
    );
  }
}

// ── Gradient button ───────────────────────────────────────────────────────────
class BpGradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const BpGradientButton({super.key, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          decoration: BoxDecoration(
            gradient: onTap != null ? kBpGradient : null,
            color: onTap != null ? null : CkColors.neutral500,
            borderRadius: BorderRadius.circular(12),
            boxShadow: onTap != null
                ? [
                    BoxShadow(
                      color: kBpIndigo.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Center(
            child: Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Outlined action button ────────────────────────────────────────────────────
class BpOutlinedButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isDark;
  final VoidCallback? onTap;
  const BpOutlinedButton({
    super.key,
    required this.label,
    required this.icon,
    required this.isDark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final active = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.15)
                : CkColors.neutral1000.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 15,
                color: active
                    ? (isDark ? CkColors.neutral0 : CkColors.black87)
                    : CkColors.neutral500),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: active
                    ? (isDark ? CkColors.neutral0 : CkColors.black87)
                    : CkColors.neutral500,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Save icon button ──────────────────────────────────────────────────────────
class BpSaveButton extends StatelessWidget {
  final int id;
  final AsyncValue<List<Map<String, dynamic>>> bookmarksAsync;
  final bool isDark;
  final bool isBusy;
  final void Function(Map<String, dynamic>? existing) onToggle;

  const BpSaveButton({
    super.key,
    required this.id,
    required this.bookmarksAsync,
    required this.isDark,
    required this.isBusy,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return bookmarksAsync.when(
      data: (bookmarks) {
        final existing =
            bookmarks.cast<Map<String, dynamic>?>().firstWhere(
              (bm) =>
                  bm != null &&
                  (bm['book_business_id'] as num?)?.toInt() == id,
              orElse: () => null,
            );
        final isSaved = existing != null;
        return Container(
          height: 48,
          width: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: isSaved ? kBpGradient : null,
            border: isSaved
                ? null
                : Border.all(
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.15)
                        : CkColors.neutral1000.withValues(alpha: 0.1),
                  ),
          ),
          child: IconButton(
            padding: EdgeInsets.zero,
            icon: Icon(
              isSaved
                  ? HugeIcons.strokeRoundedBookmark01
                  : HugeIcons.strokeRoundedBookmark02,
              size: 20,
              color: isSaved
                  ? CkColors.neutral0
                  : (isDark ? CkColors.white70 : CkColors.black54),
            ),
            onPressed: isBusy ? null : () => onToggle(existing),
          ),
        );
      },
      loading: () => Container(
        height: 48,
        width: 48,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.15)
                : CkColors.neutral1000.withValues(alpha: 0.1),
          ),
        ),
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────────
class BpEmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  const BpEmptyState({super.key, required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kBpIndigo.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(icon,
                  size: 28, color: kBpIndigo.withValues(alpha: 0.5)),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.4)
                    : CkColors.neutral1000.withValues(alpha: 0.4),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Review card ──────────────────────────────────────────────────────────────
class BpReviewCard extends StatelessWidget {
  final String reviewerName;
  final String? reviewerImage;
  final int rating;
  final String content;
  final DateTime? createdAt;

  const BpReviewCard({
    super.key,
    required this.reviewerName,
    this.reviewerImage,
    required this.rating,
    required this.content,
    this.createdAt,
  });

  String _timeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inDays > 365) return '${diff.inDays ~/ 365}y ago';
    if (diff.inDays > 30) return '${diff.inDays ~/ 30}mo ago';
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m ago';
    return 'Just now';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final initials = reviewerName.isNotEmpty
        ? reviewerName[0].toUpperCase()
        : 'C';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: kBpIndigo.withValues(alpha: isDark ? 0.08 : 0.04),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with accent bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        kBpIndigo.withValues(alpha: 0.08),
                        Colors.transparent,
                      ]
                    : [
                        kBpIndigo.withValues(alpha: 0.04),
                        Colors.transparent,
                      ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              children: [
                // Avatar — use the reviewer's profile photo when the
                // backend gives us a usable URL; fall back to the gradient
                // circle with their initial when it's missing.
                _ReviewerAvatar(
                  imageUrl: reviewerImage,
                  initials: initials,
                ),
                const SizedBox(width: 10),

                // Name + time
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reviewerName,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: isDark ? CkColors.neutral0 : CkColors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (createdAt != null) ...[
                        const SizedBox(height: 1),
                        Text(
                          _timeAgo(createdAt!),
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            color: isDark
                                ? CkColors.neutral0.withValues(alpha: 0.35)
                                : CkColors.neutral1000.withValues(alpha: 0.35),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Star rating
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.06)
                        : CkColors.neutral1000.withValues(alpha: 0.04),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ...List.generate(5, (i) {
                        // Solid rounded yellow stars when filled; the same
                        // shape outlined when empty so they line up cleanly.
                        return Padding(
                          padding: EdgeInsets.only(right: i < 4 ? 1 : 0),
                          child: Icon(
                            i < rating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 16,
                            color: i < rating
                                ? CkColors.warning400
                                : (isDark
                                    ? CkColors.neutral0.withValues(alpha: 0.15)
                                    : CkColors.black12),
                          ),
                        );
                      }),
                      const SizedBox(width: 4),
                      Text(
                        rating.toString(),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.6)
                              : CkColors.neutral1000.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Review content
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Text(
              content,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                height: 1.6,
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.65)
                    : CkColors.neutral1000.withValues(alpha: 0.6),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Sliver tab bar delegate ───────────────────────────────────────────────────
class BpTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  const BpTabBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(BpTabBarDelegate old) => old.tabBar != tabBar;
}

/// Avatar used inside [BpReviewCard]. Renders the reviewer's profile photo
/// when [imageUrl] resolves to a network URL; otherwise falls back to the
/// gradient circle with the reviewer's initial so the layout stays consistent
/// for clients whose photo never made it into the response.
class _ReviewerAvatar extends StatelessWidget {
  final String? imageUrl;
  final String initials;

  const _ReviewerAvatar({
    required this.imageUrl,
    required this.initials,
  });

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim() ?? '';
    final hasImage = url.startsWith('http');

    final fallback = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: kBpGradient,
        boxShadow: [
          BoxShadow(
            color: kBpIndigo.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Text(
          initials,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: CkColors.neutral0,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
    );

    if (!hasImage) return fallback;

    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: kBpIndigo.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.cover,
          placeholder: (_, _) => fallback,
          errorWidget: (_, _, _) => fallback,
        ),
      ),
    );
  }
}
