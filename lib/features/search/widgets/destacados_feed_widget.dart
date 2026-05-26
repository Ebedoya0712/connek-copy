import 'dart:convert';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isVideoUrl(String url) {
  final lower = url.toLowerCase().split('?').first;
  return lower.endsWith('.mp4') ||
      lower.endsWith('.webm') ||
      lower.endsWith('.mov') ||
      lower.endsWith('.m4v');
}

final _featuredBusinessesProvider =
    FutureProvider<List<_FeaturedBusiness>>((ref) async {
  final rows = await Supabase.instance.client
      .from('business')
      .select(
          'id, name, category, description, profile_image, banner_image, images, validated')
      .order('created_at', ascending: false)
      .limit(30); // Increased limit before filtering
  return (rows as List)
      .whereType<Map>()
      .map((r) => _FeaturedBusiness.fromMap(r.cast<String, dynamic>()))
      .where((b) {
        final hasName = b.name.trim().isNotEmpty;
        final hasImage = b.bannerUrl != null || b.avatarUrl != null;
        return hasName && hasImage;
      })
      .take(15) // Keep the original limit after filtering
      .toList();
});

final _featuredServicesProvider =
    FutureProvider<List<_FeaturedService>>((ref) async {
  final rows = await Supabase.instance.client
      .from('services')
      .select(
          '*, business:business_id (id, name, category, profile_image, banner_image, validated)')
      .order('created_at', ascending: false)
      .limit(20);
  return (rows as List)
      .whereType<Map>()
      .map((r) => _FeaturedService.fromMap(r.cast<String, dynamic>()))
      .where((s) => s.name.trim().isNotEmpty && s.businessId > 0)
      .toList();
});

class _FeaturedService {
  final int id;
  final String name;
  final String? description;
  final double price;
  final String? image;
  final int businessId;
  final String businessName;
  final String? businessCategory;
  final String? businessProfileImage;
  final String? businessBannerImage;
  final bool businessVerified;

  _FeaturedService({
    required this.id,
    required this.name,
    this.description,
    required this.price,
    this.image,
    required this.businessId,
    required this.businessName,
    this.businessCategory,
    this.businessProfileImage,
    this.businessBannerImage,
    this.businessVerified = false,
  });

  factory _FeaturedService.fromMap(Map<String, dynamic> m) {
    final biz = (m['business'] is Map)
        ? (m['business'] as Map).cast<String, dynamic>()
        : <String, dynamic>{};

    double parsePrice(Map<String, dynamic> j) {
      final price = j['price'];
      if (price is num) return price.toDouble();
      if (price is String) return double.tryParse(price) ?? 0.0;
      final cents = j['price_cents'];
      if (cents is num) return cents.toDouble() / 100.0;
      if (cents is String) return (double.tryParse(cents) ?? 0.0) / 100.0;
      return 0.0;
    }

    String? firstString(dynamic raw) {
      if (raw == null) return null;
      if (raw is String && raw.trim().isNotEmpty) {
        final s = raw.trim();
        if (s.startsWith('[')) {
          try {
            final decoded = jsonDecode(s);
            return firstString(decoded);
          } catch (_) {
            return null;
          }
        }
        return s;
      }
      if (raw is List && raw.isNotEmpty) {
        for (final e in raw) {
          if (e is String && e.trim().isNotEmpty) return e;
        }
      }
      return null;
    }

    return _FeaturedService(
      id: (m['id'] as num?)?.toInt() ?? 0,
      name: (m['name'] ?? '').toString(),
      description: m['description']?.toString(),
      price: parsePrice(m),
      image: firstString(m['images']) ??
          firstString(m['image']) ??
          firstString(m['profile_image']),
      businessId: (biz['id'] as num?)?.toInt() ??
          (m['business_id'] as num?)?.toInt() ??
          0,
      businessName: (biz['name'] ?? '').toString(),
      businessCategory: biz['category']?.toString(),
      businessProfileImage: biz['profile_image']?.toString(),
      businessBannerImage: firstString(biz['banner_image']),
      businessVerified: biz['validated'] == true,
    );
  }

  String? _publicUrl(String? path, int id) {
    if (path == null || path.trim().isEmpty) return null;
    final trimmed = path.trim();
    if (trimmed.startsWith('http')) return trimmed;
    var p = trimmed;
    if (p.startsWith('/')) p = p.substring(1);
    if (!p.contains('/') && id > 0) p = '$id/$p';
    return Supabase.instance.client.storage.from('business').getPublicUrl(p);
  }

  String? get imageUrl =>
      _publicUrl(image, businessId) ??
      _publicUrl(businessBannerImage, businessId);
  String? get businessAvatarUrl => _publicUrl(businessProfileImage, businessId);
}

class _FeaturedBusiness {
  final int id;
  final String name;
  final String? category;
  final String? description;
  final String? profileImage;
  final String? bannerImage;
  final bool verified;

  _FeaturedBusiness({
    required this.id,
    required this.name,
    this.category,
    this.description,
    this.profileImage,
    this.bannerImage,
    this.verified = false,
  });

  factory _FeaturedBusiness.fromMap(Map<String, dynamic> m) {
    String? firstStringFromValue(dynamic raw) {
      if (raw == null) return null;
      if (raw is List && raw.isNotEmpty) {
        for (final e in raw) {
          if (e is String && e.trim().isNotEmpty) return e;
          if (e is Map) {
            final media = e['media'];
            if (media is List && media.isNotEmpty) {
              for (final mm in media) {
                if (mm is String && mm.trim().isNotEmpty) return mm;
              }
            }
          }
        }
        return null;
      }
      if (raw is String && raw.trim().isNotEmpty) {
        final s = raw.trim();
        if (s.startsWith('[')) {
          try {
            final decoded = jsonDecode(s);
            return firstStringFromValue(decoded);
          } catch (_) {
            return null;
          }
        }
        return s;
      }
      return null;
    }

    // Prefer banner_image; fall back to portfolio (images) first item
    final banner = firstStringFromValue(m['banner_image']) ??
        firstStringFromValue(m['images']);

    return _FeaturedBusiness(
      id: (m['id'] as num?)?.toInt() ?? 0,
      name: (m['name'] ?? '').toString(),
      category: m['category']?.toString(),
      description: m['description']?.toString(),
      profileImage: m['profile_image']?.toString(),
      bannerImage: banner,
      verified: m['validated'] == true,
    );
  }

  String? _publicUrl(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    final trimmed = path.trim();
    if (trimmed.startsWith('http')) return trimmed;
    var p = trimmed;
    if (p.startsWith('/')) p = p.substring(1);
    if (!p.contains('/') && id > 0) p = '$id/$p';
    return Supabase.instance.client.storage.from('business').getPublicUrl(p);
  }

  String? get bannerUrl => _publicUrl(bannerImage);
  String? get avatarUrl => _publicUrl(profileImage);
}

class DestacadosFeedWidget extends ConsumerWidget {
  final bool isDark;
  final Color textColor;
  final Color subTitleColor;
  final String selectedTab;
  final ScrollController? scrollController;

  const DestacadosFeedWidget({
    super.key,
    required this.isDark,
    required this.textColor,
    required this.subTitleColor,
    required this.selectedTab,
    this.scrollController,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final cardBg = isDark ? scheme.surface : CkColors.neutral0;
    final borderColor = scheme.outline.withAlpha(isDark ? 50 : 40);

    if (selectedTab == 'Google') {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(height: 40),
            SvgPicture.asset(
              'assets/images/google-logo-icon.svg',
              width: 80,
              height: 80,
            ),
            const SizedBox(height: 20),
            Text(
              'Búsqueda en Google',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: textColor,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Escribe algo arriba para buscar en la web',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: subTitleColor,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }

    Widget header(String title) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Row(
          children: [
            Text(
              title,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: textColor,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: scheme.primary.withAlpha(isDark ? 50 : 26),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Para ti',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: scheme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (selectedTab == 'Servicios') {
      final servicesAsync = ref.watch(_featuredServicesProvider);
      return servicesAsync.when(
        loading: () => const Center(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: CircularProgressIndicator(),
          ),
        ),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Error cargando servicios: $e',
              style: TextStyle(fontFamily: 'GoogleSansFlex', color: subTitleColor, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Aún no hay servicios destacados.',
                  style:
                      TextStyle(fontFamily: 'GoogleSansFlex', color: subTitleColor, fontSize: 13),
                ),
              ),
            );
          }
          return ListView.separated(
            controller: scrollController,
            padding: const EdgeInsets.only(top: 16, bottom: 40),
            itemCount: list.length + 1,
            separatorBuilder: (_, __) =>
                Divider(height: 1, thickness: 0.5, color: borderColor),
            itemBuilder: (context, index) {
              if (index == 0) return header('Servicios Populares');
              return _ServiceCard(
                service: list[index - 1],
                isDark: isDark,
                textColor: textColor,
                subTitleColor: subTitleColor,
                cardBg: cardBg,
              );
            },
          );
        },
      );
    }

    final businessesAsync = ref.watch(_featuredBusinessesProvider);
    return businessesAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Error cargando empresas: $e',
            style: TextStyle(fontFamily: 'GoogleSansFlex', color: subTitleColor, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Aún no hay empresas destacadas.',
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: subTitleColor, fontSize: 13),
              ),
            ),
          );
        }
        return ListView.separated(
          controller: scrollController,
          padding: const EdgeInsets.only(top: 16, bottom: 40),
          itemCount: list.length + 1,
          separatorBuilder: (_, __) =>
              Divider(height: 1, thickness: 0.5, color: borderColor),
          itemBuilder: (context, index) {
            if (index == 0) return header('Empresas Destacadas');
            return _DestacadoCard(
              business: list[index - 1],
              isDark: isDark,
              textColor: textColor,
              subTitleColor: subTitleColor,
              cardBg: cardBg,
              borderColor: borderColor,
            );
          },
        );
      },
    );
  }
}

class _DestacadoCard extends StatefulWidget {
  final _FeaturedBusiness business;
  final bool isDark;
  final Color textColor;
  final Color subTitleColor;
  final Color cardBg;
  final Color borderColor;

  const _DestacadoCard({
    required this.business,
    required this.isDark,
    required this.textColor,
    required this.subTitleColor,
    required this.cardBg,
    required this.borderColor,
  });

  @override
  State<_DestacadoCard> createState() => _DestacadoCardState();
}

class _DestacadoCardState extends State<_DestacadoCard> {
  bool _liked = false;
  bool _saved = false;
  
  // Simulated counts for visual fidelity
  late final int _likesSeed = 1;
  late final int _commentsSeed = 1;

  _FeaturedBusiness get business => widget.business;

  int get _likesCount => _likesSeed + (_liked ? 1 : 0);
  int get _commentsCount => _commentsSeed;

  String get _handle {
    return business.name
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_]'), '');
  }

  // Fallback for hot-reload if framework still holds old VisibilityDetector references
  void _onVisibility(dynamic a, dynamic b) {}
  bool _isVideoUrl(String s) => false;

  @override
  Widget build(BuildContext context) {
    final textColor = widget.textColor;
    final mutedColor = textColor.withValues(alpha: 0.55);
    final dividerColor = widget.borderColor;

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
              child: business.avatarUrl != null
                  ? CachedNetworkImage(
                      imageUrl: business.avatarUrl!,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => _initialAvatar(business.name, 14),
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
                    if (business.verified) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.verified,
                        color: CkColors.info500,
                        size: 14,
                      ),
                    ],
                  ],
                ),
                if (business.category != null)
                  Text(
                    business.category!,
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

  Widget _buildHeroCard(Color textColor) {
    final banner = business.bannerUrl ?? business.avatarUrl;
    final hasBanner = banner != null;

    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasBanner)
            CachedNetworkImage(
              imageUrl: banner,
              fit: BoxFit.cover,
              placeholder: (_, _) => _purpleGradient(),
              errorWidget: (_, _, _) => _purpleGradient(),
            )
          else
            _purpleGradient(),

          Container(color: CkColors.neutral1000.withValues(alpha: 0.18)),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 56),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _glassBadge(
                      icon: HugeIcons.strokeRoundedArrowRight01,
                      text: 'Visitar',
                      onTap: () => context.push('/public/business/${business.id}'),
                    ),
                  ],
                ),
                const Spacer(),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: CkColors.neutral0.withValues(alpha: 0.22),
                        ),
                        child: ClipOval(
                          child: business.avatarUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: business.avatarUrl!,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) => _initialAvatar(business.name, 36, white: true),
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
                    ],
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),

          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(color: CkColors.info600),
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
                  const SizedBox(width: 8),
                  Text(
                    '· 1 reviews',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0.withValues(alpha: 0.85),
                      fontSize: 13,
                    ),
                  ),
                  const Spacer(),
                  const Icon(Icons.chevron_right, color: CkColors.neutral0, size: 22),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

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
            onTap: () => context.push('/public/business/${business.id}'),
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
              HugeIcons.strokeRoundedBookmark02,
              color: _saved ? CkColors.info500 : textColor,
              size: 24,
            ),
            tooltip: 'Guardar',
          ),
        ],
      ),
    );
  }

  Widget _buildFollowersAndDescription(Color textColor, Color mutedColor) {
    final desc = business.description?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _likesCount == 1 ? '1 me gusta' : '$_likesCount me gusta',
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
    final initial = name.trim().isEmpty ? '?' : name.trim().substring(0, 1).toUpperCase();
    return Container(
      color: white ? CkColors.neutral0.withValues(alpha: 0.22) : CkColors.secondary500.withValues(alpha: 0.18),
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

  Widget _glassBadge({
    required IconData icon,
    required String text,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: CkColors.neutral0.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.2), width: 0.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(icon, color: CkColors.neutral0, size: 14),
              ],
            ),
          ),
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
    if (n >= 1000000) return "${(n / 1000000).toStringAsFixed(n % 1000000 == 0 ? 0 : 1)}M";
    if (n >= 1000) return "${(n / 1000).toStringAsFixed(n % 1000 == 0 ? 0 : 1)}K";
    return "$n";
  }
}

class _ServiceCard extends StatelessWidget {
  final _FeaturedService service;
  final bool isDark;
  final Color textColor;
  final Color subTitleColor;
  final Color cardBg;

  const _ServiceCard({
    required this.service,
    required this.isDark,
    required this.textColor,
    required this.subTitleColor,
    required this.cardBg,
  });

  @override
  Widget build(BuildContext context) {
    final imageUrl = service.imageUrl;
    final avatarUrl = service.businessAvatarUrl;

    return GestureDetector(
      onTap: () => context.push('/public/business/${service.businessId}'),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        height: 320,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: isDark ? 0.3 : 0.08),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ── Background Image ──────────────────────────────────────
              if (imageUrl != null)
                CachedNetworkImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => _gradientPlaceholder(),
                )
              else
                _gradientPlaceholder(),

              // ── Gradient Overlay ──────────────────────────────────────
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0xCC000000),
                      CkColors.neutral1000,
                    ],
                    stops: [0.3, 0.7, 1.0],
                  ),
                ),
              ),

              // ── Content ───────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Row: Badges
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Price Badge
                        ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: CkColors.success500.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: CkColors.success500.withValues(alpha: 0.4), width: 0.5),
                              ),
                              child: Text(
                                '\$${service.price.toStringAsFixed(0)}',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.success400,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        
                        // Action chip (Book)
                        _glassBadge(
                          icon: HugeIcons.strokeRoundedCalendar01,
                          text: 'Reservar',
                          onTap: () => context.push('/public/business/${service.businessId}'),
                        ),
                      ],
                    ),

                    const Spacer(),

                    // Business Info
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.3), width: 1),
                            gradient: const LinearGradient(
                              colors: [CkColors.info500, CkColors.primary500],
                            ),
                          ),
                          child: ClipOval(
                            child: avatarUrl != null
                                ? CachedNetworkImage(
                                    imageUrl: avatarUrl,
                                    fit: BoxFit.cover,
                                  )
                                : Center(
                                    child: Text(
                                      service.businessName.isNotEmpty ? service.businessName[0].toUpperCase() : 'B',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        color: CkColors.neutral0,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                service.businessName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.neutral0,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                service.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.neutral0,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gradientPlaceholder() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [CkColors.info500, CkColors.primary500],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }

  Widget _glassBadge({
    required IconData icon,
    required String text,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: CkColors.neutral0.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.2), width: 0.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(icon, color: CkColors.neutral0, size: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
