import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsLinkedCard
///
/// Card vertical en dos secciones: un cuerpo principal (icon + title +
/// subtitle + chevron) y una franja inferior opcional con avatar +
/// nombre del "owner" del recurso. Usada cuando un item de lista está
/// vinculado a otra entidad — proyectos vinculados a un business,
/// bookings vinculados a un staff, requests asociadas a un contacto.
///
/// La franja inferior aparece SOLO si `ownerName` está presente. Sin
/// owner, la card es un solo bloque (más compacta).
///
/// ## Uso
///
/// ```dart
/// DsLinkedCard(
///   icon: HugeIcons.strokeRoundedFolder01,
///   title: 'Reforma cocina',
///   subtitle: 'Plomería · Pendiente',
///   ownerName: 'Constructora XYZ',
///   ownerImage: 'https://cdn.connek.app/biz/123.jpg',
///   onTap: () => context.push('/business/123'),
/// );
/// ```
///
/// El parámetro `ownerImage` acepta URLs http(s); si es null, vacío o
/// inválido, se renderiza un icono fallback de "building" en su lugar.

const _kCardBgLight = CkColors.neutral0;
const _kCardBgDark = CkBnk.bnk2;
const _kCardBorderLight = CkColors.neutral100;
const _kFooterBgLight = CkColors.neutral50;
const _kFooterBgDark = CkColors.neutral800;
const _kAvatarBgLight = CkColors.neutral200;
const _kIconBgLight = CkColors.neutral100;
const _kPrimaryLight = CkColors.neutral800;
const _kMutedLight = CkColors.neutral500;

class DsLinkedCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String ownerName;
  final String? ownerImage;
  final VoidCallback? onTap;

  const DsLinkedCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.ownerName = '',
    this.ownerImage,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? CkColors.white60 : _kMutedLight;
    final primary = isDark ? CkColors.neutral0 : _kPrimaryLight;
    final hasOwner = ownerName.isNotEmpty;

    final card = Container(
      decoration: BoxDecoration(
        color: isDark ? _kCardBgDark : _kCardBgLight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : _kCardBorderLight,
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.06)
                        : _kIconBgLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, size: 22, color: primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: muted),
                      ),
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(HugeIcons.strokeRoundedArrowRight01, size: 18, color: muted),
              ],
            ),
          ),
          if (hasOwner)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? _kFooterBgDark : _kFooterBgLight,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(18),
                ),
              ),
              child: Row(
                children: [
                  _OwnerAvatar(image: ownerImage, fallback: muted, isDark: isDark),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      ownerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: card,
      ),
    );
  }
}

class _OwnerAvatar extends StatelessWidget {
  final String? image;
  final Color fallback;
  final bool isDark;
  const _OwnerAvatar({
    required this.image,
    required this.fallback,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final hasUrl = image != null && image!.startsWith('http');
    return Container(
      width: 24,
      height: 24,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark ? _kFooterBgDark : _kAvatarBgLight,
        image: hasUrl
            ? DecorationImage(image: NetworkImage(image!), fit: BoxFit.cover)
            : null,
      ),
      child: hasUrl
          ? null
          : Icon(HugeIcons.strokeRoundedBuilding03, size: 13, color: fallback),
    );
  }
}
