import 'package:flutter/material.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LeadNewxWidget extends ConsumerWidget {
  final Lead lead;
  const LeadNewxWidget({super.key, required this.lead});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    debugPrint('DEBUG: LeadNewxWidget build. Lead: ${lead.id}');
    // Find service
    final businessData = ref.watch(businessProvider).asData?.value;
    Map<String, dynamic>? service;
    if (businessData != null) {
      try {
        service = businessData.services.firstWhere(
          (s) => s['id'] == lead.serviceId,
          orElse: () => {},
        );
        if (service.isEmpty) service = null;
      } catch (_) {}
    }

    final name = '${lead.clientFirstName} ${lead.clientLastName}'.trim();
    // Use requestBudgetMax if available, else 0
    final amount = (lead.requestBudgetMax ?? 0) / 100.0;

    return GestureDetector(
      onTap: () {
        context.push(
          '/business/leads/details',
          extra: {'lead': lead, 'service': service},
        );
      },
      child: Container(
        width: 160,
        height: 200,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20)),
        child: Stack(
          children: [
            // Background Image with Error Handling
            Positioned.fill(
              child: ClipRRect(
                // Clip the image to the container's border radius
                borderRadius: BorderRadius.circular(20),
                child:
                    (lead.clientImageUrl != null &&
                        lead.clientImageUrl!.isNotEmpty)
                    ? CachedNetworkImage(
                        imageUrl: (lead.clientImageUrl!.startsWith('http')
                            ? lead.clientImageUrl!
                            : 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/${lead.isOboBusiness ? 'business' : 'client'}/${lead.clientId}/${lead.clientImageUrl!}'),
                        fit: BoxFit.cover,
                        color: CkColors.neutral1000.withValues(alpha: 0.3),
                        colorBlendMode: BlendMode.darken,
                        errorWidget: (context, url, error) =>
                            _buildFallback(name),
                        placeholder: (context, url) => Container(
                          color: CkColors.neutral1000,
                          child: const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    : _buildFallback(name),
              ),
            ),
            // Tag
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: CkColors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Cliente',
                  style: const TextStyle(color: CkColors.neutral0, fontSize: 10),
                ),
              ),
            ),
            // Price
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
                  '\$$amount',
                  style: const TextStyle(
                    color: CkColors.neutral0,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            // Name
            Positioned(
              bottom: 12,
              left: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Financial',
                    style: TextStyle(color: CkColors.white70, fontSize: 10),
                  ), // Static tag for now
                  Text(
                    name,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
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

  Widget _buildFallback(String name) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            CkColors.neutral900, // Deep Blue/Black
            CkColors.neutral800,
            CkColors.neutral700, // Blue-ish
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 48,
            fontWeight: FontWeight.bold,
            color: CkColors.white24,
          ),
        ),
      ),
    );
  }
}
