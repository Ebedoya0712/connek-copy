import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ClientLeadCardWidget extends StatelessWidget {
  final Map<String, dynamic> lead;
  final double? width;
  final double? height;

  const ClientLeadCardWidget({
    super.key,
    required this.lead,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width ?? 160,
      height: height ?? 200,
      child: Container(
        margin: const EdgeInsets.only(right: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor, // Adaptive bg
          borderRadius: BorderRadius.circular(20),
          image: DecorationImage(
            image:
                (lead['image'] != null &&
                    lead['image'].toString().startsWith('http'))
                ? NetworkImage(lead['image'])
                : const AssetImage('assets/images/placeholder_user.png')
                      as ImageProvider,
            fit: BoxFit.cover,
            onError: (exception, stackTrace) {
              // Fail silently
            },
            colorFilter: ColorFilter.mode(
              CkColors.neutral1000.withValues(alpha: 0.2),
              BlendMode.darken,
            ),
          ),
        ),
        child: Stack(
          children: [
            // Labels
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: CkColors.neutral800.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Lead',
                  style: TextStyle(
                    color: CkColors.neutral0,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: CkColors.success500,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '\$${lead['amount'] ?? '0'}',
                  style: const TextStyle(
                    color: CkColors.neutral0,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            // Name and Role
            Positioned(
              bottom: 12,
              left: 12,
              right: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    lead['role'] ?? 'Role',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.white70,
                      fontSize: 10,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    lead['name'] ?? 'Name',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
