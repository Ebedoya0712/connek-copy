import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:connek_frontend/core/ui/componentes/widgets/app_popup_menu.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ClientRequestCard extends StatelessWidget {
  final String title;
  final String status;
  final String description;
  final String date;
  final String time;
  final String businessName;
  final String? avatarUrl;
  final Map<String, dynamic> t;
  final VoidCallback? onDelete;

  const ClientRequestCard({
    super.key,
    required this.title,
    required this.status,
    required this.description,
    required this.date,
    required this.time,
    required this.businessName,
    this.avatarUrl,
    this.t = const {},
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.03) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Column(
          children: [
            // TOP SECTION: IDENTIFIER & STATUS
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  // Text Info
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),

                  // Action Menu
                  AppPopupMenu(
                    items: [
                      if (onDelete != null)
                        AppMenuItem(
                          icon: HugeIcons.strokeRoundedDelete01,
                          label: t['request_action_delete'] ?? 'Delete request',
                          color: CkColors.error500,
                          onTap: onDelete!,
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // MIDDLE SECTION: DESCRIPTION (INTEGRATED MESSAGE BUBBLE)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: isDark ? CkColors.neutral0.withValues(alpha: 0.02) : CkColors.neutral100.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral1000.withValues(alpha: 0.02),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(HugeIcons.strokeRoundedNote01, size: 12, color: AppColors.muted(context)),
                      const SizedBox(width: 6),
                      Text(
                        'MESSAGE',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: AppColors.muted(context),
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    description,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: AppColors.primary(context).withValues(alpha: 0.8),
                      height: 1.5,
                      fontWeight: FontWeight.w400,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            // BOTTOM SECTION: METADATA & BUSINESS
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  // Date/Time Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral1000.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(HugeIcons.strokeRoundedCalendar01, size: 12, color: AppColors.muted(context)),
                        const SizedBox(width: 6),
                        Text(
                          '$date • $time',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.muted(context),
                          ),
                        ),
                      ],
                    ),
                  ),

                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
