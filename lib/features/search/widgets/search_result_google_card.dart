import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';
import '../../../core/theme/locale_provider.dart';

import '../models/business_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isVideoUrl(String url) {
  final lower = url.toLowerCase().split('?').first;
  return lower.endsWith('.mp4') ||
      lower.endsWith('.webm') ||
      lower.endsWith('.mov') ||
      lower.endsWith('.m4v');
}

class SearchResultGoogleCard extends ConsumerStatefulWidget {
  final Business business;

  const SearchResultGoogleCard({super.key, required this.business});

  @override
  ConsumerState<SearchResultGoogleCard> createState() =>
      _SearchResultGoogleCardState();
}

class _SearchResultGoogleCardState
    extends ConsumerState<SearchResultGoogleCard> {
  Business get business => widget.business;
  bool get isGoogleResult => business.id < 0;

  VideoPlayerController? _videoCtrl;
  bool _videoReady = false;
  String? _videoUrl;

  @override
  void dispose() {
    _videoCtrl?.dispose();
    super.dispose();
  }

  Future<void> _ensureVideo(String url) async {
    if (_videoUrl == url && _videoCtrl != null) return;
    _videoUrl = url;
    final oldCtrl = _videoCtrl;
    _videoReady = false;
    final newCtrl = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      debugPrint('🎬 Search card video init: $url');
      await newCtrl.initialize();
      await newCtrl.setLooping(true);
      await newCtrl.setVolume(0.0);
      await newCtrl.play();
      debugPrint(
          '🎬 Search card video playing (size=${newCtrl.value.size})');
      _videoCtrl = newCtrl;
      oldCtrl?.dispose();
      if (mounted) setState(() => _videoReady = true);
    } catch (e) {
      debugPrint('❌ Search card video failed: $e');
      newCtrl.dispose();
    }
  }

  void _onVisibility(VisibilityInfo info) {
    if (!mounted) return;
    final ctrl = _videoCtrl;
    if (ctrl == null || !_videoReady) return;
    try {
      if (info.visibleFraction > 0.5) {
        ctrl.play();
      } else {
        ctrl.pause();
      }
    } catch (_) {}
  }

  String _getImageUrl(String? path, String defaultUrl) {
    if (path == null || path.isEmpty) {
      return defaultUrl;
    }

    var trimmed = path.trim();
    // Parse JSON array (e.g. banner_image = ["img.jpg","video.mp4"])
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

    if (trimmed.startsWith('assets/')) {
      return defaultUrl;
    }

    var storagePath = trimmed;
    while (storagePath.startsWith('/')) {
      storagePath = storagePath.substring(1);
    }

    if (!storagePath.contains('/') && business.id > 0) {
      storagePath = '${business.id}/$storagePath';
    }

    return Supabase.instance.client.storage
        .from('business')
        .getPublicUrl(storagePath);
  }

  Future<void> _launchMap(BuildContext context, String address) async {
    final query = Uri.encodeComponent(address);
    final url = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw Exception('Could not launch $url');
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not launch map: $e')));
      }
    }
  }

  Future<void> _launchUrlDirect(BuildContext context, String urlString) async {
    final url = Uri.parse(urlString);
    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw Exception('Could not launch $url');
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not launch URL: $e')));
      }
    }
  }

  /// Opens a Google result. Strategy:
  /// 1. If `business.url` is a valid http(s) URL → open it directly.
  /// 2. Otherwise → search Google Maps for "businessName + address/city".
  ///    Falls back to just the business name if no address.
  Future<void> _openGoogleResult(BuildContext context) async {
    final url = business.url?.trim() ?? '';
    if (url.isNotEmpty &&
        (url.startsWith('http://') || url.startsWith('https://'))) {
      await _launchUrlDirect(context, url);
      return;
    }

    // Build a useful query: name + first address/city
    final addr = business.addresses.isNotEmpty
        ? business.addresses.first
        : null;
    final addrText = addr != null
        ? [addr.address, addr.city]
            .where((s) => s.trim().isNotEmpty)
            .join(', ')
        : '';
    final query = [business.name, addrText]
        .where((s) => s.trim().isNotEmpty)
        .join(' ')
        .trim();
    final finalQuery = query.isNotEmpty ? query : business.name;
    await _launchMap(context, finalQuery);
  }

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final isHybridService = business.category == 'Service Result';
    final primaryName = (isHybridService && business.services.isNotEmpty)
        ? business.services.first.name
        : business.name;

    // Premium image selection with fail-safe
    final displayImage = _getImageUrl(
      isHybridService && business.services.isNotEmpty
          ? business.services.first.image
          : (business.bannerImage ?? business.profileImage),
      'https://images.unsplash.com/photo-1600607686527-6fb886090705?q=80&w=2727&auto=format&fit=crop',
    );
    debugPrint(
        '🖼️ Search card biz=${business.id} "${business.name}" bannerImage=${business.bannerImage} → displayImage=$displayImage');
    final isVideo = _isVideoUrl(displayImage);
    if (isVideo) {
      _ensureVideo(displayImage);
    }

    // Location logic: first with location=true, otherwise first available
    final primaryAddress = business.addresses.firstWhere(
      (a) => a.isLocation,
      orElse: () => business.addresses.isNotEmpty
          ? business.addresses.first
          : Address(city: '', address: ''),
    );

    return GestureDetector(
      onTap: () {
        if (isGoogleResult) {
          _openGoogleResult(context);
        } else {
          context.push('/public/business/${business.id}');
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        height: 320,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withAlpha(isDark ? 80 : 30),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Background Image/Video
              if (isVideo)
                VisibilityDetector(
                  key: Key('search_biz_vid_${business.id}'),
                  onVisibilityChanged: _onVisibility,
                  child: _videoReady && _videoCtrl != null
                      ? FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: _videoCtrl!.value.size.width,
                            height: _videoCtrl!.value.size.height,
                            child: VideoPlayer(_videoCtrl!),
                          ),
                        )
                      : Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [CkColors.primary500, CkColors.primary700],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                        ),
                )
              else
                CachedNetworkImage(
                  imageUrl: displayImage,
                  fit: BoxFit.cover,
                  errorWidget: (context, error, stackTrace) => CachedNetworkImage(
                    imageUrl:
                        'https://images.unsplash.com/photo-1600607686527-6fb886090705?q=80&w=2727&auto=format&fit=crop',
                    fit: BoxFit.cover,
                  ),
                ),

              // Gradient Overlay
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0xCC000000),
                      CkColors.neutral1000,
                    ],
                    stops: [0.3, 0.7, 1.0],
                  ),
                ),
              ),

              // Content
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Row: Badges
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (isHybridService)
                          _badge(
                            HugeIcons.strokeRoundedBrain01,
                            t['search_badge_service'] ?? 'Servicio',
                            CkColors.primary500,
                          )
                        else if (business.avgRating != null)
                          _ratingBadge(
                            business.avgRating!,
                            business.reviewsCount ?? 0,
                          )
                        else
                          const SizedBox.shrink(),

                        if (isGoogleResult)
                          _googleBadge()
                        else if (business.id > 0)
                          _verifiedBadge(
                            t['search_verified_connek'] ?? 'Verificado',
                          ),
                      ],
                    ),

                    const Spacer(),

                    // Name and Category
                    Text(
                      primaryName,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        shadows: [
                          const Shadow(color: CkColors.black45, blurRadius: 10),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      business.category ?? '',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0.withAlpha(200),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Location / Description
                    Row(
                      children: [
                        Icon(
                          HugeIcons.strokeRoundedLocation01,
                          color: CkColors.neutral0.withAlpha(180),
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            primaryAddress.address.isNotEmpty
                                ? primaryAddress.address
                                : business.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: CkColors.neutral0.withAlpha(180),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Action Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: () {
                          if (isGoogleResult) {
                            if (business.url != null &&
                                business.url!.isNotEmpty) {
                              _launchUrlDirect(context, business.url!);
                            } else {
                              _launchMap(context, business.description);
                            }
                          } else {
                            context.push('/public/business/${business.id}');
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isGoogleResult
                              ? CkColors.neutral0
                              : CkColors.info500,
                          foregroundColor: isGoogleResult
                              ? CkColors.neutral1000
                              : CkColors.neutral0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(25),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          isGoogleResult
                              ? (t['search_view_map'] ?? 'Ver en Mapa')
                              : (t['search_visit_business'] ?? 'Visitar'),
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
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

  Widget _badge(IconData icon, String text, Color color) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color.withAlpha(140), color.withAlpha(80)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: CkColors.neutral0.withAlpha(40), width: 0.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: CkColors.neutral0.withAlpha(230), size: 13),
              const SizedBox(width: 6),
              Text(
                text,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.neutral0,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ratingBadge(double rating, int reviews) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [CkColors.neutral1000.withAlpha(120), CkColors.neutral1000.withAlpha(70)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: CkColors.warning500.withAlpha(50), width: 0.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                HugeIcons.strokeRoundedStar,
                color: CkColors.warning500,
                size: 14,
              ),
              const SizedBox(width: 5),
              Text(
                rating.toStringAsFixed(1),
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.neutral0,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              if (reviews > 0) ...[
                const SizedBox(width: 4),
                Text(
                  '($reviews)',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0.withAlpha(160),
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _googleBadge() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: CkColors.neutral0.withAlpha(230),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: CkColors.neutral0.withAlpha(60), width: 0.5),
            boxShadow: [
              BoxShadow(
                color: CkColors.neutral1000.withAlpha(15),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(
                'assets/images/google-logo-icon.svg',
                width: 13,
                height: 13,
              ),
              const SizedBox(width: 6),
              Text(
                'Google',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.black87,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _verifiedBadge(String text) {
    const accentColor = CkColors.info400;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [accentColor.withAlpha(50), accentColor.withAlpha(25)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: accentColor.withAlpha(70), width: 0.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                HugeIcons.strokeRoundedCheckmarkBadge01,
                color: accentColor,
                size: 13,
              ),
              const SizedBox(width: 5),
              Text(
                text,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.neutral0.withAlpha(220),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
