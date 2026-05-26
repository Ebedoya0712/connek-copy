import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';
import '../../../core/theme/locale_provider.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/quick_booking_sheet.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/client_service_details_sheet.dart';
import '../models/service_search_item.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isVideoUrl(String url) {
  final lower = url.toLowerCase().split('?').first;
  return lower.endsWith('.mp4') ||
      lower.endsWith('.webm') ||
      lower.endsWith('.mov') ||
      lower.endsWith('.m4v');
}

class SearchResultServiceCard extends ConsumerStatefulWidget {
  final ServiceSearchItem service;

  const SearchResultServiceCard({super.key, required this.service});

  @override
  ConsumerState<SearchResultServiceCard> createState() =>
      _SearchResultServiceCardState();
}

class _SearchResultServiceCardState
    extends ConsumerState<SearchResultServiceCard> {
  VideoPlayerController? _videoController;
  bool _videoInitialized = false;
  bool _videoError = false;
  String? _lastVideoUrl;

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _ensureVideo(String url) async {
    if (_lastVideoUrl == url && _videoController != null) return;
    _lastVideoUrl = url;
    final oldCtrl = _videoController;
    _videoInitialized = false;
    final newCtrl = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      debugPrint('🎬 Service card video init: $url');
      await newCtrl.initialize();
      await newCtrl.setLooping(true);
      await newCtrl.setVolume(0.0);
      await newCtrl.play();
      debugPrint('🎬 Service card video playing');
      _videoController = newCtrl;
      oldCtrl?.dispose();
      if (mounted) setState(() => _videoInitialized = true);
    } catch (e) {
      debugPrint('❌ Service card video failed: $e');
      newCtrl.dispose();
      if (mounted) setState(() => _videoError = true);
    }
  }

  void _onVisibility(VisibilityInfo info) {
    if (!mounted) return;
    final ctrl = _videoController;
    if (ctrl == null || !_videoInitialized) return;
    try {
      if (info.visibleFraction > 0.5) {
        ctrl.play();
      } else {
        ctrl.pause();
      }
    } catch (_) {}
  }

  String _getImageUrl({
    required String? path,
    required String defaultUrl,
    required int businessId,
  }) {
    if (path == null || path.isEmpty) return defaultUrl;
    var trimmed = path.trim();
    // If stored as a JSON array (banner_image can be a list), pick the first item
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List && decoded.isNotEmpty) {
          trimmed = decoded.first.toString();
        }
      } catch (_) {}
    }
    if (trimmed.isEmpty) return defaultUrl;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('assets/')) return defaultUrl;
    var storagePath = trimmed;
    while (storagePath.startsWith('/')) {
      storagePath = storagePath.substring(1);
    }
    if (!storagePath.contains('/') && businessId > 0) {
      storagePath = '$businessId/$storagePath';
    }
    return Supabase.instance.client.storage
        .from('business')
        .getPublicUrl(storagePath);
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final imageUrl = _getImageUrl(
      path: service.serviceImage ??
          service.serviceProfileImage ??
          service.businessBannerImage,
      defaultUrl:
          'https://images.unsplash.com/photo-1600607686527-6fb886090705?q=80&w=2727&auto=format&fit=crop',
      businessId: service.businessId,
    );

    final businessLogoUrl = _getImageUrl(
      path: service.businessProfileImage,
      defaultUrl:
          'https://images.unsplash.com/photo-1560250097-0b93528c311a?q=80&w=2144&auto=format&fit=crop',
      businessId: service.businessId,
    );

    final isVideo = _isVideoUrl(imageUrl);
    if (isVideo) {
      _ensureVideo(imageUrl);
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: Colors.transparent,
          builder: (context) => ClientServiceDetailsSheet(service: service),
        );
      },
      child: Container(
        height: 380,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: isDark ? 0.35 : 0.12),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ── Background image/video ───────────────────────────────
              if (isVideo)
                VisibilityDetector(
                  key: Key('search_svc_vid_${service.serviceId}'),
                  onVisibilityChanged: _onVisibility,
                  child: _videoInitialized && _videoController != null
                      ? FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: _videoController!.value.size.width,
                            height: _videoController!.value.size.height,
                            child: VideoPlayer(_videoController!),
                          ),
                        )
                      : Container(
                          color: CkColors.neutral1000,
                          child: _videoError
                              ? const Center(
                                  child: Icon(HugeIcons.strokeRoundedAlert02,
                                      color: CkColors.white54, size: 32))
                              : const Center(
                                  child: CircularProgressIndicator(
                                      color: CkColors.white54, strokeWidth: 2)),
                        ),
                )
              else
                CachedNetworkImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.cover,
                  errorWidget: (context, error, stackTrace) => CachedNetworkImage(
                    imageUrl:
                        'https://images.unsplash.com/photo-1600607686527-6fb886090705?q=80&w=2727&auto=format&fit=crop',
                    fit: BoxFit.cover,
                  ),
                ),

              // ── Gradient scrim ─────────────────────────────────────────
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Color(0x26000000),
                      Color(0xD6000000),
                    ],
                    stops: [0.0, 0.38, 1.0],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),

              // ── Content ────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top row: type badge + price
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Service badge (indigo gradient)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [CkColors.primary500, CkColors.primary400],
                            ),
                            borderRadius: BorderRadius.circular(50),
                            boxShadow: [
                              BoxShadow(
                                color: CkColors.primary500
                                    .withValues(alpha: 0.40),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                HugeIcons.strokeRoundedPenTool01,
                                color: CkColors.neutral0,
                                size: 13,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                t['search_badge_service'] ?? 'Service',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.neutral0,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Price badge (dark glass pill)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x8C000000),
                            borderRadius: BorderRadius.circular(50),
                            border: Border.all(
                              color: CkColors.neutral0.withValues(alpha: 0.15),
                            ),
                          ),
                          child: Text(
                            '\$${service.servicePrice.toStringAsFixed(2)}',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: CkColors.neutral0,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const Spacer(),

                    // Service name
                    Text(
                      service.serviceName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Business row
                    Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: CkColors.white30,
                            ),
                          ),
                          child: ClipOval(
                            child: CachedNetworkImage(
                              imageUrl: businessLogoUrl,
                              fit: BoxFit.cover,
                              errorWidget: (context, error, stackTrace) => const Icon(
                                HugeIcons.strokeRoundedBuilding01,
                                color: CkColors.neutral0,
                                size: 14,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            service.businessName,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: CkColors.white70,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Book Now button (blue → indigo gradient)
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [CkColors.info500, CkColors.primary500],
                          ),
                          borderRadius: BorderRadius.circular(50),
                          boxShadow: [
                            BoxShadow(
                              color: CkColors.info500
                                  .withValues(alpha: 0.40),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed: () {
                            showModalBottomSheet(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              backgroundColor: Colors.transparent,
                              builder: (context) =>
                                  QuickBookingSheet(service: service),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(50),
                            ),
                            elevation: 0,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                HugeIcons.strokeRoundedCalendar01,
                                color: CkColors.neutral0,
                                size: 15,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                t['search_book_now'] ?? 'Book Now',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.neutral0,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
