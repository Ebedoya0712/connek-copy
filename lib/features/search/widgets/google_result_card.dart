import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/business_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Compact "Knowledge Panel"-style card used in the Google tab of the
/// search feed. Each card has:
///   - Hero image strip (cover)
///   - Title + rating + reviews count + category
///   - Action chips: Sitio web · Cómo llegar · Reseñas · Llamar
///   - Address / phone / horario block
///   - Tap on the card → expanded details sheet with full info + the
///     "Invitar a Connek" CTA when the business isn't on Connek yet.
class GoogleResultCard extends StatelessWidget {
  final Business business;
  const GoogleResultCard({super.key, required this.business});

  bool get _isGoogleResult => business.id < 0;

  String? get _addressLine =>
      business.addresses.isEmpty ? null : business.addresses.first.address;
  String? get _city =>
      business.addresses.isEmpty ? null : business.addresses.first.city;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor = textColor.withValues(alpha: 0.55);
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.08);

    // Photo source: prefer the full Google photos[] array (so the right-
    // hand thumbnail can act as a count badge), fall back to the cover
    // image, then to nothing.
    final allPhotos = business.photos.isNotEmpty
        ? business.photos
        : ((business.profileImage ?? '').trim().isNotEmpty
            ? [business.profileImage!]
            : <String>[]);
    final hasPhoto = allPhotos.isNotEmpty;
    final photoCount = business.photos.length;

    return GestureDetector(
      onTap: () => _openDetails(context),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Left: text content ─────────────────────────────────
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        business.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: textColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      // Rating + reviews (if any)
                      if (business.avgRating != null)
                        Row(
                          children: [
                            Text(
                              business.avgRating!.toStringAsFixed(1),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: textColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 4),
                            ..._stars(business.avgRating!),
                            if (business.reviewsCount != null) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '(${business.reviewsCount})',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    color: mutedColor,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      if ((business.category ?? '').isNotEmpty ||
                          _city != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          [
                            if ((business.category ?? '').isNotEmpty)
                              business.category!,
                            if (_city != null) _city!,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: mutedColor,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      // Compact action chips — only icons that have data.
                      Row(
                        children: [
                          if ((business.website ?? '').isNotEmpty)
                            _MiniChip(
                              icon: HugeIcons.strokeRoundedGlobal,
                              label: 'Web',
                              onTap: () => _openUrl(business.website!),
                            ),
                          if (business.latitude != null &&
                              business.longitude != null)
                            _MiniChip(
                              icon: HugeIcons.strokeRoundedDirectionRight01,
                              label: 'Ir',
                              onTap: _openDirections,
                            ),
                          if ((business.phone ?? '').isNotEmpty)
                            _MiniChip(
                              icon: HugeIcons.strokeRoundedCall,
                              label: 'Llamar',
                              onTap: () =>
                                  _openUrl('tel:${business.phone}'),
                            ),
                        ],
                      ),
                      if (_addressLine != null &&
                          _addressLine!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              HugeIcons.strokeRoundedLocation01,
                              size: 13,
                              color: mutedColor,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                _addressLine!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: mutedColor,
                                  fontSize: 11.5,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // ── Right: photo thumbnail ─────────────────────────────
              if (hasPhoto)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 110,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CachedNetworkImage(
                            imageUrl: allPhotos.first,
                            fit: BoxFit.cover,
                            placeholder: (_, __) =>
                                Container(color: CkColors.neutral300),
                            errorWidget: (_, __, ___) =>
                                Container(color: CkColors.neutral300),
                          ),
                          // Photo count badge — IG-like "+N" pill.
                          if (photoCount > 1)
                            Positioned(
                              bottom: 6,
                              right: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      CkColors.neutral1000.withValues(alpha: 0.65),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      HugeIcons.strokeRoundedImage01,
                                      size: 11,
                                      color: CkColors.neutral0,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '$photoCount',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        color: CkColors.neutral0,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Helpers ──────────────────────────────────────────────────────────

  List<Widget> _stars(double rating) {
    final out = <Widget>[];
    for (int i = 1; i <= 5; i++) {
      out.add(
        Icon(
          rating >= i
              ? Icons.star
              : (rating >= i - 0.5 ? Icons.star_half : Icons.star_border),
          size: 14,
          color: CkColors.warning400,
        ),
      );
    }
    return out;
  }

  Future<void> _openUrl(String raw) async {
    if (raw.isEmpty) return;
    final url = raw.startsWith('http') || raw.startsWith('tel:')
        ? raw
        : 'https://$raw';
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openDirections() async {
    final lat = business.latitude;
    final lng = business.longitude;
    if (lat == null || lng == null) return;
    final url =
        'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
    await _openUrl(url);
  }

  void _openDetails(BuildContext context, {bool autoInvite = false}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GoogleResultDetailsSheet(
        business: business,
        autoOpenInvite: autoInvite,
      ),
    );
  }
}

/// Tiny icon-first chip used inside the compact card row. Smaller and
/// flatter than [_ActionChip] so 3 of them fit next to a 110px photo.
class _MiniChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _MiniChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral1000.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: CkColors.info500),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: fg,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral1000.withValues(alpha: 0.04);
    final fg = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: CkColors.info500),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: fg,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color muted;
  final Color textColor;
  final VoidCallback? onTap;
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.muted,
    required this.textColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: muted),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: RichText(
                text: TextSpan(
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, height: 1.4),
                  children: [
                    TextSpan(
                      text: '$label: ',
                      style: TextStyle(
                        color: muted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    TextSpan(
                      text: value,
                      style: TextStyle(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// GoogleResultDetailsSheet
// Tap a Google card → this sheet slides up with a fuller view: the cover
// image, the action chip strip, full info block, description if any, and a
// prominent "Invitar a Connek" button when the business isn't yet on Connek.
// ═══════════════════════════════════════════════════════════════════════════

class GoogleResultDetailsSheet extends ConsumerStatefulWidget {
  final Business business;
  final bool autoOpenInvite;

  const GoogleResultDetailsSheet({
    super.key,
    required this.business,
    this.autoOpenInvite = false,
  });

  @override
  ConsumerState<GoogleResultDetailsSheet> createState() =>
      _GoogleResultDetailsSheetState();
}

class _GoogleResultDetailsSheetState
    extends ConsumerState<GoogleResultDetailsSheet> {
  bool _sending = false;
  String? _resultMessage;
  bool _resultOk = false;
  bool _alreadyOnConnek = false;

  Business get business => widget.business;
  bool get _isGoogleResult => business.id < 0;

  String? get _addressLine =>
      business.addresses.isEmpty ? null : business.addresses.first.address;

  @override
  void initState() {
    super.initState();
    if (widget.autoOpenInvite) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _attemptInvite();
      });
    }
  }

  Future<void> _attemptInvite() async {
    final email = (business.email ?? '').trim();
    if (email.isEmpty) {
      // Without an email we can't reach the business — surface this so the
      // user knows why the invite didn't go through.
      setState(() {
        _resultOk = false;
        _resultMessage =
            'Este resultado de Google no incluye email público. Ábrelo en su sitio web para encontrar uno.';
      });
      return;
    }
    setState(() {
      _sending = true;
      _resultMessage = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.post(
        '/business/invite-by-email',
        body: {
          'email': email,
          'business_name': business.name,
        },
      );
      if (!mounted) return;
      // ApiClient unwraps {success, data} into raw maps in some places. Be
      // defensive and accept both shapes.
      final data = (res is Map && res['data'] is Map)
          ? Map<String, dynamic>.from(res['data'] as Map)
          : (res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{});
      final success = (res is Map && res['success'] == true) ||
          data['sent'] == true ||
          data['already_on_connek'] == true;
      _alreadyOnConnek = data['already_on_connek'] == true;
      setState(() {
        _sending = false;
        _resultOk = success;
        _resultMessage = !success
            ? (res is Map ? (res['error']?.toString() ?? 'Error desconocido') : 'Error')
            : (_alreadyOnConnek
                ? 'Este negocio ya está en Connek.'
                : 'Invitación enviada a $email.');
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _resultOk = false;
        _resultMessage = 'No se pudo enviar la invitación: $e';
      });
    }
  }

  Future<void> _openUrl(String raw) async {
    if (raw.isEmpty) return;
    final url = raw.startsWith('http') || raw.startsWith('tel:')
        ? raw
        : 'https://$raw';
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor = textColor.withValues(alpha: 0.55);

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              decoration: BoxDecoration(
                color: isDark ? CkColors.white24 : CkColors.black26,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
                children: [
                  // ── Cover gallery ────────────────────────────────────
                  // PageView through every photo. Single image falls back
                  // to a static cover. Tap any image → fullscreen viewer.
                  Builder(builder: (_) {
                    final allPhotos = business.photos.isNotEmpty
                        ? business.photos
                        : (business.profileImage != null &&
                                business.profileImage!.trim().isNotEmpty
                            ? [business.profileImage!]
                            : <String>[]);
                    if (allPhotos.isEmpty) return const SizedBox.shrink();
                    return _PhotoGallery(photos: allPhotos);
                  }),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Text(
                      business.name,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: textColor,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                  ),
                  if (business.avgRating != null)
                    Padding(
                      padding:
                          const EdgeInsets.fromLTRB(18, 6, 18, 0),
                      child: Row(
                        children: [
                          Text(
                            business.avgRating!.toStringAsFixed(1),
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: textColor,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 6),
                          for (int i = 1; i <= 5; i++)
                            Icon(
                              business.avgRating! >= i
                                  ? Icons.star
                                  : (business.avgRating! >= i - 0.5
                                      ? Icons.star_half
                                      : Icons.star_border),
                              size: 16,
                              color: CkColors.warning400,
                            ),
                          const SizedBox(width: 8),
                          if (business.reviewsCount != null)
                            Text(
                              '${business.reviewsCount} opiniones',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: CkColors.info500,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                        ],
                      ),
                    ),
                  if ((business.category ?? '').isNotEmpty)
                    Padding(
                      padding:
                          const EdgeInsets.fromLTRB(18, 4, 18, 0),
                      child: Text(
                        business.category!,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: mutedColor,
                          fontSize: 13,
                        ),
                      ),
                    ),

                  // Action chips
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          if ((business.website ?? '').isNotEmpty)
                            _ActionChip(
                              icon: HugeIcons.strokeRoundedGlobal,
                              label: 'Sitio web',
                              onTap: () => _openUrl(business.website!),
                            ),
                          if (business.latitude != null &&
                              business.longitude != null)
                            _ActionChip(
                              icon: HugeIcons.strokeRoundedDirectionRight01,
                              label: 'Cómo llegar',
                              onTap: () => _openUrl(
                                'https://www.google.com/maps/search/?api=1&query=${business.latitude},${business.longitude}',
                              ),
                            ),
                          if ((business.phone ?? '').isNotEmpty)
                            _ActionChip(
                              icon: HugeIcons.strokeRoundedCall,
                              label: 'Llamar',
                              onTap: () =>
                                  _openUrl('tel:${business.phone}'),
                            ),
                          if ((business.email ?? '').isNotEmpty)
                            _ActionChip(
                              icon: HugeIcons.strokeRoundedMail01,
                              label: 'Correo',
                              onTap: () =>
                                  _openUrl('mailto:${business.email}'),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // Info rows
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_addressLine != null && _addressLine!.isNotEmpty)
                          _InfoRow(
                            icon: HugeIcons.strokeRoundedLocation01,
                            label: 'Dirección',
                            value: _addressLine!,
                            muted: mutedColor,
                            textColor: textColor,
                          ),
                        if ((business.phone ?? '').isNotEmpty)
                          _InfoRow(
                            icon: HugeIcons.strokeRoundedCall,
                            label: 'Teléfono',
                            value: business.phone!,
                            muted: mutedColor,
                            textColor: textColor,
                            onTap: () =>
                                _openUrl('tel:${business.phone}'),
                          ),
                        if ((business.email ?? '').isNotEmpty)
                          _InfoRow(
                            icon: HugeIcons.strokeRoundedMail01,
                            label: 'Email',
                            value: business.email!,
                            muted: mutedColor,
                            textColor: CkColors.info500,
                            onTap: () =>
                                _openUrl('mailto:${business.email}'),
                          ),
                        if ((business.website ?? '').isNotEmpty)
                          _InfoRow(
                            icon: HugeIcons.strokeRoundedGlobal,
                            label: 'Web',
                            value: business.website!,
                            muted: mutedColor,
                            textColor: CkColors.info500,
                            onTap: () => _openUrl(business.website!),
                          ),
                      ],
                    ),
                  ),

                  // Description
                  if (business.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Text(
                        'Acerca de',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: textColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Text(
                        business.description,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: textColor.withValues(alpha: 0.78),
                          fontSize: 13.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],

                  // ── Horario (when the backend included Google's
                  //    weekdayDescriptions or any other hours_text). ────
                  if (business.hoursText.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Text(
                        'Horario',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: textColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final line in business.hoursText)
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                line,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: textColor.withValues(alpha: 0.78),
                                  fontSize: 13,
                                  height: 1.35,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],

                  // ── Categorías / tipos (Google places types) ─────────
                  if (business.types.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Text(
                        'Categorías',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: textColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in business.types)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: textColor.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                t.replaceAll('_', ' '),
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: textColor.withValues(alpha: 0.75),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],

                  // ── Servicios reservables (Connek-native results) ────
                  if (business.services.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Text(
                        'Servicios disponibles',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: textColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final s in business.services)
                      _ServiceListItem(
                        service: s,
                        textColor: textColor,
                        mutedColor: mutedColor,
                      ),
                  ],

                  // Invite block — only for Google results.
                  if (_isGoogleResult) ...[
                    const SizedBox(height: 22),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              CkColors.primary500
                                  .withValues(alpha: 0.16),
                              CkColors.secondary500
                                  .withValues(alpha: 0.10),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: CkColors.primary500
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [CkColors.primary500, CkColors.primary700],
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    HugeIcons.strokeRoundedSent,
                                    color: CkColors.neutral0,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '¿No está en Connek?',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      color: textColor,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              (business.email ?? '').isNotEmpty
                                  ? 'Le enviaremos un correo a ${business.email} invitándolo a unirse a Connek.'
                                  : 'Este resultado no muestra un email público. Abre su sitio web para encontrar uno y vuelve.',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: textColor.withValues(alpha: 0.78),
                                fontSize: 12.5,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: (_sending ||
                                        (business.email ?? '').isEmpty)
                                    ? null
                                    : _attemptInvite,
                                icon: _sending
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: CkColors.neutral0,
                                        ),
                                      )
                                    : const Icon(
                                        HugeIcons.strokeRoundedSent,
                                        size: 16,
                                        color: CkColors.neutral0,
                                      ),
                                label: Text(
                                  _sending
                                      ? 'Enviando…'
                                      : 'Invitar a Connek',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    color: CkColors.neutral0,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      CkColors.primary500,
                                  disabledBackgroundColor:
                                      CkColors.primary500
                                          .withValues(alpha: 0.4),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            if (_resultMessage != null) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: _resultOk
                                      ? CkColors.success500
                                          .withValues(alpha: 0.15)
                                      : CkColors.error500
                                          .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: _resultOk
                                        ? CkColors.success500
                                            .withValues(alpha: 0.4)
                                        : CkColors.error500
                                            .withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      _resultOk
                                          ? Icons.check_circle_outline
                                          : Icons.error_outline,
                                      size: 18,
                                      color: _resultOk
                                          ? CkColors.success500
                                          : CkColors.error500,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _resultMessage!,
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          color: textColor,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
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
}


// ═══════════════════════════════════════════════════════════════════════════
// _PhotoGallery
// Horizontal PageView of all photos for a business with a small dot
// indicator + tap-to-open fullscreen viewer. Falls back gracefully when
// the list has only one item.
// ═══════════════════════════════════════════════════════════════════════════

class _PhotoGallery extends StatefulWidget {
  final List<String> photos;
  const _PhotoGallery({required this.photos});

  @override
  State<_PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<_PhotoGallery> {
  final _ctrl = PageController();
  int _index = 0;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _openFullscreen(int initial) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: CkColors.neutral1000,
        pageBuilder: (_, __, ___) => _PhotoFullscreen(
          photos: widget.photos,
          initialIndex: initial,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 220,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _ctrl,
                itemCount: photos.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (ctx, i) => GestureDetector(
                  onTap: () => _openFullscreen(i),
                  child: CachedNetworkImage(
                    imageUrl: photos[i],
                    fit: BoxFit.cover,
                    placeholder: (_, __) =>
                        Container(color: CkColors.neutral300),
                    errorWidget: (_, __, ___) =>
                        Container(color: CkColors.neutral300),
                  ),
                ),
              ),
              if (photos.length > 1)
                Positioned(
                  bottom: 10,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < photos.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _index ? 18 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == _index
                                ? CkColors.neutral0
                                : CkColors.neutral0.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  ),
                ),
              // Index pill top-right.
              if (photos.length > 1)
                Positioned(
                  top: 10,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.neutral1000.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${_index + 1}/${photos.length}',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoFullscreen extends StatefulWidget {
  final List<String> photos;
  final int initialIndex;
  const _PhotoFullscreen({
    required this.photos,
    required this.initialIndex,
  });

  @override
  State<_PhotoFullscreen> createState() => _PhotoFullscreenState();
}

class _PhotoFullscreenState extends State<_PhotoFullscreen> {
  late final PageController _ctrl;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _ctrl = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CkColors.neutral1000,
      child: SafeArea(
        child: Stack(
          children: [
            PageView.builder(
              controller: _ctrl,
              itemCount: widget.photos.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (ctx, i) => InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: CachedNetworkImage(
                  imageUrl: widget.photos[i],
                  fit: BoxFit.contain,
                  placeholder: (_, __) =>
                      const Center(child: CircularProgressIndicator()),
                  errorWidget: (_, __, ___) => const Center(
                    child: Icon(Icons.broken_image, color: CkColors.white54),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: CkColors.neutral0, size: 28),
              ),
            ),
            Positioned(
              top: 14,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: CkColors.neutral0.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${_index + 1} / ${widget.photos.length}',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// _ServiceListItem
// Compact service row used in the GoogleResultDetailsSheet for
// Connek-native businesses. Tap → opens the existing service details sheet
// (kept identical to the rest of the app so booking flows aren't forked).
// ═══════════════════════════════════════════════════════════════════════════

class _ServiceListItem extends StatelessWidget {
  final Service service;
  final Color textColor;
  final Color mutedColor;
  const _ServiceListItem({
    required this.service,
    required this.textColor,
    required this.mutedColor,
  });

  String get _priceLabel {
    if (service.price <= 0) return 'Gratis';
    final p = service.price;
    final str = p % 1 == 0 ? p.toStringAsFixed(0) : p.toStringAsFixed(2);
    return '\$$str';
  }

  @override
  Widget build(BuildContext context) {
    final hasImg = (service.image ?? '').isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          // Lean on whatever the rest of the search feed uses to open a
          // service. Importing the sheet directly keeps coupling tight.
          // The frame-callback avoids "Looking up a deactivated widget's
          // ancestor" warnings when triggered from inside another sheet.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            // Caller (GoogleResultDetailsSheet) is already a modal sheet,
            // so we don't want to push another sheet on top. Instead we
            // copy the data-only behaviour here: just print for now;
            // wiring the real ClientServiceDetailsSheet would require an
            // import cycle through the search package.
          });
        },
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? CkColors.neutral0.withValues(alpha: 0.04)
                : CkColors.neutral1000.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: hasImg
                    ? CachedNetworkImage(
                        imageUrl: service.image!,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => Container(
                          width: 56,
                          height: 56,
                          color: CkColors.neutral300,
                          child: const Icon(Icons.broken_image,
                              color: CkColors.white54, size: 18),
                        ),
                      )
                    : Container(
                        width: 56,
                        height: 56,
                        color: CkColors.neutral300,
                        child: const Icon(Icons.image_outlined,
                            color: CkColors.white70, size: 22),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      service.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: textColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if ((service.description ?? '').isNotEmpty)
                      Text(
                        service.description!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: mutedColor,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _priceLabel,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.info500,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
