import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/empty_space.dart';
import 'package:connek_frontend/features/buy/services/bookmark_service.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

final clientBookmarkedServicesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final profile = ref.watch(profileProvider).value;
      if (profile == null) return [];
      final bookmarkService = ref.read(bookmarkServiceProvider);
      return bookmarkService.getClientServiceBookmarks(clientId: profile.id);
    });

final clientBookmarkedBusinessesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final profile = ref.watch(profileProvider).value;
      if (profile == null) return [];

      final bookmarkService = ref.read(bookmarkServiceProvider);
      final businessRepo = ref.read(businessRepositoryProvider);

      final bookmarks = await bookmarkService.getClientBookmarks(
        clientId: profile.id,
      );

      final futures = bookmarks.map((bm) async {
        // The DB column is `business_id` per
        // connek-ai/routers/business/routes.py:727. The old `book_business_id`
        // name never existed on the actual `bookmark` table, so this read
        // was always null and every bookmark silently became a no-op. Fall
        // back to `book_business_id` only for safety in case some legacy
        // flow ever populated that key.
        final bookBusinessId = (bm['business_id'] as num?)?.toInt() ??
            (bm['book_business_id'] as num?)?.toInt();
        final bookmarkId = (bm['id'] as num?)?.toInt();
        if (bookBusinessId == null || bookmarkId == null) return null;

        final business = await businessRepo.getBusinessById(bookBusinessId);
        if (business == null) return null;

        return {...business, '_bookmark_id': bookmarkId};
      });

      final results = await Future.wait(futures);
      return results.whereType<Map<String, dynamic>>().toList();
    });

class ClientDashboardBookmarks extends ConsumerWidget {
  const ClientDashboardBookmarks({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: CkPageEntry(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.ultraWide),
          child: SingleChildScrollView(
            // EmptySpace reserves room for the global glass header + tab pill
            // strip, the same pattern the other client dashboards use
            // (see views/booking/client_booking_page.dart:58). Without this the
            // content rendered behind the floating header.
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const EmptySpace(),
                const SizedBox(height: 12),
                _BookmarksSection(
                    title: t['client_bookmarks_companies'] ?? 'Empresas',
                    icon: HugeIcons.strokeRoundedBuilding03,
                    isDark: isDark,
                    asyncData: ref.watch(clientBookmarkedBusinessesProvider),
                    emptyText: t['client_bookmarks_empty_companies'] ??
                        'Aún no tienes empresas guardadas.',
                    emptyHint: t['client_bookmarks_empty_companies_hint'] ??
                        'Tocá el ícono de marcador en cualquier negocio para añadirlo aquí.',
                    itemBuilder: (business) {
                      final bookmarkId =
                          (business['_bookmark_id'] as num?)?.toInt();
                      return _CompanyCard(
                        isDark: isDark,
                        business: business,
                        onRemove: bookmarkId == null
                            ? null
                            : () async {
                                await ref
                                    .read(bookmarkServiceProvider)
                                    .deleteBookmark(bookmarkId: bookmarkId);
                                ref.invalidate(
                                  clientBookmarkedBusinessesProvider,
                                );
                              },
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  _BookmarksSection(
                    title: t['client_bookmarks_services'] ?? 'Servicios',
                    icon: HugeIcons.strokeRoundedPenTool01,
                    isDark: isDark,
                    asyncData: ref.watch(clientBookmarkedServicesProvider),
                    emptyText: t['client_bookmarks_empty_services'] ??
                        'Aún no tienes servicios guardados.',
                    emptyHint: t['client_bookmarks_empty_services_hint'] ??
                        'Guardá un servicio para verlo aquí.',
                    itemBuilder: (svc) {
                      final bookmarkId = (svc['id'] as num?)?.toInt();
                      return _ServiceCard(
                        isDark: isDark,
                        service: svc,
                        onRemove: bookmarkId == null
                            ? null
                            : () async {
                                await ref
                                    .read(bookmarkServiceProvider)
                                    .deleteBookmark(bookmarkId: bookmarkId);
                                ref.invalidate(
                                  clientBookmarkedServicesProvider,
                                );
                              },
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// One section ("Empresas" or "Servicios") with a tight header and a
/// horizontally-scrolling list. Empty states are inline (icon + text + hint)
/// instead of a 140px-tall hollow box, which is what made the page feel
/// empty/broken when no bookmarks existed yet.
class _BookmarksSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isDark;
  final AsyncValue<List<Map<String, dynamic>>> asyncData;
  final String emptyText;
  final String emptyHint;
  final Widget Function(Map<String, dynamic> item) itemBuilder;

  const _BookmarksSection({
    required this.title,
    required this.icon,
    required this.isDark,
    required this.asyncData,
    required this.emptyText,
    required this.emptyHint,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: isDark ? CkColors.white10 : CkColors.neutral100,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: isDark ? CkColors.white70 : CkColors.neutral700,
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? CkColors.neutral0 : CkColors.black87,
                ),
              ),
              const SizedBox(width: 8),
              asyncData.maybeWhen(
                data: (items) => items.isEmpty
                    ? const SizedBox.shrink()
                    : Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: CkColors.success500.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${items.length}',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: CkColors.success500,
                          ),
                        ),
                      ),
                orElse: () => const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          asyncData.when(
            data: (items) {
              if (items.isEmpty) {
                return _EmptyState(
                  icon: icon,
                  message: emptyText,
                  hint: emptyHint,
                  isDark: isDark,
                );
              }
              return SizedBox(
                height: 150,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, i) => itemBuilder(items[i]),
                ),
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (e, s) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Error: $e',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  color: CkColors.error300,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final String hint;
  final bool isDark;

  const _EmptyState({
    required this.icon,
    required this.message,
    required this.hint,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isDark ? CkColors.white12 : CkColors.neutral0,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 22,
              color: isDark ? CkColors.white54 : CkColors.neutral500,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.white70 : CkColors.neutral800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hint,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    color: isDark ? CkColors.white38 : CkColors.neutral600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompanyCard extends StatelessWidget {
  final bool isDark;
  final Map<String, dynamic> business;
  final VoidCallback? onRemove;

  const _CompanyCard({
    required this.isDark,
    required this.business,
    this.onRemove,
  });

  String _getImageUrl(String? path) {
    if (path == null || path.isEmpty) return '';

    final trimmed = path.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }

    if (trimmed.startsWith('assets/')) {
      return '';
    }

    var storagePath = trimmed;
    while (storagePath.startsWith('/')) {
      storagePath = storagePath.substring(1);
    }

    final idRaw = business['id'];
    final id = idRaw is int
        ? idRaw
        : int.tryParse(idRaw?.toString() ?? '') ?? -1;
    if (!storagePath.contains('/') && id > 0) {
      storagePath = '$id/$storagePath';
    }

    return Supabase.instance.client.storage
        .from('business')
        .getPublicUrl(storagePath);
  }

  /// Mirrors the resolution logic on the public profile page so a saved
  /// business that stores its cover inside `images[*].media[*]` (no
  /// dedicated `banner_image`) still shows a banner in the bookmarks card.
  String? _resolveBannerPath() {
    final banner = business['banner_image'];
    if (banner is List) {
      for (final item in banner) {
        if (item is String && item.isNotEmpty) return item;
      }
    } else if (banner is String && banner.trim().isNotEmpty) {
      final trimmed = banner.trim();
      if (trimmed.startsWith('[')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) {
            for (final item in decoded) {
              if (item is String && item.isNotEmpty) return item;
            }
          }
        } catch (_) {}
      } else {
        return trimmed;
      }
    }

    String? firstImageFromList(List list) {
      for (final item in list) {
        if (item is String && item.isNotEmpty) return item;
        if (item is Map) {
          final media = item['media'];
          if (media is List) {
            for (final m in media) {
              if (m is String && m.isNotEmpty) return m;
            }
          }
        }
      }
      return null;
    }

    final imagesData = business['images'];
    if (imagesData is List && imagesData.isNotEmpty) {
      return firstImageFromList(imagesData);
    }
    if (imagesData is String && imagesData.trim().isNotEmpty) {
      try {
        final parsed = jsonDecode(imagesData);
        if (parsed is List && parsed.isNotEmpty) {
          return firstImageFromList(parsed);
        }
      } catch (_) {}
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final name = (business['name'] ?? 'Empresa').toString();
    final bannerUrl = _getImageUrl(_resolveBannerPath());
    final avatarUrl = _getImageUrl(business['profile_image']?.toString());
    final businessId = (business['id'] as num?)?.toInt();

    return GestureDetector(
      onTap: businessId == null
          ? null
          : () => context.push('/public/business/$businessId'),
      child: Container(
      width: 250,
      height: double.infinity, // Fill the parent height (140)
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0, // Surface color
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CkColors.white12),
      ),
      child: Column(
        children: [
          // Banner area (blue gradient in mockup)
          Expanded(
            flex: 2,
            child: Stack(
              children: [
                if (bannerUrl.isNotEmpty)
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(16),
                      ),
                      image: DecorationImage(
                        image: CachedNetworkImageProvider(bannerUrl),
                        fit: BoxFit.cover,
                      ),
                    ),
                  )
                else
                  Container(
                    decoration: const BoxDecoration(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(16),
                      ),
                      gradient: LinearGradient(
                        colors: [CkColors.primary500, CkColors.primary700],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                Positioned(
                  bottom: 10,
                  left: 10,
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: CkColors.neutral0,
                    backgroundImage: avatarUrl.isNotEmpty
                        ? CachedNetworkImageProvider(avatarUrl)
                        : null,
                    child: avatarUrl.isNotEmpty
                        ? null
                        : const Icon(HugeIcons.strokeRoundedBriefcase01, color: CkColors.neutral1000, size: 20),
                  ),
                ),
                if (onRemove != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: IconButton(
                      tooltip: 'Eliminar',
                      onPressed: onRemove,
                      icon: const Icon(
                        HugeIcons.strokeRoundedCancel01,
                        color: CkColors.neutral0,
                        size: 18,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Footer area
          Expanded(
            flex: 1,
            child: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                name,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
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

class _ServiceCard extends StatelessWidget {
  final bool isDark;
  final Map<String, dynamic> service;
  final VoidCallback? onRemove;

  const _ServiceCard({
    required this.isDark,
    required this.service,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final name = (service['_service_name'] ?? 'Servicio').toString();
    final bizName = (service['_biz_name'] ?? '').toString();
    final price = (service['_service_price'] ?? '0').toString();
    final imageUrl = (service['_service_image'] ?? '').toString();
    final priceLabel = price != '0' && price.isNotEmpty ? '\$$price' : null;

    return Container(
      width: 220,
      height: 140,
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? CkColors.white12 : CkColors.black12),
      ),
      child: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Image
              ClipRRect(
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
                child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: imageUrl,
                        width: 100,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => _imgPlaceholder(),
                      )
                    : _imgPlaceholder(),
              ),
              // Content
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (bizName.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          bizName,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            color: CkColors.success500,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (priceLabel != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          priceLabel,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: CkColors.success500,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                      const Spacer(),
                      SizedBox(
                        width: double.infinity,
                        height: 28,
                        child: ElevatedButton(
                          onPressed: () => context.push('/search'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                            foregroundColor: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                            elevation: 0,
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                          child: Text('Ver servicio', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (onRemove != null)
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(color: CkColors.black45, shape: BoxShape.circle),
                  child: const Icon(HugeIcons.strokeRoundedCancel01, color: CkColors.neutral0, size: 14),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _imgPlaceholder() => Container(
    width: 100,
    color: CkColors.success500.withValues(alpha: 0.15),
    child: const Icon(HugeIcons.strokeRoundedPenTool01, color: CkColors.success500, size: 32),
  );
}
