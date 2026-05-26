import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/features/buy/presentation/sheets/client_service_details_sheet.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/quick_booking_sheet.dart';
import '../models/service_search_item.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Post estilo feed de Instagram para un servicio.
/// Estructura: header (avatar + business name + …) → imagen cuadrada →
/// barra de acciones (like/comentar/compartir/guardar) → likes →
/// caption (nombre del servicio + descripción).
class SearchResultServiceCardCompact extends StatefulWidget {
  final ServiceSearchItem service;

  const SearchResultServiceCardCompact({super.key, required this.service});

  @override
  State<SearchResultServiceCardCompact> createState() =>
      _SearchResultServiceCardCompactState();
}

class _SearchResultServiceCardCompactState
    extends State<SearchResultServiceCardCompact> {
  bool _liked = false;
  bool _saved = false;

  String _resolveImageUrl({
    required String? path,
    required String fallback,
    required int businessId,
  }) {
    if (path == null || path.isEmpty) return fallback;
    var trimmed = path.trim();
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List && decoded.isNotEmpty) {
          trimmed = decoded.first.toString();
        }
      } catch (_) {}
    }
    if (trimmed.isEmpty) return fallback;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('assets/')) return fallback;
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

  void _openDetails() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          ClientServiceDetailsSheet(service: widget.service),
    );
  }

  void _openBooking() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => QuickBookingSheet(service: widget.service),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final dividerColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.08);

    const fallback =
        'https://images.unsplash.com/photo-1600607686527-6fb886090705?q=80&w=2727&auto=format&fit=crop';
    final imageUrl = _resolveImageUrl(
      path: service.serviceImage ??
          service.serviceProfileImage ??
          service.businessBannerImage,
      fallback: fallback,
      businessId: service.businessId,
    );
    final avatarUrl = _resolveImageUrl(
      path: service.businessProfileImage,
      fallback: fallback,
      businessId: service.businessId,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Header (avatar + nombre business + reservar) ──────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              // Avatar con borde gradient estilo IG
              Container(
                width: 34,
                height: 34,
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      CkColors.warning200,
                      CkColors.warning500,
                      Color(0xFFDD2A7B),
                      CkColors.secondary800,
                      CkColors.primary500,
                    ],
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.scaffoldBackgroundColor,
                  ),
                  padding: const EdgeInsets.all(2),
                  child: ClipOval(
                    child: CachedNetworkImage(
                      imageUrl: avatarUrl,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(
                        color: CkColors.neutral300,
                        child: const Icon(
                          HugeIcons.strokeRoundedBuilding01,
                          size: 14,
                          color: CkColors.neutral0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            service.businessName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: textColor,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        // Subtle "verified-ish" tick for any business with a
                        // profile image — purely aesthetic, mirrors IG's blue
                        // check next to a username.
                        if ((service.businessProfileImage ?? '').isNotEmpty)
                          const Icon(
                            HugeIcons.strokeRoundedCheckmarkBadge02,
                            size: 13,
                            color: CkColors.info500,
                          ),
                      ],
                    ),
                    if ((service.businessCity ?? '').isNotEmpty)
                      Text(
                        service.businessCity!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: textColor.withValues(alpha: 0.6),
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _openDetails,
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(),
                icon: Icon(
                  HugeIcons.strokeRoundedMoreHorizontal,
                  color: textColor,
                  size: 22,
                ),
              ),
            ],
          ),
        ),

        // ── Imagen cuadrada (post) ─────────────────────────────────────
        GestureDetector(
          onTap: _openDetails,
          onDoubleTap: () => setState(() => _liked = true),
          child: AspectRatio(
            aspectRatio: 1,
            child: Container(
              color: CkColors.neutral200,
              child: CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                placeholder: (_, _) =>
                    Container(color: CkColors.neutral200),
                errorWidget: (_, _, _) => CachedNetworkImage(
                  imageUrl: fallback,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  errorWidget: (_, _, _) =>
                      Container(color: CkColors.neutral300),
                ),
              ),
            ),
          ),
        ),

        // ── Acciones (like / comment / save) ───────────────────────────
        // Liked & saved swap to a filled Material icon for the IG-style
        // "active" affordance, since HugeIcons only ships stroke variants.
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
          child: Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _liked = !_liked),
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(),
                icon: Icon(
                  _liked ? Icons.favorite : Icons.favorite_border,
                  color: _liked ? CkColors.error500 : textColor,
                  size: 26,
                ),
              ),
              IconButton(
                onPressed: _openDetails,
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(),
                icon: Icon(
                  HugeIcons.strokeRoundedComment01,
                  color: textColor,
                  size: 26,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => setState(() => _saved = !_saved),
                padding: const EdgeInsets.all(8),
                constraints: const BoxConstraints(),
                icon: Icon(
                  _saved ? Icons.bookmark : Icons.bookmark_border,
                  color: textColor,
                  size: 26,
                ),
              ),
            ],
          ),
        ),

        // ── Price (acts as "X likes" line in IG) + caption ─────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                '\$${service.servicePrice.toStringAsFixed(0)}',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: textColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if ((service.serviceDuration ?? 0) > 0) ...[
                const SizedBox(width: 6),
                Text(
                  '· ${service.serviceDuration} min',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: textColor.withValues(alpha: 0.55),
                    fontSize: 12,
                  ),
                ),
              ],
              const Spacer(),
              GestureDetector(
                onTap: _openBooking,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: textColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Reservar',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: theme.scaffoldBackgroundColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
          child: RichText(
            text: TextSpan(
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: textColor,
                fontSize: 13.5,
                height: 1.35,
              ),
              children: [
                TextSpan(
                  text: '${service.businessName} ',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: service.serviceName),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if ((service.serviceDescription ?? '').trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
            child: Text(
              service.serviceDescription!.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: textColor.withValues(alpha: 0.6),
                fontSize: 12.5,
                height: 1.3,
              ),
            ),
          ),
        const SizedBox(height: 10),

        // ── Divider sutil entre posts ──────────────────────────────────
        Container(height: 0.5, color: dividerColor),
      ],
    );
  }
}
