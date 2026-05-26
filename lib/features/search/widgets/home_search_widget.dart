import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../../../core/theme/locale_provider.dart';
import '../providers/featured_businesses_provider.dart';
import 'search_bar_widget.dart';
import 'smart_connek_dialog.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class HomeSearchWidget extends ConsumerStatefulWidget {
  final bool compactMode;

  const HomeSearchWidget({super.key, this.compactMode = false});

  @override
  ConsumerState<HomeSearchWidget> createState() => _HomeSearchWidgetState();
}

class _HomeSearchWidgetState extends ConsumerState<HomeSearchWidget>
    with TickerProviderStateMixin {
  // Exit animation: content fades/slides away when search is tapped
  late AnimationController _exitController;
  late Animation<double> _contentFade;
  late Animation<Offset> _heroSlide;



  bool _isExiting = false;

  @override
  void initState() {
    super.initState();



    _exitController = AnimationController(
      duration: const Duration(milliseconds: 220),
      vsync: this,
    );

    _contentFade = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _exitController, curve: Curves.easeIn));

    _heroSlide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(0.0, -0.12),
    ).animate(CurvedAnimation(parent: _exitController, curve: Curves.easeIn));
  }

  @override
  void dispose() {
    _exitController.dispose();
    super.dispose();
  }

  Future<void> _openSmartConnek() async {
    if (_isExiting || !mounted) return;
    var navigated = false;
    await SmartConnekDialog.show(
      context,
      onQuery: (result) {
        if (navigated || !mounted) return;
        final query = result.query.trim();
        if (query.isEmpty) return;
        navigated = true;
        // Push to /search and let the dialog stay open on top — the user
        // can keep dictating to refine the query.
        context.push(
          '/search',
          extra: {'autofocus': false, 'prompt': query},
        );
      },
    );
  }

  Future<void> _triggerSearch() async {
    if (_isExiting || !mounted) return;
    _isExiting = true;

    // Animate content out (don't await - let navigation overlap slightly)
    unawaited(_exitController.forward());

    // Give the exit animation ~180ms head-start before navigating
    await Future.delayed(const Duration(milliseconds: 180));

    if (!mounted) {
      _isExiting = false;
      return;
    }

    // Uses State.context, guarded by the mounted check above
    context.push(
      '/search',
      extra: {'autofocus': true},
    ); // ignore: use_build_context_synchronously

    // Reset the exit animation in the background so the home page is
    // ready when the user navigates back.
    await Future.delayed(const Duration(milliseconds: 350));
    if (mounted) {
      _exitController.reverse();
      _isExiting = false;
    }
  }

  // -- Category data ----------------------------------------------------------

  // Outline icons (mockup-aligned), not emojis. Icons come from HugeIcons
  // so they share the stroke width / weight of the rest of the chrome.
  static const List<(IconData, String)> _categories = [
    (HugeIcons.strokeRoundedClean, 'Cleaning'),
    (HugeIcons.strokeRoundedTools, 'Construction'),
    (HugeIcons.strokeRoundedComputer, 'Tech'),
    (HugeIcons.strokeRoundedLegalDocument01, 'Legal'),
    (HugeIcons.strokeRoundedHairDryer, 'Beauty'),
    (HugeIcons.strokeRoundedRestaurant01, 'Catering'),
    (HugeIcons.strokeRoundedPlant01, 'Gardening'),
    (HugeIcons.strokeRoundedCamera01, 'Photography'),
  ];

  // -- Build ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final textPrimary = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final textMuted = isDark
        ? CkColors.neutral400
        : CkColors.neutral500;
    // Soft surface (mockup uses a very light grey for stats / chips /
    // discover tile, no borders). Tailwind's neutral-100 is the closest.
    final softBg = isDark ? CkBnk.bnk2 : CkColors.neutral100;
    final chipBg = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final chipBorder = isDark
        ? CkColors.neutral700
        : CkColors.neutral200;

    // The Discover snap is owned by the parent PageView in HomePage —
    // here we just render the static home hero (search + sponsored card +
    // hint). No inner PageView so the outer one keeps full control of
    // the swipe-to-Discover gesture.
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: widget.compactMode
                ? const SizedBox.shrink()
                : SlideTransition(
                    key: const ValueKey('search_hero_content'),
                    position: _heroSlide,
                    child: FadeTransition(
                      opacity: _contentFade,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Hero title — 5 prompts rotativos con typing
                          // (encontrar / buscar / conectar / reservar /
                          // descubrir). El verbo va en color de texto, el
                          // sustantivo final va en azul.
                          _TypingHero(
                            prompts: const [
                              ('Encuentra ', 'profesionales'),
                              ('Busca ', 'servicios'),
                              ('Conecta con ', 'tu negocio'),
                              ('Reserva ', 'al instante'),
                              ('Descubre ', 'lo mejor'),
                            ],
                            primaryColor: textPrimary,
                            accentColor: CkColors.info500,
                          ),
                          const SizedBox(height: 12),
                          // Static sub-tagline. Ghost-style entrance: fades
                          // in while sliding down from above, like the
                          // hero text settling into place.
                          _GhostFadeIn(
                            delay: const Duration(milliseconds: 200),
                            child: Text(
                              'La mejor plataforma para encontrar profesionales verificados, reservar al instante y pagar seguro.',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 14,
                                color: textMuted,
                                fontWeight: FontWeight.w400,
                                height: 1.55,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),

          SizedBox(height: widget.compactMode ? 8 : 28),

          // Reuse the same SearchBarWidget the results page uses, so the
          // chrome (glass, rounded 28, blur) is identical between home and
          // /search. We stack a tap layer over the text field area so a
          // tap navigates to /search (instead of focusing the keyboard);
          // the Smart Search pill stays interactive thanks to its
          // higher-priority GestureDetector.
          Stack(
            children: [
              // The bar itself, ignoring all input — we don't want the
              // keyboard to appear on home; tapping should navigate to
              // /search instead.
              IgnorePointer(
                child: SearchBarWidget(
                  hintText: t['home_search_hint'] ??
                      'Buscar servicio o empresa...',
                  onSubmitted: (_) {},
                ),
              ),
              // Tap layer covering the left portion (everything except the
              // pill on the right) → navigate to /search.
              Positioned.fill(
                right: 140,
                child: GestureDetector(
                  onTap: _triggerSearch,
                  behavior: HitTestBehavior.opaque,
                  child: const SizedBox.expand(),
                ),
              ),
              // Smart Search pill on the right, on top of the bar so its
              // own tap handler is reachable.
              Positioned(
                top: 0,
                bottom: 0,
                right: 6,
                child: Center(
                  child: _SmartSearchPill(
                    label: t['smart_search'] ?? 'Smart Search',
                    onTap: _openSmartConnek,
                  ),
                ),
              ),
            ],
          ),

          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            child: widget.compactMode
                ? const SizedBox.shrink()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),

                      // Below-bar content - fades out on search tap
                      FadeTransition(
                        opacity: _contentFade,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Category chips label
                            Text(
                              t['home_browse_category'] ?? 'Explorar por categoría',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 11,
                                color: textMuted,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0.4,
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 38,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                physics: const ClampingScrollPhysics(),
                                itemCount: _categories.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (context, i) {
                                  final (icon, label) = _categories[i];
                                  return GestureDetector(
                                    onTap: () => _triggerSearch(),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: chipBg,
                                        // Capsule shape — mockup pills are
                                        // fully rounded, not 12px.
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: chipBorder,
                                          width: 1,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            icon,
                                            size: 14,
                                            color: textPrimary.withValues(
                                              alpha: 0.85,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            label,
                                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: textPrimary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),

                            const SizedBox(height: 22),

                            // ── Sponsored business card (mock for now) ──
                            _SponsoredCard(
                              isDark: isDark,
                              softBg: softBg,
                              textPrimary: textPrimary,
                              textMuted: textMuted,
                              onTap: _triggerSearch,
                            ),

                            const SizedBox(height: 22),


                          ],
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

/// One-shot fade-in + slide-down "ghost" entrance for any child. Triggers
/// once on mount, after the optional [delay], and then stays settled.
class _GhostFadeIn extends StatefulWidget {
  const _GhostFadeIn({
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration delay;

  @override
  State<_GhostFadeIn> createState() => _GhostFadeInState();
}

class _GhostFadeInState extends State<_GhostFadeIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    final slide = Tween<Offset>(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(fade);
    return FadeTransition(
      opacity: fade,
      child: SlideTransition(position: slide, child: widget.child),
    );
  }
}

/// Real sponsored business card — pulls from `featuredBusinessesProvider`
/// (the same Supabase query the Discover feed uses) so the user always
/// sees a real Connek business in the "Patrocinado" slot. Picks one
/// business pseudo-randomly per session (rotates by id hash + minute) so
/// it isn't always the same one. Visual is intentionally close to the
/// Discover destacado card: hero image + avatar row + verified tick +
/// rating + reviews.
class _SponsoredCard extends ConsumerWidget {
  const _SponsoredCard({
    required this.isDark,
    required this.softBg,
    required this.textPrimary,
    required this.textMuted,
    required this.onTap,
  });

  final bool isDark;
  final Color softBg;
  final Color textPrimary;
  final Color textMuted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncBiz = ref.watch(featuredBusinessesProvider);
    return asyncBiz.when(
      loading: () => _placeholder(softBg),
      error: (_, _) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        // Rotate every 30s across the available list so reloads or returns
        // to the home don't always show the same one. Stable within a
        // 30-second window so build storms don't flicker the card.
        final bucket =
            (DateTime.now().millisecondsSinceEpoch ~/ 30000) % list.length;
        final business = list[bucket];
        return _build(context, business);
      },
    );
  }

  Widget _placeholder(Color bg) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 200,
        color: bg,
      ),
    );
  }

  Widget _build(BuildContext context, FeaturedBusiness business) {
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final shadow = BoxShadow(
      color: CkColors.neutral1000.withValues(alpha: isDark ? 0.30 : 0.06),
      blurRadius: 18,
      offset: const Offset(0, 6),
    );

    return GestureDetector(
      onTap: () => context.push('/public/business/${business.id}'),
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── "Patrocinado · AD" header line above the card ──────────
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Patrocinado',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    color: textMuted,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: CkColors.warning100,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'AD',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 10,
                      color: CkColors.warning700,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Card body ──────────────────────────────────────────────
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [shadow],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Hero image (banner if available, else profile, else
                // gradient fallback).
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(18),
                  ),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: _hero(business, softBg),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Row(
                    children: [
                      // Avatar
                      ClipOval(
                        child: SizedBox(
                          width: 38,
                          height: 38,
                          child: business.avatarUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: business.avatarUrl!,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) =>
                                      _avatarFallback(
                                    business.name,
                                    softBg,
                                    textPrimary,
                                  ),
                                )
                              : _avatarFallback(
                                  business.name,
                                  softBg,
                                  textPrimary,
                                ),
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
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary,
                                    ),
                                  ),
                                ),
                                if (business.verified) ...[
                                  const SizedBox(width: 4),
                                  const Icon(
                                    HugeIcons
                                        .strokeRoundedCheckmarkBadge02,
                                    size: 14,
                                    color: CkColors.info500,
                                  ),
                                ],
                              ],
                            ),
                            if ((business.category ?? '').isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                business.category!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 12,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (business.avgRating != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: CkColors.warning500,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              business.avgRating!.toStringAsFixed(1),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            if (business.reviewsCount != null) ...[
                              const SizedBox(width: 4),
                              Text(
                                '(${business.reviewsCount})',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 11,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hero(FeaturedBusiness business, Color fallbackBg) {
    final url = business.bannerUrl ?? business.avatarUrl;
    if (url == null) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [CkColors.primary500, CkColors.primary700],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          business.name.isEmpty
              ? '?'
              : business.name[0].toUpperCase(),
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: CkColors.neutral0,
            fontSize: 56,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
    }
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (_, _) => Container(color: fallbackBg),
      errorWidget: (_, _, _) => Container(color: fallbackBg),
    );
  }

  Widget _avatarFallback(String name, Color bg, Color textColor) {
    final ch = name.isEmpty ? '?' : name[0].toUpperCase();
    return Container(
      color: bg,
      alignment: Alignment.center,
      child: Text(
        ch,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Hero title that types out N prompts on a loop. Each prompt is a
/// (verb, noun) pair: the verb is rendered in [primaryColor] and the
/// noun in [accentColor] (mockup uses a blue accent on the last word).
class _TypingHero extends StatefulWidget {
  const _TypingHero({
    required this.prompts,
    required this.primaryColor,
    required this.accentColor,
  });

  final List<(String verb, String noun)> prompts;
  final Color primaryColor;
  final Color accentColor;

  @override
  State<_TypingHero> createState() => _TypingHeroState();
}

class _TypingHeroState extends State<_TypingHero>
    with SingleTickerProviderStateMixin {
  static const _typingSpeed = Duration(milliseconds: 55);
  static const _deletingSpeed = Duration(milliseconds: 28);
  static const _holdAfterTyped = Duration(milliseconds: 1600);
  static const _holdAfterDeleted = Duration(milliseconds: 250);

  int _idx = 0;
  // Total chars currently typed across "verb + noun".
  int _typed = 0;
  bool _isDeleting = false;
  Timer? _ticker;

  late final AnimationController _cursorBlink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _scheduleNextStep();
  }

  String get _fullPhrase =>
      widget.prompts[_idx].$1 + widget.prompts[_idx].$2;

  void _scheduleNextStep() {
    _ticker?.cancel();
    final full = _fullPhrase;

    if (!_isDeleting && _typed == full.length) {
      _ticker = Timer(_holdAfterTyped, () {
        if (!mounted) return;
        setState(() => _isDeleting = true);
        _scheduleNextStep();
      });
      return;
    }

    if (_isDeleting && _typed == 0) {
      _ticker = Timer(_holdAfterDeleted, () {
        if (!mounted) return;
        setState(() {
          _isDeleting = false;
          _idx = (_idx + 1) % widget.prompts.length;
        });
        _scheduleNextStep();
      });
      return;
    }

    final speed = _isDeleting ? _deletingSpeed : _typingSpeed;
    _ticker = Timer(speed, () {
      if (!mounted) return;
      setState(() {
        _typed = _isDeleting ? _typed - 1 : _typed + 1;
      });
      _scheduleNextStep();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _cursorBlink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (verb, noun) = widget.prompts[_idx];
    // Split the typed prefix between verb (primary color) and noun
    // (accent color) so the colored portion grows naturally.
    final verbShown = _typed <= verb.length ? verb.substring(0, _typed) : verb;
    final nounShown = _typed <= verb.length
        ? ''
        : noun.substring(0, _typed - verb.length);

    final baseStyle = TextStyle(fontFamily: 'GoogleSansFlex', 
      fontSize: 38,
      fontWeight: FontWeight.w800,
      color: widget.primaryColor,
      height: 1.05,
      letterSpacing: -1.0,
    );

    // Reserve two lines of vertical space so the layout doesn't jump as
    // the longest phrase types in.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 88),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: verbShown),
            TextSpan(
              text: nounShown,
              style: TextStyle(color: widget.accentColor),
            ),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: FadeTransition(
                opacity: _cursorBlink,
                child: Padding(
                  padding: const EdgeInsets.only(left: 2, bottom: 4),
                  child: Container(
                    width: 3,
                    height: 32,
                    color: widget.accentColor,
                  ),
                ),
              ),
            ),
          ],
        ),
        style: baseStyle,
      ),
    );
  }
}

/// Compact "Smart Search" pill that lives at the right edge of the home
/// search bar. Dispatches to the smart-connek voice/AI dialog.
class _SmartSearchPill extends StatelessWidget {
  const _SmartSearchPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: CkColors.info600,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              HugeIcons.strokeRoundedAiMagic,
              color: CkColors.neutral0,
              size: 14,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


// ═══════════════════════════════════════════════════════════════════════════
