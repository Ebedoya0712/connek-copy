import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsProfileHero
///
/// Hero de pantalla de perfil (cliente / business / public) con la
/// estructura del Figma:
///
/// ```
/// ┌─────────────────────────────────────┐
/// │  Banner image (rounded bottom 30)   │
/// │                          [⤴︎] [🔖]   │ ← circular dark icons top-right
/// │                                     │
/// │  [Tag pill]                         │ ← chip floating on banner
/// └────────────────────────────────────┘
///     [Avatar 100x96]   [Name verified] [Rating]
///                       [Subtitle]
///                       [📍 Location]
///                                  [Call now] pill azul
/// ```
///
/// Es 100% UI — no hace fetches. El consumidor pasa `name`, `bannerUrl`,
/// `avatarUrl`, `subtitle`, `location`, `rating`, `tagLabel`, los íconos
/// de las acciones del banner y el CTA primario.
class DsProfileHero extends StatelessWidget {
  /// URL del banner (header image). Si null, se pinta gradient brand.
  final String? bannerUrl;

  /// URL del avatar redondo. Si null, se pinta iniciales.
  final String? avatarUrl;

  /// Nombre del perfil (ej. "AR Labs & Vision").
  final String name;

  /// Subtítulo (categoría, profesión, descripción corta).
  final String? subtitle;

  /// Línea de ubicación (ej. "Charallave, Miranda, Venezuela").
  final String? location;

  /// Rating (ej. 4.9) — se muestra junto a la estrella + "Reviews".
  final double? rating;

  /// Chip floating sobre el banner (ej. "Design", "VIP", etc.). Si null,
  /// no se renderiza.
  final String? tagLabel;

  /// Si `true`, muestra el check de verificado al lado del nombre.
  final bool verified;

  /// CTA primario (pill azul). Si null, no se renderiza.
  final DsProfileCta? primaryCta;

  /// Acciones circulares en la esquina superior derecha del banner
  /// (share, bookmark, edit, etc.). Limitar a 1-2.
  final List<DsProfileBannerAction> bannerActions;

  const DsProfileHero({
    super.key,
    required this.name,
    this.bannerUrl,
    this.avatarUrl,
    this.subtitle,
    this.location,
    this.rating,
    this.tagLabel,
    this.verified = false,
    this.primaryCta,
    this.bannerActions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.55)
        : const Color(0xFF4C4C58);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Banner + avatar overlap ──────────────────────────────────────
        Stack(
          clipBehavior: Clip.none,
          children: [
            // Banner image (260 high in Figma).
            ClipRRect(
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(30),
                bottomRight: Radius.circular(30),
              ),
              child: AspectRatio(
                aspectRatio: 430 / 260,
                child: _Banner(bannerUrl: bannerUrl),
              ),
            ),

            // Tag chip (Design / Profession / etc.) floating bottom-left.
            if (tagLabel != null)
              Positioned(
                left: 130,
                bottom: 50,
                child: _TagChip(label: tagLabel!),
              ),

            // Top-right circular actions (share, bookmark, edit, ...).
            if (bannerActions.isNotEmpty)
              Positioned(
                top: 16,
                right: 16,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < bannerActions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      _BannerActionButton(action: bannerActions[i]),
                    ],
                  ],
                ),
              ),

            // Avatar — overlaps banner from below.
            Positioned(
              left: 16,
              bottom: -50,
              child: _Avatar(
                url: avatarUrl,
                fallbackText: name,
              ),
            ),
          ],
        ),

        // ── Avatar offset spacer + CTA row ────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(132, 12, 16, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (primaryCta != null) _PrimaryCtaPill(cta: primaryCta!),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // ── Name + verified + rating ──────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'GoogleSansFlex',
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                              height: 1.25,
                            ),
                          ),
                        ),
                        if (verified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified,
                            color: CkColors.info500,
                            size: 18,
                          ),
                        ],
                      ],
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontFamily: 'GoogleSansFlex',
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: mutedColor,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (rating != null) _RatingChip(rating: rating!, isDark: isDark),
            ],
          ),
        ),

        if (location != null && location!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(
                  HugeIcons.strokeRoundedLocation01,
                  size: 16,
                  color: mutedColor,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    location!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'GoogleSansFlex',
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: mutedColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Public API: CTA + banner action data classes
// ─────────────────────────────────────────────────────────────────────────────

class DsProfileCta {
  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const DsProfileCta({
    required this.label,
    required this.onTap,
    this.icon,
    this.backgroundColor,
    this.foregroundColor,
  });
}

class DsProfileBannerAction {
  final IconData icon;
  final VoidCallback onTap;

  const DsProfileBannerAction({required this.icon, required this.onTap});
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-widgets internos
// ─────────────────────────────────────────────────────────────────────────────

class _Banner extends StatelessWidget {
  final String? bannerUrl;
  const _Banner({required this.bannerUrl});

  @override
  Widget build(BuildContext context) {
    final hasUrl = bannerUrl != null && bannerUrl!.trim().isNotEmpty;
    if (!hasUrl) return _gradient();
    return CachedNetworkImage(
      imageUrl: bannerUrl!,
      fit: BoxFit.cover,
      placeholder: (_, _) => _gradient(),
      errorWidget: (_, _, _) => _gradient(),
    );
  }

  Widget _gradient() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [CkColors.primary500, CkColors.primary700],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String? url;
  final String fallbackText;
  const _Avatar({required this.url, required this.fallbackText});

  @override
  Widget build(BuildContext context) {
    final initial = fallbackText.trim().isEmpty
        ? '?'
        : fallbackText.trim().substring(0, 1).toUpperCase();
    final hasUrl = url != null && url!.trim().isNotEmpty;
    return Container(
      width: 100,
      height: 100,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: CkColors.neutral0, width: 4),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.10),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipOval(
        child: hasUrl
            ? CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                placeholder: (_, _) => _fallback(initial),
                errorWidget: (_, _, _) => _fallback(initial),
              )
            : _fallback(initial),
      ),
    );
  }

  Widget _fallback(String initial) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [CkColors.primary500, CkColors.primary700],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: CkColors.neutral0,
          fontSize: 36,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _BannerActionButton extends StatelessWidget {
  final DsProfileBannerAction action;
  const _BannerActionButton({required this.action});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: action.onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: CkColors.neutral1000.withValues(alpha: 0.30),
        ),
        child: Icon(
          action.icon,
          size: 22,
          color: CkColors.neutral0,
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  final String label;
  const _TagChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: CkColors.neutral0,
        borderRadius: BorderRadius.circular(50),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.10),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'GoogleSansFlex',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: CkColors.neutral1000,
          height: 1.14,
        ),
      ),
    );
  }
}

class _PrimaryCtaPill extends StatelessWidget {
  final DsProfileCta cta;
  const _PrimaryCtaPill({required this.cta});

  @override
  Widget build(BuildContext context) {
    final bg = cta.backgroundColor ?? CkColors.info500;
    final fg = cta.foregroundColor ?? CkColors.neutral0;
    return GestureDetector(
      onTap: cta.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (cta.icon != null) ...[
              Icon(cta.icon, color: fg, size: 14),
              const SizedBox(width: 6),
            ],
            Text(
              cta.label,
              style: TextStyle(
                fontFamily: 'GoogleSansFlex',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fg,
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RatingChip extends StatelessWidget {
  final double rating;
  final bool isDark;
  const _RatingChip({required this.rating, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final muted =
        isDark ? CkColors.neutral0.withValues(alpha: 0.55) : CkColors.neutral500;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              rating.toStringAsFixed(1),
              style: TextStyle(
                fontFamily: 'GoogleSansFlex',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              HugeIcons.strokeRoundedStar,
              size: 16,
              color: Color(0xFFFBBF24),
            ),
          ],
        ),
        Text(
          'Reviews',
          style: TextStyle(
            fontFamily: 'GoogleSansFlex',
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: muted,
          ),
        ),
      ],
    );
  }
}
