/// # BusinessPublicProfilePage — public-facing del business
///
/// Widgets privados extraidos a `widgets/` con `part of` para
/// mantener scope privado pero archivos chicos.
library;

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/chat/presentation/providers/chat_provider.dart';
import 'package:connek_frontend/features/auth/providers/auth_provider.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/layout.dart' show GlassContainer;
import 'package:connek_frontend/features/buy/widgets/send_job_request_dialog.dart';
import 'package:connek_frontend/features/buy/services/bookmark_service.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/features/search/models/service_search_item.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/quick_booking_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_service_sheet.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_sheet_create_portfolio_page.dart';
import 'package:connek_frontend/features/sell/presentation/views/sales/create_event_dialog.dart';

import 'business_profile/providers.dart';
export 'business_profile/providers.dart';
import 'business_profile/shared_widgets.dart';
import 'business_profile/about_section.dart';
import 'business_profile/services_tab.dart';
import 'business_profile/portfolio_tab.dart';
import 'business_profile/events_tab.dart';
import 'business_profile/reviews_tab.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

part 'business_profile/widgets/profile_card.dart';
part 'business_profile/widgets/luci_call_button.dart';
part 'business_profile/widgets/bookmark_button.dart';
part 'business_profile/widgets/owner_fab_container.dart';

class BusinessPublicProfilePage extends ConsumerStatefulWidget {
  final String businessId;
  const BusinessPublicProfilePage({super.key, required this.businessId});

  @override
  ConsumerState<BusinessPublicProfilePage> createState() =>
      _BusinessPublicProfilePageState();
}

class _BusinessPublicProfilePageState
    extends ConsumerState<BusinessPublicProfilePage> {
  late int _id;
  bool _bookmarkBusy = false;
  bool? _optimisticBookmark;

  static const int _tabCount = 4;

  VideoPlayerController? _bannerVideoCtrl;
  bool _bannerVideoReady = false;
  String? _bannerVideoUrl;

  @override
  void initState() {
    super.initState();
    _id = int.tryParse(widget.businessId) ?? 0;
  }

  @override
  void dispose() {
    _bannerVideoCtrl?.dispose();
    super.dispose();
  }

  bool _isVideoPath(String url) {
    final lower = url.toLowerCase().split('?').first;
    return lower.endsWith('.mp4') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.m4v');
  }

  Future<void> _ensureBannerVideo(String url) async {
    if (_bannerVideoUrl == url && _bannerVideoCtrl != null) return;
    _bannerVideoUrl = url;
    final oldCtrl = _bannerVideoCtrl;
    _bannerVideoReady = false;
    final newCtrl = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      debugPrint('🎬 Banner video initializing: $url');
      await newCtrl.initialize();
      await newCtrl.setLooping(true);
      await newCtrl.setVolume(0.0);
      await newCtrl.play();
      debugPrint(
          '🎬 Banner video playing (size=${newCtrl.value.size}, duration=${newCtrl.value.duration})');
      _bannerVideoCtrl = newCtrl;
      oldCtrl?.dispose();
      if (mounted) setState(() => _bannerVideoReady = true);
    } catch (e) {
      debugPrint('❌ Banner video failed: $e');
      newCtrl.dispose();
    }
  }

  String _getImageUrl(String? path) {
    if (path == null || path.isEmpty) {
      return 'https://images.unsplash.com/photo-1554774853-aae0a22c8aa4?q=80&w=1000&auto=format&fit=crop';
    }
    if (path.startsWith('http')) return path;
    var p = path.trim();
    if (p.startsWith('/')) p = p.substring(1);
    if (!p.contains('/') && _id > 0) p = '$_id/$p';
    return Supabase.instance.client.storage.from('business').getPublicUrl(p);
  }

  String? _resolveBanner(Map<String, dynamic> business) {
    // banner_image can be: List, JSON-encoded List string, or plain string
    final banner = business['banner_image'];
    if (banner is List && banner.isNotEmpty) {
      for (final item in banner) {
        if (item is String && item.isNotEmpty) return item;
      }
    }
    if (banner is String && banner.isNotEmpty) {
      final trimmed = banner.trim();
      if (trimmed.startsWith('[')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List && decoded.isNotEmpty) {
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
          if (media is List && media.isNotEmpty) {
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
    if (imagesData is String && imagesData.isNotEmpty) {
      try {
        if (imagesData.startsWith('[') && imagesData.endsWith(']')) {
          final parsed = jsonDecode(imagesData);
          if (parsed is List && parsed.isNotEmpty) {
            return firstImageFromList(parsed);
          }
        }
        return imagesData;
      } catch (_) {}
    }
    return null;
  }

  Future<void> _launchUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) await launchUrl(uri);
    } catch (e) {
      debugPrint('Could not launch $url: $e');
    }
  }

  String _getCategoryName(dynamic categoryId) {
    if (categoryId == null) return 'Services';
    return '$categoryId';
  }

  /// In-app voice call to the business owner. Mirrors the `_initiateCall`
  /// flow in `call_history_page.dart` but is triggered from the public
  /// business profile rather than from a chat row, so we resolve the
  /// owner_client_id directly off the business map. The /call route does
  /// the signaling (Realtime broadcast + WebRTC handshake) on its own.
  Future<void> _initiatePhoneCall(Map<String, dynamic> business) async {
    final ownerClientId =
        (business['owner_client_id'] as num?)?.toInt();
    final myClientId = ref.read(clientIdProvider);
    if (ownerClientId == null || ownerClientId == 0) {
      debugPrint(
        '[BusinessProfile] phone tap: business has no owner_client_id, abort',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Este negocio aún no tiene un dueño asignado para recibir llamadas.'),
        ),
      );
      return;
    }
    if (myClientId == null) {
      debugPrint('[BusinessProfile] phone tap: not logged in, abort');
      return;
    }
    if (myClientId == ownerClientId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No puedes llamarte a ti mismo')),
      );
      return;
    }

    final callId = DateTime.now().millisecondsSinceEpoch.toString();
    debugPrint(
      '[BusinessProfile] phone tap: calling ownerClientId=$ownerClientId '
      'callId=$callId business=${business['name']}',
    );
    if (!mounted) return;
    // Same pushReplacement reasoning as the booking-details Message /
    // View profile buttons — pushing while a modal-style route is on the
    // stack triggers a HeroControllerScope assertion.
    context.pushReplacement(
      '/call/$callId?isCaller=true&isVideo=false&receiverId=$ownerClientId',
      extra: {
        'name': business['name'] ?? 'Negocio',
        'image': business['profile_image'],
        'businessId': business['id'],
      },
    );
  }

  Widget _buildTabBody(Widget child) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return SizedBox.expand(
      child: ColoredBox(color: bg, child: child),
    );
  }

  Future<void> _toggleBookmark(
    bool isCurrentlyBookmarked,
    dynamic profile,
  ) async {
    if (profile == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Sign in to save.')));
        context.go('/login');
      }
      return;
    }
    // Optimistic UI: flip immediately
    setState(() {
      _optimisticBookmark = !isCurrentlyBookmarked;
      _bookmarkBusy = true;
    });
    try {
      final svc = ref.read(bookmarkServiceProvider);
      final activeBusiness = ref.read(activeBusinessProvider);
      final ok = await svc.toggleBookmark(
        clientId: profile.id,
        businessId: _id,
        oboBusinessId: activeBusiness?.id,
      );
      if (!mounted) return;
      if (!ok) {
        // Revert on failure
        setState(() => _optimisticBookmark = isCurrentlyBookmarked);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update bookmark.')),
        );
      }
      ref.invalidate(isBusinessBookmarkedProvider(_id));
    } catch (e) {
      if (!mounted) return;
      setState(() => _optimisticBookmark = isCurrentlyBookmarked);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _tabCount,
      child: Builder(builder: _buildBody),
    );
  }

  Widget _buildBody(BuildContext context) {
    final businessAsync = ref.watch(publicBusinessProvider(_id));
    final reviewsAsync  = ref.watch(publicReviewsProvider(_id));
    final profile       = ref.watch(profileProvider).value;
    final luciAgentId   = ref.watch(publicLuciAgentProvider(_id)).valueOrNull;
    // Only show owner controls when the user is actively operating AS this business.
    // Using activeBusinessProvider avoids false positives from employee roles.
    final isOwner = ref.watch(activeBusinessProvider)?.id == _id;

    final rawBookmarkedAsync = ref.watch(isBusinessBookmarkedProvider(_id));
    // Use optimistic value while the API call is in-flight, then clear once provider agrees
    if (_optimisticBookmark != null &&
        rawBookmarkedAsync is AsyncData<bool> &&
        rawBookmarkedAsync.value == _optimisticBookmark) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _optimisticBookmark = null);
      });
    }
    final isBookmarkedAsync = _optimisticBookmark != null
        ? AsyncValue.data(_optimisticBookmark!)
        : rawBookmarkedAsync;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Theme.of(context).scaffoldBackgroundColor;

    // No inner Scaffold — we already live inside AppLayout's Scaffold.
    return businessAsync.when(
      loading: () => ColoredBox(
        color: bg,
        child: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => ColoredBox(
        color: bg,
        child: Center(child: Text('Error: $e')),
      ),
      data: (business) {
        if (business == null) {
          return ColoredBox(
            color: bg,
            child: const Center(child: Text('Business not found')),
          );
        }

        final bannerUrl   = _getImageUrl(_resolveBanner(business));
        final avatarUrl   = _getImageUrl(business['profile_image']);
        final name        = business['name'] ?? 'Business';
        final description = business['description'] ?? '';

        final ratingText = reviewsAsync.when(
          data: (reviews) {
            if (reviews.isEmpty) return '—';
            final sum = reviews
                .map((r) => (r['rating'] as num?)?.toDouble() ?? 0)
                .fold<double>(0, (a, b) => a + b);
            return (sum / reviews.length).toStringAsFixed(1);
          },
          loading: () => '…',
          error: (_, _) => '—',
        );

        final tabBar = TabBar(
          indicatorColor: kBpIndigo,
          indicatorWeight: 2,
          indicatorSize: TabBarIndicatorSize.label,
          labelColor: kBpIndigo,
          unselectedLabelColor: isDark
              ? CkColors.neutral0.withValues(alpha: 0.45)
              : CkColors.neutral1000.withValues(alpha: 0.4),
          labelStyle:
              TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600, fontSize: 12),
          unselectedLabelStyle:
              TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w500, fontSize: 12),
          tabs: const [
            Tab(icon: Icon(HugeIcons.strokeRoundedGrid, size: 18), text: 'Services'),
            Tab(
                icon: Icon(HugeIcons.strokeRoundedCamera01, size: 18),
                text: 'Portfolio'),
            Tab(
                icon: Icon(HugeIcons.strokeRoundedCalendar01, size: 18),
                text: 'Events'),
            Tab(
                icon: Icon(HugeIcons.strokeRoundedStarOff, size: 18),
                text: 'Reviews'),
          ],
        );

        // StackFit.expand is essential on Flutter Web: it gives NestedScrollView
        // tight constraints equal to the full page area so it renders correctly.
        return Stack(
          fit: StackFit.expand,
          children: [
            // ── Background ───────────────────────────────────────────────────
            ColoredBox(color: bg),

            // ── Fixed banner (visually behind the scroll content) ─────────
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 300,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Builder(builder: (_) {
                    if (_isVideoPath(bannerUrl)) {
                      _ensureBannerVideo(bannerUrl);
                      if (_bannerVideoReady && _bannerVideoCtrl != null) {
                        return FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: _bannerVideoCtrl!.value.size.width,
                            height: _bannerVideoCtrl!.value.size.height,
                            child: VideoPlayer(_bannerVideoCtrl!),
                          ),
                        );
                      }
                      return Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [kBpIndigo, kBpViolet],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      );
                    }
                    return CachedNetworkImage(
                      imageUrl: bannerUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [kBpIndigo, kBpViolet],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
                      errorWidget: (_, __, ___) => Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [kBpIndigo, kBpViolet],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                      ),
                    );
                  }),
                  // Dark vignette at the top
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xCC000000), Colors.transparent],
                        stops: [0.0, 0.55],
                      ),
                    ),
                  ),
                  // Fade to background at the bottom
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          bg.withValues(alpha: 0.7),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.4],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── NestedScrollView ──────────────────────────────────────────
            //
            // Flutter's purpose-built widget for the pattern:
            //   collapsible header → sticky tab bar → independently scrollable tabs.
            //
            // TabBarView as `body` gets proper BoxConstraints here, fixing the
            // zero-height issue that occurs with SliverFillRemaining on the web.
            SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Column(
              children: [
                // Spacer so the fixed banner is visible
                const SizedBox(height: 220),
                _ProfileCard(
                    business: business,
                    businessId: _id,
                    avatarUrl: avatarUrl,
                    name: name,
                    description: description,
                    categoryName: _getCategoryName(business['category']),
                    ratingText: ratingText,
                    reviewCount:
                        reviewsAsync.value?.length.toString() ?? '0',
                    yearsActive: business['year_founded'] != null
                        ? (DateTime.now().year -
                                (int.tryParse(business['year_founded']
                                            .toString()) ??
                                    DateTime.now().year))
                            .toString()
                        : 'N/A',
                    isDark: isDark,
                    isBookmarkedAsync: isBookmarkedAsync,
                    bookmarkBusy: _bookmarkBusy,
                    luciAgentId: luciAgentId,
                    onLaunchUrl: _launchUrl,
                    onPhoneCall: () => _initiatePhoneCall(business),
                    onBookMessage: () async {
                      final accounts = ref.read(accountsProvider).valueOrNull;
                      final myClientId = accounts?.clientId;
                      if (myClientId == null) return;

                      final convId = await ref.read(chatProvider.notifier).getOrCreateConversation(
                        client1: myClientId,
                        client2: (business['owner_client_id'] as num?)?.toInt() ?? myClientId,
                        business1: accounts?.businessId,
                        business2: (business['id'] as num?)?.toInt(),
                      );
                      if (convId != null && context.mounted) {
                        context.push('/chats/$convId', extra: business['name'] ?? '');
                      }
                    },
                    onToggleBookmark: (isBookmarked) =>
                        _toggleBookmark(isBookmarked, profile),
                    onCallLuci: luciAgentId != null
                        ? () => context.push(
                              '/luci/test/$luciAgentId/$_id',
                              extra: profile?.id,
                            )
                        : null,
                  ),
                Material(
                  color: bg,
                  child: tabBar,
                ),
                SizedBox(
                  height: MediaQuery.of(context).size.height * 0.85,
                  child: TabBarView(
                    children: [
                  _buildTabBody(
                    BusinessServicesTab(
                      businessId: _id,
                      businessName: name,
                      businessLogo: avatarUrl,
                      showBusinessName: false,
                      onBook: (service) {
                        // Parse staff_ids (could be a JSON string or List)
                        List<int> parseStaffIds(dynamic value) {
                          if (value == null) return const [];
                          if (value is List) {
                            return value.map((e) => (e is num) ? e.toInt() : int.tryParse(e.toString()) ?? 0).where((id) => id > 0).toList();
                          }
                          if (value is String) {
                            final trimmed = value.trim();
                            if (trimmed.isEmpty || trimmed == '[]') return const [];
                            try {
                              final decoded = jsonDecode(trimmed);
                              if (decoded is List) {
                                return decoded.map((e) => (e is num) ? e.toInt() : int.tryParse(e.toString()) ?? 0).where((id) => id > 0).toList();
                              }
                            } catch (_) {}
                          }
                          return const [];
                        }

                        // Parse custom_form (could be a JSON string or List)
                        List<Map<String, dynamic>>? parseCustomForm(dynamic value) {
                          if (value == null) return null;
                          if (value is List) {
                            return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
                          }
                          if (value is String) {
                            final trimmed = value.trim();
                            if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') return null;
                            try {
                              final decoded = jsonDecode(trimmed);
                              if (decoded is List) {
                                return decoded.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
                              }
                            } catch (_) {}
                          }
                          return null;
                        }

                        final item = ServiceSearchItem(
                          serviceId:
                              (service['id'] as num?)?.toInt() ?? 0,
                          serviceName: service['name'] ?? 'Service',
                          servicePrice: () {
                                final raw = service['price_cents'];
                                if (raw is num) return raw.toDouble() / 100;
                                if (raw is String) {
                                  return (double.tryParse(raw) ?? 0) / 100;
                                }
                                return 0.0;
                              }(),
                          serviceImage: service['image'],
                          serviceProfileImage: service['profile_image'],
                          serviceDescription: service['description'],
                          serviceDuration: (service['duration'] as num?)?.toInt(),
                          businessId: _id,
                          businessName: name,
                          businessProfileImage: business['profile_image'],
                          businessBannerImage: business['banner_image'],
                          assignedEmployeeIds: parseStaffIds(service['staff_ids']),
                          customForm: parseCustomForm(service['custom_form']),
                          allowStaffAssignment: service['allow_staff_assignment'] == true,
                          businessAddressId: (business['address_id'] as num?)?.toInt(),
                          businessAddress: business['address'] ?? business['line_1'] ?? '',
                          businessCity: business['city'] ?? '',
                        );
                        debugPrint('[BookingSheet] address_id=${item.businessAddressId}, '
                            'address="${item.businessAddress}", '
                            'city="${item.businessCity}", '
                            'business keys=${business.keys.toList()}');
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => QuickBookingSheet(service: item),
                        );
                      },
                    ),
                  ),
                  _buildTabBody(BusinessPortfolioTab(businessId: _id)),
                  _buildTabBody(BusinessEventsTab(businessId: _id)),
                  _buildTabBody(BusinessReviewsTab(businessId: _id)),
                    ],
                  ),
                ),
              ],
              ),
            ),

            // ── Owner create FAB ─────────────────────────────────────────
            if (isOwner)
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 20,
                right: 20,
                child: _OwnerFabContainer(
                  tabController: DefaultTabController.of(context),
                  businessId: _id,
                ),
              ),

            // ── Top nav overlay ───────────────────────────────────────────
            // Uses a fixed top offset (status-bar inset clamped to 24px,
            // computed once via `viewPaddingOf` which is stable across
            // browser URL-bar collapse) so the back/bookmark icons don't
            // drift up while the page scrolls.
            Builder(builder: (ctx) {
              final viewTop =
                  MediaQuery.viewPaddingOf(ctx).top.clamp(0.0, 24.0);
              return Positioned(
                top: viewTop + 8,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    GlassContainer(
                      borderRadius: 999,
                      blur: 14,
                      opacity: 0.18,
                      border: false,
                      child: IconButton(
                        icon: const Icon(
                            HugeIcons.strokeRoundedArrowLeft01,
                            size: 18),
                        color: CkColors.neutral0,
                        onPressed: () => context.pop(),
                      ),
                    ),
                    const Spacer(),
                    GlassContainer(
                      borderRadius: 999,
                      blur: 14,
                      opacity: 0.18,
                      border: false,
                      child: IconButton(
                        tooltip: 'Save business',
                        icon: Icon(
                          isBookmarkedAsync.valueOrNull == true
                              ? HugeIcons.strokeRoundedBookmark01
                              : HugeIcons.strokeRoundedBookmark02,
                          color: isBookmarkedAsync.valueOrNull == true
                              ? kBpIndigo
                              : CkColors.neutral0,
                        ),
                        onPressed: profile == null
                            ? null
                            : () {
                                _toggleBookmark(
                                  isBookmarkedAsync.valueOrNull == true,
                                  profile,
                                );
                              },
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Future<void> _showInviteDialog(
    BuildContext context,
    Map<String, dynamic> business, {
    String? serviceInterest,
  }) async {
    final messageController = TextEditingController(
      text: serviceInterest != null
          ? 'Hi, I am interested in the $serviceInterest service.'
          : 'Hi, I am interested in knowing more about your services.',
    );
    final isLoading = ValueNotifier<bool>(false);

    final pageContext = context;
    await showDialog(
      context: pageContext,
      builder: (dialogCtx) => AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          serviceInterest != null
              ? 'Inquire about service'
              : 'Contact ${business['name']}',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 20, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              serviceInterest != null
                  ? 'Send a message to quote or book this service.'
                  : 'Send a message to connect with this business.',
              style:
                  TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500),
            ),
            const SizedBox(height: 15),
            TextField(
              controller: messageController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Write your message…',
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      const BorderSide(color: kBpIndigo, width: 2),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final user = ref.read(currentUserProvider);
              if (user == null) {
                if (dialogCtx.mounted) {
                  ScaffoldMessenger.maybeOf(dialogCtx)?.showSnackBar(
                      const SnackBar(content: Text('Sign in to chat.')));
                  Navigator.pop(dialogCtx);
                }
                return;
              }
              Navigator.pop(dialogCtx);
              pageContext.push('/chats/new', extra: {
                'businessId': business['id'],
                'businessName': business['name'],
                'initialMessage': messageController.text.trim(),
              });
            },
            style: TextButton.styleFrom(foregroundColor: kBpIndigo),
            child: const Text('Go to chat'),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: isLoading,
            builder: (btnCtx, loading, _) => ElevatedButton(
              onPressed: loading
                  ? null
                  : () async {
                      if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                      await SendJobRequestDialog.show(
                        pageContext,
                        businessId: (business['id'] as num).toInt(),
                        businessServices:
                            (business['services'] as List?) ?? const [],
                      );
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: kBpIndigo,
                foregroundColor: CkColors.neutral0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: CkColors.neutral0),
                    )
                  : const Text('Send request'),
            ),
          ),
        ],
      ),
    );
  }
}
