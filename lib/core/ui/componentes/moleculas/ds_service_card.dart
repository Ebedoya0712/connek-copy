import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsServiceCard
///
/// Card con imagen full-bleed + título + precio + chip del business
/// dueño abajo. Pensada para listas horizontales tipo "Featured" o
/// "Popular near you" en el home / discover.
///
/// El layout:
/// - Imagen ocupa toda la card (fit cover).
/// - Gradient overlay oscuro abajo para legibilidad del texto.
/// - Título + precio sobre el gradient.
/// - Chip del business (avatar + nombre) en glassmorphism abajo.
///
/// ## Uso
///
/// ```dart
/// SizedBox(
///   height: 200,
///   child: ListView.separated(
///     scrollDirection: Axis.horizontal,
///     itemCount: services.length,
///     separatorBuilder: (_, _) => SizedBox(width: 12),
///     itemBuilder: (_, i) => DsServiceCard(
///       imageUrl: services[i].imageUrl,
///       title: services[i].title,
///       price: services[i].priceLabel,
///       businessName: services[i].businessName,
///       businessAvatarUrl: services[i].businessAvatar,
///       onTap: () => context.go('/service/\${services[i].id}'),
///     ),
///   ),
/// );
/// ```
class DsServiceCard extends StatelessWidget {
  final String? imageUrl;
  final String title;

  /// Texto del precio (ej. "\$20.5/h"). Mostrado bajo el título.
  final String? price;

  /// Nombre del business dueño.
  final String? businessName;
  final String? businessAvatarUrl;

  final VoidCallback? onTap;

  /// Ancho de la card. Default 180 (cabe ~2 + peek en pantalla mobile).
  final double width;

  /// Borde redondeado. Default 16.
  final double borderRadius;

  /// Fallback gradient cuando no hay `imageUrl`.
  final List<Color> placeholderGradient;

  const DsServiceCard({
    super.key,
    required this.title,
    this.imageUrl,
    this.price,
    this.businessName,
    this.businessAvatarUrl,
    this.onTap,
    this.width = 180,
    this.borderRadius = 16,
    this.placeholderGradient = const [CkColors.primary500, CkColors.primary700],
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: width,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          color: CkColors.neutral1000,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Background image ──
            if (hasImage)
              CachedNetworkImage(
                imageUrl: imageUrl!,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => _placeholder(),
              )
            else
              _placeholder(),
            // ── Dark gradient overlay para texto legible ──
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    Color(0xCC000000),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.4, 1.0],
                ),
              ),
            ),
            // ── Contenido (title + price + business chip) ──
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (price != null && price!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      price!,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (businessName != null && businessName!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _BusinessChip(
                      name: businessName!,
                      avatarUrl: businessAvatarUrl,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: placeholderGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }
}

class _BusinessChip extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  const _BusinessChip({required this.name, this.avatarUrl});

  @override
  Widget build(BuildContext context) {
    final hasAvatar = avatarUrl != null && avatarUrl!.isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: CkColors.neutral0.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipOval(
            child: SizedBox(
              width: 20,
              height: 20,
              child: hasAvatar
                  ? CachedNetworkImage(
                      imageUrl: avatarUrl!,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => _avatarFallback(),
                    )
                  : _avatarFallback(),
            ),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 100),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _avatarFallback() {
    return Container(
      color: CkColors.white24,
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: CkColors.neutral0,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
