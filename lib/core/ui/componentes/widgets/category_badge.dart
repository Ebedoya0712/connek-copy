import 'package:flutter/material.dart';

import 'package:connek_frontend/core/constants/business_categories.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CategoryBadge extends StatelessWidget {
  final String? categoryId;
  final bool showGroup;

  const CategoryBadge({
    super.key,
    required this.categoryId,
    this.showGroup = true,
  });

  @override
  Widget build(BuildContext context) {
    if (categoryId == null || categoryId!.isEmpty) {
      return const SizedBox.shrink();
    }

    final category = BusinessCategories.findById(categoryId!);
    if (category == null) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: CkColors.info400.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: CkColors.info400.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Icon
          Icon(
            category.icon,
            size: 16,
            color: CkColors.info400,
          ),
          const SizedBox(width: 6),

          // Category Name
          Text(
            category.name,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: CkColors.info400,
            ),
          ),

          // Group Tag (Optional)
          if (showGroup) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isDark
                    ? CkColors.neutral0.withValues(alpha: 0.1)
                    : CkColors.neutral500.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                category.group,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 9,
                  color: CkColors.neutral600,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// Widget for "Cliente" badge
class ClientBadge extends StatelessWidget {
  const ClientBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: CkColors.info500.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CkColors.info500.withValues(alpha: 0.3), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('👤', style: TextStyle(fontSize: 14)),
          const SizedBox(width: 4),
          Text(
            'Cliente',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              color: CkColors.info500,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
