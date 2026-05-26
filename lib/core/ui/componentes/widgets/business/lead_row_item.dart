import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # LeadRowItem
///
/// Row item compacto para listas de leads / clients en el dashboard
/// business. Layout:
///
/// `[avatar circle] [name + role] ... [chevron]`
///
/// El avatar es un círculo 40×40 con imagen o iniciales como fallback.
/// El nombre va en w600 negro, el role en w400 muted.
///
/// ## Uso
///
/// ```dart
/// LeadRowItem(
///   name: 'Jhon Doe',
///   role: 'App mobile development',
///   avatarUrl: 'https://...',
///   onTap: () => context.push('/business/leads/123'),
/// );
/// ```
class LeadRowItem extends StatelessWidget {
  final String name;
  final String? role;
  final String? avatarUrl;
  final VoidCallback? onTap;

  /// Color del background del row. Si null, usa surface del tema.
  final Color? backgroundColor;

  /// Padding interior. Default `EdgeInsets.symmetric(horizontal: 12,
  /// vertical: 10)`.
  final EdgeInsetsGeometry padding;

  /// Border radius. Default 16.
  final double borderRadius;

  /// Tamaño del avatar. Default 40. Usá 45 para matchear el patron de
  /// las pages de leads/clients del Figma.
  final double avatarSize;

  /// Widget opcional a la derecha. Si null, muestra un chevron cuando
  /// `onTap` está presente. Pasá un Row con time + badge + indicators
  /// para listas con mas info (ej. leads page con time-ago + budget).
  final Widget? trailing;

  /// Indicador unread (punto azul pequeño) entre el nombre y el
  /// trailing. Util para listas con items no vistos.
  final bool unreadDot;

  /// Variante con nested cards (outer surface F8F8F8 + 2px padding +
  /// inner white card radius 16). Matchea el patron del Figma de la
  /// page Leads/Clients. Default false (card plana).
  final bool nested;

  const LeadRowItem({
    super.key,
    required this.name,
    this.role,
    this.avatarUrl,
    this.onTap,
    this.backgroundColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    this.borderRadius = 16,
    this.avatarSize = 40,
    this.trailing,
    this.unreadDot = false,
    this.nested = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // ── Inner card (lo que muestra el contenido) ───────────────────
    final innerBg = backgroundColor ??
        (nested
            ? AppColors.surface(context)
            : (isDark
                ? CkColors.neutral0.withValues(alpha: 0.04)
                : CkColors.neutral50));

    Widget child = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: innerBg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: nested
            ? null
            : Border.all(
                color: AppColors.outline(context)
                    .withValues(alpha: isDark ? 0.3 : 0.5),
                width: 1,
              ),
      ),
      child: Row(
        children: [
          _Avatar(name: name, url: avatarUrl, size: avatarSize),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: AppColors.primary(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                if (role != null && role!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    role!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: AppColors.muted(context),
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (unreadDot) ...[
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: CkColors.info500,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (trailing != null)
            trailing!
          else if (onTap != null)
            Icon(
              HugeIcons.strokeRoundedArrowRight01,
              color: AppColors.muted(context),
              size: 18,
            ),
        ],
      ),
    );

    // ── Nested wrapper (outer F8F8F8 con 2px padding alrededor del
    // inner white card del Figma). Solo se aplica si `nested: true`. ─
    if (nested) {
      child = Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.04)
              : CkColors.neutral50,
          borderRadius: BorderRadius.circular(borderRadius + 2),
        ),
        child: child,
      );
    }

    return GestureDetector(onTap: onTap, child: child);
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final String? url;
  final double size;
  const _Avatar({required this.name, this.url, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final hasUrl = url != null && url!.isNotEmpty;
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.outline(context).withValues(alpha: 0.4),
        border: Border.all(
          color: AppColors.outline(context).withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: hasUrl
          ? CachedNetworkImage(
              imageUrl: url!,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => _Initials(initial: initial),
            )
          : _Initials(initial: initial),
    );
  }
}

class _Initials extends StatelessWidget {
  final String initial;
  const _Initials({required this.initial});

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      color: AppColors.primary(context),
      child: Text(
        initial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: AppColors.onPrimary(context),
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
