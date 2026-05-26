part of '../../business_public_profile_page.dart';

// ── Profile card ──────────────────────────────────────────────────────────────
class _ProfileCard extends StatelessWidget {
  final Map<String, dynamic> business;
  final int businessId;
  final String avatarUrl;
  final String name;
  final String description;
  final String categoryName;
  final String ratingText;
  final String reviewCount;
  final String yearsActive;
  final bool isDark;
  final AsyncValue<bool> isBookmarkedAsync;
  final bool bookmarkBusy;
  final int? luciAgentId;
  final Future<void> Function(String url) onLaunchUrl;
  // Triggered when the user taps the phone icon. Replaces the previous
  // `tel:${business.phone}` URL launch (which is a no-op on Flutter Web)
  // with the in-app voice call flow defined in the parent.
  final VoidCallback onPhoneCall;
  final VoidCallback onBookMessage;
  final void Function(bool isBookmarked) onToggleBookmark;
  final VoidCallback? onCallLuci;

  const _ProfileCard({
    required this.business,
    required this.businessId,
    required this.avatarUrl,
    required this.name,
    required this.description,
    required this.categoryName,
    required this.ratingText,
    required this.reviewCount,
    required this.yearsActive,
    required this.isDark,
    required this.isBookmarkedAsync,
    required this.bookmarkBusy,
    this.luciAgentId,
    required this.onLaunchUrl,
    required this.onPhoneCall,
    required this.onBookMessage,
    required this.onToggleBookmark,
    this.onCallLuci,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: CkColors.black12,
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar overlap (sin stats triplets — la rating chip vive al
          // lado del nombre, abajo).
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topLeft,
            children: [
              // Reserva del espacio del avatar
              const SizedBox(height: 60),
              Positioned(
                top: -46,
                left: 20,
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: theme.scaffoldBackgroundColor, width: 4),
                    boxShadow: [
                      BoxShadow(
                        color: CkColors.neutral1000.withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: CachedNetworkImage(
                      imageUrl: avatarUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => Container(
                        color: CkColors.neutral500,
                        child: const Center(
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: CkColors.neutral0),
                        ),
                      ),
                      errorWidget: (_, _,  _) => Container(
                        color: CkColors.neutral200,
                        alignment: Alignment.center,
                        child: Icon(HugeIcons.strokeRoundedBuilding01,
                            color: CkColors.neutral400, size: 38),
                      ),
                    ),
                  ),
                ),
              ),
              // Tag chip "Design" / categoría flotando sobre el avatar
              if ((business['category'] ?? '').toString().isNotEmpty)
                Positioned(
                  left: 100,
                  top: -10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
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
                      categoryName,
                      style: TextStyle(
                        fontFamily: 'GoogleSansFlex',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: CkColors.neutral1000,
                        height: 1.14,
                      ),
                    ),
                  ),
                ),
            ],
          ),

          // Name + Rating chip + Call now pill (estilo Figma)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'GoogleSansFlex',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 20,
                                    color: isDark
                                        ? CkColors.neutral0
                                        : CkColors.neutral1000,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified,
                                color: CkColors.info500,
                                size: 18,
                              ),
                            ],
                          ),
                          if (description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'GoogleSansFlex',
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                                color: isDark
                                    ? CkColors.neutral0.withValues(alpha: 0.55)
                                    : const Color(0xFF4C4C58),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Rating chip (X.X ⭐ + Reviews)
                    if (ratingText != '—' && ratingText != '0.0')
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                ratingText,
                                style: TextStyle(
                                  fontFamily: 'GoogleSansFlex',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? CkColors.neutral0
                                      : CkColors.neutral1000,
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
                              color: isDark
                                  ? CkColors.neutral0.withValues(alpha: 0.55)
                                  : CkColors.neutral500,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                // Location row (clickeable, expande detalles).
                if ((business['city'] ?? '').toString().isNotEmpty ||
                    (business['address'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _LocationRow(
                    location: _formatLocation(business),
                  ),
                ],

                const SizedBox(height: 14),

                // CTA row: Call now pill + Chat circular
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: luciAgentId != null
                            ? onCallLuci
                            : onPhoneCall,
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16),
                          decoration: BoxDecoration(
                            color: CkColors.info500,
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                HugeIcons.strokeRoundedCall,
                                color: CkColors.neutral0,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                luciAgentId != null
                                    ? 'Llamar al asistente'
                                    : 'Call now',
                                style: TextStyle(
                                  fontFamily: 'GoogleSansFlex',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: CkColors.neutral0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: onBookMessage,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.08)
                              : CkColors.neutral1000.withValues(alpha: 0.05),
                          border: Border.all(
                            color: isDark
                                ? CkColors.white12
                                : CkColors.black12,
                          ),
                        ),
                        child: Icon(
                          HugeIcons.strokeRoundedChatting01,
                          color: isDark
                              ? CkColors.neutral0
                              : CkColors.neutral1000,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),
                // AboutSection — expandible con todos los detalles
                // (categoría, website, descripción larga, etc.)
                AboutSection(business: business),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// Formatea la ubicación del business como "Ciudad, Provincia, País"
/// (omitiendo los campos vacíos). Devuelve string vacío si nada hay.
String _formatLocation(Map<String, dynamic> business) {
  final parts = <String>[];
  final city = (business['city'] ?? '').toString().trim();
  final state = (business['state'] ?? business['province'] ?? '')
      .toString()
      .trim();
  final country = (business['country'] ?? '').toString().trim();
  if (city.isNotEmpty) parts.add(city);
  if (state.isNotEmpty) parts.add(state);
  if (country.isNotEmpty) parts.add(country);
  return parts.join(', ');
}

/// Fila con pin + texto de ubicación. Visualmente parte del bloque que
/// el usuario puede expandir desde el `AboutSection`.
class _LocationRow extends StatelessWidget {
  final String location;
  const _LocationRow({required this.location});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark
        ? CkColors.neutral0.withValues(alpha: 0.55)
        : const Color(0xFF4C4C58);
    return Row(
      children: [
        Icon(
          HugeIcons.strokeRoundedLocation01,
          size: 16,
          color: muted,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            location.isEmpty ? 'Ubicación no especificada' : location,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
        ),
      ],
    );
  }
}
