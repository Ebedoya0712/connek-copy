import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Card limpia estilo screenshot:
///  - Avatar circular con imagen (o iniciales como fallback).
///  - Título en bold, subtítulo en gris.
///  - Fila inferior con icono de calendario + fecha formateada.
///  - Chevron a la derecha.
class AppointmentCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String dateLabel;
  final String? imageUrl;
  final Color? avatarBgColor;
  final VoidCallback? onTap;

  const AppointmentCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.dateLabel,
    this.imageUrl,
    this.avatarBgColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final footerBg = isDark ? CkBnk.bnk2 : CkColors.neutral50;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor =
        isDark ? CkColors.neutral0.withValues(alpha: 0.5) : CkColors.neutral500;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral100;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.02),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
        border: isDark ? Border.all(color: borderColor) : Border.all(color: borderColor, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Material(
          color: cardBg,
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top section
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _Avatar(
                        imageUrl: imageUrl,
                        fallbackText: title,
                        bgColor: avatarBgColor ?? CkColors.secondary500,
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
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: mutedColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        HugeIcons.strokeRoundedArrowRight01,
                        size: 20,
                        color: mutedColor.withValues(alpha: 0.5),
                      ),
                    ],
                  ),
                ),
                // Bottom section (Calendar / Date)
                Ink(
                  color: footerBg,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedCalendar03,
                        size: 16,
                        color: mutedColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          dateLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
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
            ),
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String? imageUrl;
  final String fallbackText;
  final Color bgColor;

  const _Avatar({
    required this.imageUrl,
    required this.fallbackText,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    final initial = fallbackText.trim().isNotEmpty
        ? fallbackText.trim()[0].toUpperCase()
        : '?';
    final usable = imageUrl != null &&
        imageUrl!.isNotEmpty &&
        (imageUrl!.startsWith('http://') || imageUrl!.startsWith('https://'));

    return ClipOval(
      child: SizedBox(
        width: 48,
        height: 48,
        child: usable
            ? CachedNetworkImage(
                imageUrl: imageUrl!,
                fit: BoxFit.cover,
                placeholder: (_, __) => Container(color: bgColor),
                errorWidget: (_, __, ___) => _initialsFallback(initial),
              )
            : _initialsFallback(initial),
      ),
    );
  }

  Widget _initialsFallback(String initial) {
    return Container(
      color: bgColor,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: CkColors.neutral0,
        ),
      ),
    );
  }
}
