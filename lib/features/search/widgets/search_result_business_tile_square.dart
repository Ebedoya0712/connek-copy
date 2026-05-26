import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';

import '../models/business_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Card al estilo "post de Instagram" para resultados y sugerencias de
/// negocios. Header con avatar + nombre + ciudad, hero morado con avatar
/// grande + categoría + nombre + chip de precio, CTA "Contactar · N reviews"
/// y barra inferior con un solo botón de like.
class SearchResultBusinessTileSquare extends StatefulWidget {
  final Business business;

  const SearchResultBusinessTileSquare({super.key, required this.business});

  @override
  State<SearchResultBusinessTileSquare> createState() =>
      _SearchResultBusinessTileSquareState();
}

class _SearchResultBusinessTileSquareState
    extends State<SearchResultBusinessTileSquare> {
  bool _liked = false;
  bool _saved = false;
  // Local-only counters until the backend exposes likes/comments per
  // business. We seed them from `reviewsCount` so the card never reads as
  // a totally inert "0 likes / 0 comments" — every business with a rating
  // history shows non-zero counts on first render.
  late final int _likesSeed = (business.reviewsCount ?? 0);
  late final int _commentsSeed = (business.reviewsCount ?? 0);

  Business get business => widget.business;

  int get _likesCount => _likesSeed + (_liked ? 1 : 0);
  int get _commentsCount => _commentsSeed;

  String? get _city {
    if (business.addresses.isEmpty) return null;
    final c = business.addresses.first.city.trim();
    return c.isEmpty ? null : c;
  }

  String? get _priceLabel {
    if (business.services.isEmpty) return null;
    final s = business.services.first;
    if (s.price <= 0) return null;
    final price = s.price % 1 == 0
        ? s.price.toStringAsFixed(0)
        : s.price.toStringAsFixed(2);
    return '\$$price/h';
  }

  String get _handle {
    final ig = business.instagramHandle?.trim();
    if (ig != null && ig.isNotEmpty) {
      return ig.startsWith('@') ? ig.substring(1) : ig;
    }
    return business.name
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_]'), '');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor = textColor.withValues(alpha: 0.55);
    final dividerColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.08);

    return GestureDetector(
      onTap: () => context.push('/public/business/${business.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(textColor, mutedColor),
          _buildHeroCard(textColor),
          _buildLikeRow(textColor),
          _buildFollowersAndDescription(textColor, mutedColor),
          const SizedBox(height: 6),
          Container(height: 0.5, color: dividerColor),
        ],
      ),
    );
  }

  // ── Header: avatar pequeño + nombre verificado + ciudad + ⋯ ────────────
  Widget _buildHeader(Color textColor, Color mutedColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: CkColors.secondary500,
                width: 1.5,
              ),
            ),
            padding: const EdgeInsets.all(2),
            child: ClipOval(
              child: business.profileImage != null &&
                      business.profileImage!.trim().isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: business.profileImage!,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) =>
                          _initialAvatar(business.name, 14),
                    )
                  : _initialAvatar(business.name, 14),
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
                        business.name,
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
                    const Icon(
                      Icons.verified,
                      color: CkColors.info500,
                      size: 14,
                    ),
                  ],
                ),
                if (_city != null)
                  Text(
                    _city!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: mutedColor,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          Icon(
            HugeIcons.strokeRoundedMoreHorizontal,
            color: textColor,
            size: 20,
          ),
        ],
      ),
    );
  }

  // ── Hero card morado: avatar central + categoría + nombre + precio ────
  //    + barra inferior "Contactar · N reviews ›"
  Widget _buildHeroCard(Color textColor) {
    final banner = business.bannerImage ?? business.profileImage;
    final hasBanner = banner != null && banner.trim().isNotEmpty;

    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Fondo: banner del negocio o gradiente morado por defecto
          if (hasBanner)
            CachedNetworkImage(
              imageUrl: banner,
              fit: BoxFit.cover,
              placeholder: (_, _) => _purpleGradient(),
              errorWidget: (_, _, _) => _purpleGradient(),
            )
          else
            _purpleGradient(),

          // Velo oscuro ligero para legibilidad
          Container(color: CkColors.neutral1000.withValues(alpha: 0.18)),

          // Contenido centrado
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 56),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Avatar grande
                  Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: CkColors.neutral0.withValues(alpha: 0.22),
                    ),
                    child: ClipOval(
                      child: business.profileImage != null &&
                              business.profileImage!.trim().isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: business.profileImage!,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) =>
                                  _initialAvatar(business.name, 36, white: true),
                            )
                          : _initialAvatar(business.name, 36, white: true),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if ((business.category ?? '').isNotEmpty)
                    Text(
                      business.category!.toUpperCase(),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0.withValues(alpha: 0.8),
                        fontSize: 11,
                        letterSpacing: 2.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    business.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                  if (_priceLabel != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: CkColors.neutral0.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text(
                        _priceLabel!,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: CkColors.neutral0,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // CTA inferior: Contactar · N reviews ›
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              decoration: const BoxDecoration(
                color: CkColors.info600,
              ),
              child: Row(
                children: [
                  Text(
                    'Contactar',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (business.reviewsCount != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      '· ${business.reviewsCount} reviews',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0.withValues(alpha: 0.85),
                        fontSize: 13,
                      ),
                    ),
                  ],
                  const Spacer(),
                  const Icon(
                    Icons.chevron_right,
                    color: CkColors.neutral0,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Barra "social": solo botón de like ────────────────────────────────
  // ── Action row: like / comment / share + bookmark — Instagram-style.
  // Each action shows its icon + count side by side so the user can see at
  // a glance how popular the business is.
  Widget _buildLikeRow(Color textColor) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      child: Row(
        children: [
          _ActionButton(
            icon: _liked ? Icons.favorite : Icons.favorite_border,
            color: _liked ? CkColors.error500 : textColor,
            count: _likesCount,
            tooltip: _liked ? 'Quitar me gusta' : 'Me gusta',
            onTap: () => setState(() => _liked = !_liked),
          ),
          const SizedBox(width: 4),
          _ActionButton(
            icon: HugeIcons.strokeRoundedComment01,
            color: textColor,
            count: _commentsCount,
            tooltip: 'Comentarios',
            onTap: () =>
                context.push('/public/business/${business.id}'),
          ),
          const SizedBox(width: 4),
          _ActionButton(
            icon: HugeIcons.strokeRoundedSent,
            color: textColor,
            tooltip: 'Compartir',
            onTap: () {},
          ),
          const Spacer(),
          IconButton(
            onPressed: () => setState(() => _saved = !_saved),
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            icon: Icon(
              _saved
                  ? HugeIcons.strokeRoundedBookmark02
                  : HugeIcons.strokeRoundedBookmark02,
              color: _saved
                  ? CkColors.info500
                  : textColor,
              size: 24,
            ),
            tooltip: 'Guardar',
          ),
        ],
      ),
    );
  }

  // ── Likes count + handle + descripción + "Ver perfil completo" ───────
  Widget _buildFollowersAndDescription(Color textColor, Color mutedColor) {
    final desc = business.description.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Likes summary (Instagram puts this right under the action row).
          Text(
            _likesCount == 1
                ? '1 me gusta'
                : '$_likesCount me gusta',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: textColor,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          if (desc.isNotEmpty) ...[
            const SizedBox(height: 2),
            RichText(
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              text: TextSpan(
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: textColor,
                  fontSize: 13,
                  height: 1.35,
                ),
                children: [
                  TextSpan(
                    text: '$_handle ',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: desc),
                ],
              ),
            ),
          ],
          if (_commentsCount > 0) ...[
            const SizedBox(height: 4),
            GestureDetector(
              onTap: () => context.push('/public/business/${business.id}'),
              behavior: HitTestBehavior.opaque,
              child: Text(
                _commentsCount == 1
                    ? 'Ver 1 comentario'
                    : 'Ver los $_commentsCount comentarios',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: mutedColor,
                  fontSize: 13,
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => context.push('/public/business/${business.id}'),
            behavior: HitTestBehavior.opaque,
            child: Text(
              'Ver perfil completo',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: mutedColor,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────
  Widget _purpleGradient() {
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

  Widget _initialAvatar(String name, double fontSize, {bool white = false}) {
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().substring(0, 1).toUpperCase();
    return Container(
      color: white
          ? CkColors.neutral0.withValues(alpha: 0.22)
          : CkColors.secondary500.withValues(alpha: 0.18),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: white ? CkColors.neutral0 : CkColors.secondary500,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}


class _ActionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final int? count;
  final String tooltip;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 24),
              if (count != null && count! > 0) ...[
                const SizedBox(width: 5),
                Text(
                  _format(count!),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: color,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _format(int n) {
    if (n >= 1000000) {
      return "${(n / 1000000).toStringAsFixed(n % 1000000 == 0 ? 0 : 1)}M";
    }
    if (n >= 1000) {
      return "${(n / 1000).toStringAsFixed(n % 1000 == 0 ? 0 : 1)}K";
    }
    return "$n";
  }
}

