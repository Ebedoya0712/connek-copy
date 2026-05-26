import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsContactHero
///
/// Hero centrado para detail pages de contacto (leads, clientes,
/// staff, prospects). Layout:
///
/// ```
///       ┌─────────┐
///       │ avatar  │ (con borde, opcional badge ⭐ rating)
///       └─────────┘
///         Carlos Pérez                 ← name (bold, big)
///   Potential Client • High Priority   ← subtitle/tags
/// ```
///
/// El rating badge aparece como pill flotante sobre la base del
/// avatar (top-right offset), tipo iOS app store. Si `rating` es
/// null, no se muestra.
///
/// ## Uso
///
/// ```dart
/// DsContactHero(
///   name: 'Carlos Pérez',
///   subtitle: 'Potential Client • High Priority',
///   avatarUrl: 'https://...',
///   rating: 4.3,
/// );
/// ```
class DsContactHero extends StatelessWidget {
  final String name;
  final String? subtitle;
  final String? avatarUrl;

  /// Rating opcional. Se muestra como pill flotante con estrella
  /// (ej. "⭐ 4.3") sobre la esquina inferior del avatar.
  final double? rating;

  /// Tamaño del avatar. Default 96 (matchea el Figma de leads).
  final double avatarSize;

  /// Padding vertical del hero. Default 16.
  final double verticalPadding;

  const DsContactHero({
    super.key,
    required this.name,
    this.subtitle,
    this.avatarUrl,
    this.rating,
    this.avatarSize = 96,
    this.verticalPadding = 16,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = avatarUrl != null && avatarUrl!.isNotEmpty;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Avatar + rating badge ──────────────────────────────
          SizedBox(
            width: avatarSize + 16,
            height: avatarSize + 16,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: avatarSize,
                  height: avatarSize,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.outline(context).withValues(alpha: 0.3),
                    border: Border.all(
                      color: AppColors.outline(context).withValues(alpha: 0.6),
                      width: 2,
                    ),
                  ),
                  child: hasImage
                      ? CachedNetworkImage(
                          imageUrl: avatarUrl!,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => _Initials(name: name),
                        )
                      : _Initials(name: name),
                ),
                if (rating != null)
                  Positioned(
                    bottom: -4,
                    child: _RatingBadge(rating: rating!),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // ── Name ───────────────────────────────────────────────
          Text(
            name.isEmpty ? 'Sin nombre' : name,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: AppColors.primary(context),
              fontSize: 20,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: AppColors.muted(context),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RatingBadge extends StatelessWidget {
  final double rating;
  const _RatingBadge({required this.rating});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: AppColors.outline(context).withValues(alpha: 0.4),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            HugeIcons.strokeRoundedStar,
            color: CkColors.warning400,
            size: 12,
          ),
          const SizedBox(width: 3),
          Text(
            rating.toStringAsFixed(1),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: AppColors.primary(context),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

class _Initials extends StatelessWidget {
  final String name;
  const _Initials({required this.name});

  @override
  Widget build(BuildContext context) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return Container(
      color: AppColors.primary(context),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: AppColors.onPrimary(context),
          fontSize: 36,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
