import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:cached_network_image/cached_network_image.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ServiceMiniCardWidget extends StatelessWidget {
  final Map<String, dynamic> service;
  const ServiceMiniCardWidget({super.key, required this.service});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 200,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.1) : CkColors.neutral200!,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 120,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (service['image'] != null && service['image'].isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: service['image'],
                      fit: BoxFit.cover,
                      errorWidget: (context, url, error) => Container(
                        color: isDark ? CkBnk.bnk1 : CkColors.neutral300,
                        child: Icon(
                          HugeIcons.strokeRoundedPenTool01,
                          color: isDark ? CkColors.white54 : CkColors.neutral600,
                          size: 40,
                        ),
                      ),
                      placeholder: (context, url) => Container(
                        color: isDark ? CkBnk.bnk1 : CkColors.neutral200,
                      ),
                    )
                  else
                    Container(
                      color: isDark ? CkBnk.bnk1 : CkColors.neutral300,
                      child: Icon(
                        HugeIcons.strokeRoundedPenTool01,
                        color: isDark ? CkColors.white54 : CkColors.neutral600,
                        size: 40,
                      ),
                    ),

                  // Date Tag Overlay
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: CkColors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        service['date'] ?? 'Now',
                        style: const TextStyle(
                          color: CkColors.neutral0,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  service['title'] ?? 'Service',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  service['priceRange'] ?? '\$--',
                  style: const TextStyle(
                    color: CkColors.info500,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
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
