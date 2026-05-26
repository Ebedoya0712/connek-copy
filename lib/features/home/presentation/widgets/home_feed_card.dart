import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ── Data model ────────────────────────────────────────────────────────────────

class HomeFeedPost {
  final String businessName;
  final String category;
  final String timeAgo;
  final bool verified;
  final String content;
  final List<Color> avatarGradient;
  final List<Color> bannerGradient;
  final IconData bannerIcon;
  final String badgeLabel;
  final int likes;
  final int comments;

  const HomeFeedPost({
    required this.businessName,
    required this.category,
    required this.timeAgo,
    required this.verified,
    required this.content,
    required this.avatarGradient,
    required this.bannerGradient,
    required this.bannerIcon,
    required this.badgeLabel,
    required this.likes,
    required this.comments,
  });
}

// ── Mock data ─────────────────────────────────────────────────────────────────

final kMockFeedPosts = <HomeFeedPost>[
  // Post 1 — New service
  const HomeFeedPost(
    businessName: 'Studio Atlas',
    category: 'Architecture',
    timeAgo: '2h ago',
    verified: true,
    content:
        '🏗️ Big news! We are launching our all-new 3D Interior Visualization service.\n\n'
        'Get a photorealistic walkthrough of your space before a single wall is moved — '
        'perfect for homes, offices, and commercial projects.\n\n'
        '→ Book a free consultation through our profile.',
    avatarGradient: [CkColors.info700, CkColors.primary600],
    bannerGradient: [CkColors.info900, CkColors.primary700],
    bannerIcon: HugeIcons.strokeRoundedBriefcase01,
    badgeLabel: 'New service',
    likes: 142,
    comments: 28,
  ),

  // Post 2 — Promotion
  const HomeFeedPost(
    businessName: 'Bloom Beauty Co.',
    category: 'Beauty',
    timeAgo: '5h ago',
    verified: true,
    content:
        '💅 FLASH SALE — this week only!\n\n'
        '30% OFF all manicures, pedicures and facial treatments. '
        'Use code BLOOM30 when booking through Connek.\n\n'
        'Slots are filling fast — grab yours before it\'s gone! 🌸',
    avatarGradient: [CkColors.secondary700, CkColors.secondary600],
    bannerGradient: [CkColors.secondary800, CkColors.secondary500],
    bannerIcon: HugeIcons.strokeRoundedBrain01,
    badgeLabel: 'Promotion',
    likes: 287,
    comments: 54,
  ),

  // Post 3 — Hiring
  const HomeFeedPost(
    businessName: 'Serenity Spa & Massage',
    category: 'Wellness',
    timeAgo: '1d ago',
    verified: false,
    content:
        '✨ We are hiring!\n\n'
        'Serenity Spa is looking for a licensed Massage Therapist to join our team. '
        'Full-time or part-time available.\n\n'
        '✅ Competitive salary\n'
        '✅ Flexible schedule\n'
        '✅ Beautiful work environment\n\n'
        'Send your CV via message or apply through our profile. 💆',
    avatarGradient: [CkColors.success700, CkColors.success600],
    bannerGradient: [CkColors.success800, CkColors.success600],
    bannerIcon: HugeIcons.strokeRoundedBrain01,
    badgeLabel: 'Hiring',
    likes: 63,
    comments: 41,
  ),
];

// ── Card widget ───────────────────────────────────────────────────────────────

class HomeFeedCard extends StatefulWidget {
  final HomeFeedPost post;

  const HomeFeedCard({super.key, required this.post});

  @override
  State<HomeFeedCard> createState() => _HomeFeedCardState();
}

class _HomeFeedCardState extends State<HomeFeedCard> {
  bool _liked = false;
  bool _bookmarked = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final textPrimary = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final textMuted = isDark ? CkColors.neutral400 : CkColors.neutral500;
    final dividerColor =
        isDark ? CkColors.neutral700 : CkColors.neutral200;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: isDark ? 0.3 : 0.07),
            blurRadius: 24,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ─────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Row(
              children: [
                // Avatar
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: widget.post.avatarGradient,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Center(
                    child: Text(
                      widget.post.businessName[0],
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: CkColors.neutral0,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Name + category
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.post.businessName,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (widget.post.verified) ...[
                            const SizedBox(width: 4),
                            Icon(
                              HugeIcons.strokeRoundedCheckmarkBadge01,
                              size: 14,
                              color: CkColors.info500,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            widget.post.category,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: textMuted,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          Text(
                            '  ·  ${widget.post.timeAgo}',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              color: textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Badge
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: widget.post.avatarGradient,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    widget.post.badgeLabel,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: CkColors.neutral0,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Banner ─────────────────────────────────────────────────
          Container(
            height: 160,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: widget.post.bannerGradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Stack(
              children: [
                // Subtle pattern overlay
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: CustomPaint(
                      painter: _DotPatternPainter(
                        color: CkColors.neutral0.withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                ),
                // Center icon
                Center(
                  child: Icon(
                    widget.post.bannerIcon,
                    size: 64,
                    color: CkColors.neutral0.withValues(alpha: 0.35),
                  ),
                ),
                // Top-right glow orb
                Positioned(
                  top: -30,
                  right: -30,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: CkColors.neutral0.withValues(alpha: 0.08),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Body text ──────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Text(
              widget.post.content,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                color: textPrimary,
                height: 1.55,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),

          // ── Divider ────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Divider(color: dividerColor, height: 1, thickness: 1),
          ),

          // ── Actions ────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Row(
              children: [
                // Like
                GestureDetector(
                  onTap: () => setState(() => _liked = !_liked),
                  child: _ActionChip(
                    icon: _liked
                        ? HugeIcons.strokeRoundedHeartAdd
                        : HugeIcons.strokeRoundedHeartbreak,
                    label: '${widget.post.likes + (_liked ? 1 : 0)}',
                    color: _liked
                        ? CkColors.error500
                        : textMuted,
                  ),
                ),
                const SizedBox(width: 16),
                // Comment
                _ActionChip(
                  icon: HugeIcons.strokeRoundedMessage01,
                  label: '${widget.post.comments}',
                  color: textMuted,
                ),
                const SizedBox(width: 16),
                // Share
                _ActionChip(
                  icon: HugeIcons.strokeRoundedShare01,
                  label: 'Share',
                  color: textMuted,
                ),
                const Spacer(),
                // Bookmark
                GestureDetector(
                  onTap: () => setState(() => _bookmarked = !_bookmarked),
                  child: Icon(
                    _bookmarked
                        ? HugeIcons.strokeRoundedBookmark01
                        : HugeIcons.strokeRoundedBookmark02,
                    size: 20,
                    color: _bookmarked
                        ? CkColors.info500
                        : textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Action chip ───────────────────────────────────────────────────────────────

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 12,
            color: color,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// ── Dot pattern painter ───────────────────────────────────────────────────────

class _DotPatternPainter extends CustomPainter {
  final Color color;

  const _DotPatternPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const spacing = 18.0;
    const dotRadius = 1.2;
    for (double x = 0; x < size.width; x += spacing) {
      for (double y = 0; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), dotRadius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotPatternPainter oldDelegate) =>
      oldDelegate.color != color;
}
