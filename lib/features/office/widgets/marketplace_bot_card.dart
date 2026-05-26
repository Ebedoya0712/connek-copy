import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

class MarketplaceBotCard extends StatelessWidget {
  final String name;
  final String description;
  final String imageUrl;
  final String? creator;
  final double rating;
  final int userCount;
  final String price;
  final String actionLabel;
  final VoidCallback? onAction;
  final bool subscribed;

  const MarketplaceBotCard({
    super.key,
    required this.name,
    required this.description,
    required this.imageUrl,
    this.creator,
    this.rating = 4.8,
    this.userCount = 5400,
    this.price = '\$0',
    this.actionLabel = 'Get',
    this.onAction,
    this.subscribed = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final border = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final textPrimary = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final textSecondary = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;
    final textTertiary = isDark
        ? CkColors.neutral0.withValues(alpha: 0.3)
        : CkColors.neutral400;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: 0.03),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              image: DecorationImage(
                image: imageUrl.startsWith('http')
                    ? NetworkImage(imageUrl) as ImageProvider
                    : AssetImage(imageUrl),
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 14),

          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Name + price row
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                          height: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Action pill
                    GestureDetector(
                      onTap: onAction,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: subscribed
                              ? (isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.08)
                                  : CkColors.neutral100)
                              : CkColors.primary500,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          subscribed ? 'Active' : actionLabel,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: subscribed ? textSecondary : CkColors.neutral0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                // Creator
                if (creator != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    creator!,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: textTertiary,
                    ),
                  ),
                ],

                const SizedBox(height: 6),

                // Description — 2 lines max
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: textSecondary,
                    height: 1.4,
                  ),
                ),

                const SizedBox(height: 10),

                // Bottom meta row
                Row(
                  children: [
                    // Rating
                    Icon(Icons.star_rounded, size: 14,
                        color: CkColors.warning400),
                    const SizedBox(width: 3),
                    Text(
                      rating.toString(),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Users
                    Icon(Icons.people_outline_rounded, size: 14,
                        color: textTertiary),
                    const SizedBox(width: 3),
                    Text(
                      _formatCount(userCount),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: textTertiary,
                      ),
                    ),
                    const Spacer(),
                    // Price
                    Text(
                      price == '\$0' ? 'Free' : '$price/mo',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: price == '\$0'
                            ? CkColors.success500
                            : textPrimary,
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

  static String _formatCount(int count) {
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}k';
    }
    return count.toString();
  }
}
