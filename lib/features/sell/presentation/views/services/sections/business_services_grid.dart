import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:cached_network_image/cached_network_image.dart';

import 'package:connek_frontend/features/sell/presentation/sheets/business_service_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Services Grid — displayed as a vertical list of horizontal cards
// ─────────────────────────────────────────────────────────────────────────────

class BusinessServicesGrid extends StatelessWidget {
  final List<dynamic> services;
  final bool isDesktop;

  const BusinessServicesGrid({
    super.key,
    required this.services,
    required this.isDesktop,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (services.isEmpty) {
      return _ServiceEmptyState(isDark: isDark);
    }

    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: services.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        return _ServiceListCard(
          service: services[index],
          isDark: isDark,
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty State
// ─────────────────────────────────────────────────────────────────────────────

class _ServiceEmptyState extends StatelessWidget {
  final bool isDark;
  const _ServiceEmptyState({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.03)
            : CkColors.neutral1000.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [CkColors.primary500, CkColors.primary700],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(HugeIcons.strokeRoundedBrain01, color: CkColors.neutral0, size: 28),
          ),
          const SizedBox(height: 12),
          Text(
            'No services yet',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? CkColors.white70 : CkColors.neutral800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Add your first service using the "Add" button above.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Service List Card — horizontal row with image, info, price
// ─────────────────────────────────────────────────────────────────────────────

class _ServiceListCard extends StatelessWidget {
  final Map<String, dynamic> service;
  final bool isDark;

  const _ServiceListCard({required this.service, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final image = service['image'] as String?;
    final name = service['name'] ?? 'Service';
    final rawPrice = service['price'];
    final price = rawPrice?.toString();
    final rawDuration = service['duration'] ?? service['duration_minutes'];
    final duration = rawDuration?.toString();
    final category =
        service['service_category'] ?? service['category'];

    return GestureDetector(
      onTap: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useRootNavigator: true,
          backgroundColor: Colors.transparent,
          builder: (_) => SizedBox(
            height: MediaQuery.of(context).size.height * 0.88,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: BusinessServiceSheet(serviceToEdit: service),
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.08)
                : CkColors.neutral1000.withValues(alpha: 0.07),
          ),
          boxShadow: isDark
              ? []
              : [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: Row(
          children: [
            // Left gradient accent strip
            Container(
              width: 3,
              height: 58,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 14),

            // Image thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 64,
                height: 64,
                color: isDark ? CkBnk.bnk1
                    : CkColors.neutral100,
                child: image != null
                    ? CachedNetworkImage(
                        imageUrl: image,
                        fit: BoxFit.cover,
                        errorWidget: (_, _,  _) => Icon(
                          HugeIcons.strokeRoundedBrain01,
                          color: CkColors.neutral400,
                          size: 26,
                        ),
                      )
                    : Icon(
                        HugeIcons.strokeRoundedBrain01,
                        color: CkColors.neutral400,
                        size: 26,
                      ),
              ),
            ),
            const SizedBox(width: 14),

            // Service info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (category != null)
                        _ServiceBadge(
                          label: category.toString(),
                          color: CkColors.primary500,
                        ),
                      if (duration != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              HugeIcons.strokeRoundedTime01,
                              size: 11,
                              color: CkColors.neutral400,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '$duration min',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 11,
                                color: CkColors.neutral400,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),

            // Price + arrow
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (price != null)
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [CkColors.info500, CkColors.primary500],
                    ).createShader(bounds),
                    child: Text(
                      '\$$price',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: CkColors.neutral0, // overridden by ShaderMask
                      ),
                    ),
                  )
                else
                  Text(
                    '—',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 16,
                      color: CkColors.neutral400,
                    ),
                  ),
                const SizedBox(height: 4),
                Icon(
                  HugeIcons.strokeRoundedArrowRight01,
                  size: 12,
                  color: CkColors.neutral400,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Category / Type Badge
// ─────────────────────────────────────────────────────────────────────────────

class _ServiceBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _ServiceBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
