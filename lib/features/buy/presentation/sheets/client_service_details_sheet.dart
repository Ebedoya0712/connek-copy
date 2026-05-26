import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/locale_provider.dart';
import '../../../../features/search/models/service_search_item.dart';
import 'details_sheet.dart';
import 'quick_booking_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ClientServiceDetailsSheet extends ConsumerWidget {
  final ServiceSearchItem service;

  const ClientServiceDetailsSheet({super.key, required this.service});

  String _getImageUrl(String? path, String defaultUrl) {
    if (path == null || path.isEmpty) {
      return defaultUrl;
    }

    final trimmed = path.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }

    if (trimmed.startsWith('assets/')) {
      return defaultUrl;
    }

    var storagePath = trimmed;
    while (storagePath.startsWith('/')) {
      storagePath = storagePath.substring(1);
    }

    if (!storagePath.contains('/') && service.businessId > 0) {
      storagePath = '${service.businessId}/$storagePath';
    }

    return Supabase.instance.client.storage
        .from('business')
        .getPublicUrl(storagePath);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ShadTheme.of(context);
    final t = ref.watch(translationProvider).valueOrNull ?? const {};

    final imageUrl = _getImageUrl(
      service.serviceImage ??
          service.serviceProfileImage ??
          service.businessBannerImage,
      'https://images.unsplash.com/photo-1600607686527-6fb886090705?q=80&w=2727&auto=format&fit=crop',
    );

    return DetailsSheet(
      imageUrl: imageUrl,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Service Badge & Price
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              DetailsBadge(
                label: t['service_detail_badge'] ?? 'Professional Service',
              ),
              Text(
                '\$${service.servicePrice.toStringAsFixed(2)}',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Title
          Text(
            service.serviceName,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 28,
              fontWeight: FontWeight.bold,
              height: 1.2,
              color: theme.colorScheme.foreground,
            ),
          ),
          const SizedBox(height: 8),

          // Business Name
          Row(
            children: [
              const Icon(HugeIcons.strokeRoundedBuilding01, size: 16, color: CkColors.neutral500),
              const SizedBox(width: 8),
              Text(
                service.businessName,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  color: CkColors.neutral600,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 24),

          // Description Title
          Text(
            t['service_detail_about'] ?? 'About the service',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.foreground,
            ),
          ),
          const SizedBox(height: 12),

          // Description Body
          Text(
            (service.serviceDescription?.isNotEmpty ?? false)
                ? service.serviceDescription!
                : (t['service_detail_no_description'] ??
                    'No description available for this service.'),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 15,
              height: 1.5,
              color: theme.colorScheme.mutedForeground,
            ),
          ),

          const SizedBox(height: 24),

          // Duration
          Row(
            children: [
              Icon(
                HugeIcons.strokeRoundedTime01,
                color: theme.colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t['service_detail_duration_label'] ?? 'Estimated duration',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: CkColors.neutral600,
                    ),
                  ),
                  Text(
                    (t['service_detail_duration_value'] ?? '{minutes} min')
                        .replaceAll(
                            '{minutes}', '${service.serviceDuration ?? 30}'),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.foreground,
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Gallery
          Text(
            t['service_detail_gallery'] ?? 'Gallery',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.foreground,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 120,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _GalleryPlaceholder(theme: theme),
                const SizedBox(width: 10),
                _GalleryPlaceholder(theme: theme),
                const SizedBox(width: 10),
                _GalleryPlaceholder(theme: theme),
              ],
            ),
          ),

          const SizedBox(height: 100), // Space for bottom bar
        ],
      ),
      bottomActions: Row(
        children: [
          // View service (icon-only) → open the business public profile
          SizedBox(
            width: 54,
            height: 54,
            child: OutlinedButton(
              onPressed: () {
                Navigator.pop(context);
                context.push('/public/business/${service.businessId}');
              },
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                side: BorderSide(color: theme.colorScheme.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Icon(
                HugeIcons.strokeRoundedEye,
                color: theme.colorScheme.foreground,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Chat Button
          Expanded(
            child: SizedBox(
              height: 54,
              child: OutlinedButton(
                onPressed: () {
                  Navigator.pop(context);
                  context.push('/chats/new', extra: {
                    'businessId': service.businessId,
                    'businessName': service.businessName,
                    'initialMessage': (t['service_detail_interest_message'] ??
                            'Hi, I\'m interested in the {serviceName} service.')
                        .replaceAll('{serviceName}', service.serviceName),
                  });
                },
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: theme.colorScheme.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedMessage01,
                      color: theme.colorScheme.foreground,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      t['service_detail_chat'] ?? 'Chat',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.foreground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Schedule Button
          Expanded(
            child: SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => QuickBookingSheet(service: service),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedCalendar01,
                      color: theme.colorScheme.primaryForeground,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      t['service_detail_schedule'] ?? 'Schedule',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primaryForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GalleryPlaceholder extends StatelessWidget {
  final ShadThemeData theme;
  const _GalleryPlaceholder({required this.theme});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 140,
      height: 120,
      decoration: BoxDecoration(
        color: theme.colorScheme.muted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.border,
        ),
      ),
      child: Center(
        child: Icon(
          HugeIcons.strokeRoundedImage01,
          size: 32,
          color: theme.colorScheme.mutedForeground.withValues(alpha: 0.4),
        ),
      ),
    );
  }
}
