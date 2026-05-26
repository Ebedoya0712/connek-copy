import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:connek_frontend/core/constants/business_categories.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import '../../../discover/discover_page.dart';
import '../widgets/home_reels_card.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final PageController _pageController = PageController();
  // page 0 = Home, pages 1+ = Reels
  bool _isInReels = false;
  bool _welcomeShown = false;

  List<DiscoverPost> get _filteredDiscoverPosts {
    final allPosts =
        ref.read(discoverPostsProvider).valueOrNull ?? kDiscoverPosts;
    
    // Sólo mostrar posts que tengan imagen o video
    return allPosts.where((p) => 
        (p.imageUrl != null && p.imageUrl!.isNotEmpty) || 
        (p.videoUrl != null && p.videoUrl!.isNotEmpty)
    ).toList();
  }

  @override
  void initState() {
    super.initState();
    _pageController.addListener(_onPageScroll);
  }

  void _onPageScroll() {
    if (!_pageController.hasClients) return;
    final page = _pageController.page ?? 0;
    // page 0 = Home, pages 1+ = Reels
    final inReels = page >= 0.5; // transparent from page 1 onwards
    if (_isInReels != inReels) {
      setState(() => _isInReels = inReels);
      // Notify the global layout to go transparent
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(discoverModeProvider.notifier).state = inReels;
      });
    }
  }

  @override
  void dispose() {
    _pageController.removeListener(_onPageScroll);
    _pageController.dispose();
    // Reset discover mode when leaving the page
    try {
      ref.read(discoverModeProvider.notifier).state = false;
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final posts = _filteredDiscoverPosts;

    // Status bar + safe area top match el hero dark (#26262B).
    // Independiente del tema — el hero del home siempre es oscuro,
    // y los iconos del status bar deben ser claros para verse.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: CkColors.heroDark,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Material(
      // Scaffold bg adapta a tema. Light: blanco; Dark: dark surface.
      color: Theme.of(context).scaffoldBackgroundColor,
      child: GestureDetector(
        onTap: () {
          FocusScope.of(context).unfocus();
          FocusManager.instance.primaryFocus?.unfocus();
        },
        behavior: HitTestBehavior.translucent,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: _pageController,
              scrollDirection: Axis.vertical,
              // PageView is always swipeable. The page-0 inner SingleChildScrollView
              // and the page-N+ reel ListViews own their own scroll; when they hit
              // their boundary the gesture overflows back into the PageView, which
              // is exactly what we want for the home→discover and reel→reel cases.
              // Efectivamente looping infinito si hay posts, o 2 páginas si no hay para mantener la vista de Discover
              itemCount: posts.isEmpty ? 2 : posts.length + 1,
              itemBuilder: (context, index) {
                // ─── Page 0: Normal Home ────────────────────────────────────
                if (index == 0) {
                  return _HomeWithDiscoverTeaser(
                    isDark: isDark,
                    pageController: _pageController,
                  );
                }

                // ─── Pages 1+: Reels (Infinite Looping) ─────────────────────
                if (posts.isEmpty) {
                  return Container(
                    color: CkColors.neutral1000,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(HugeIcons.strokeRoundedFilterRemove, color: CkColors.white54, size: 64),
                          const SizedBox(height: 16),
                          Text(
                            'No hay resultados',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 24, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Prueba seleccionando otra categoría',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.white54, fontSize: 16),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                // Recycling logic: loop the index through the available posts
                final postIndex = (index - 1) % posts.length;
                final reelCard = HomeReelsCard(
                  key: ValueKey(
                    'discover_${posts[postIndex].id}_${index}_$postIndex',
                  ),
                  post: posts[postIndex],
                );

                // Show welcome overlay on the first reel if not shown yet
                if (index == 1 && !_welcomeShown) {
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      reelCard,
                      _DiscoverWelcomeOverlay(
                        isActive: _isInReels,
                        onDone: () {
                          if (mounted) setState(() => _welcomeShown = true);
                        },
                      ),
                    ],
                  );
                }

                return reelCard;
              },
            ),


          ],
        ),
      ),
    ),
    );
  }
}


// ── Colores de acento por grupo de categoría (mismas keys que
// BusinessCategories.allGroups). Usados para tintar el icon-circle
// del chip en HomeHero. ──
const Map<String, Color> _groupColors = {
  'Belleza': CkColors.secondary500,     // pink
  'Salud': CkColors.success500,       // green
  'Profesional': CkColors.info600, // blue (Connek)
  'Educación': CkColors.warning500,   // amber
  'Hogar': CkColors.info500,       // cyan
  'Eventos': CkColors.secondary500,     // purple
  'Mascotas': CkColors.warning500,    // orange
  'Otros': CkColors.neutral400,       // slate
};

/// Subset curado de `BusinessCategories.all` que aparece en los
/// chips horizontales del home. Tomamos la primera categoria de
/// cada grupo (7) + 1 extra de Profesional para tener variedad.
/// Mapeadas a `HomeHeroCategory` con icono nativo + color por grupo.
final List<HomeHeroCategory> _homeCategories = () {
  final picks = <BusinessCategory>[];
  // 1 representante por grupo (en el orden en que aparezca en BusinessCategories.all)
  final seenGroups = <String>{};
  for (final c in BusinessCategories.all) {
    if (c.group == 'Otros') continue;
    if (seenGroups.add(c.group)) picks.add(c);
  }
  return picks
      .map((c) => HomeHeroCategory(
            icon: c.icon,
            iconColor: _groupColors[c.group] ?? CkColors.info600,
            label: c.name,
            value: c.id,
          ))
      .toList();
}();

// ═══════════════════════════════════════════════════════════════════════════════
// Page 0: Home view — composición pura con DS componentes.
//
// Layout (top → bottom):
//   1. `HomeHero` — hero dark (logo, +, msg, bell, título, trust, search, chips).
//   2. `DsStatsBar` — fila de stats (2.000+ / 50+ / 4.9 ★).
//   3. Service cards horizontales (`DsServiceCard`).
//   4. Discover teaser — peek visual al final que dispara el swipe-up
//      al feed de reels en `pageController.animateToPage(1)`.
// ═══════════════════════════════════════════════════════════════════════════════
class _HomeWithDiscoverTeaser extends ConsumerWidget {
  final bool isDark;
  final PageController pageController;
  const _HomeWithDiscoverTeaser({
    required this.isDark,
    required this.pageController,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final screenHeight = MediaQuery.sizeOf(context).height;

    // Obtener el primer post que tenga una imagen o video para usarlo
    // como 'bichito' asomándose en el peek-teaser final.
    final allPosts =
        ref.watch(discoverPostsProvider).valueOrNull ?? kDiscoverPosts;
    final firstPost = allPosts.where((p) =>
      (p.imageUrl != null && p.imageUrl!.isNotEmpty) ||
      (p.videoUrl != null && p.videoUrl!.isNotEmpty)
    ).firstOrNull ?? (allPosts.isNotEmpty ? allPosts.first : null);

    // Service cards mock — tomamos los primeros 6 posts con imagen
    // para mostrar como "Featured". En el futuro esto vendría de su
    // propio provider (`featuredServicesProvider`).
    final featured = allPosts
        .where((p) => p.imageUrl != null && p.imageUrl!.isNotEmpty)
        .take(6)
        .toList();

    return Container(
      // Fondo del scaffold del home — adapta a light/dark. El hero
      // dark de arriba va full-bleed (con su propio color), el resto
      // del feed usa el bg del tema (white en light, dark surface
      // en dark).
      color: Theme.of(context).scaffoldBackgroundColor,
      // El reserve del header global lo hace `EmptySpace` dentro del
      // HomeHero — no necesitamos padding-top aca. La hero dark va
      // full-bleed desde y=0 y el contenido empieza bajo el chrome.
      // Catch the overscroll-down (and the explicit "scroll past bottom"
      // case where the inner scroll is stuck at maxScrollExtent and the
      // user keeps swiping up) — that's the user's intent to enter
      // Discover. Flutter doesn't propagate inner-scroll overscroll to
      // the parent PageView automatically, so we drive the PageView
      // animation ourselves.
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (!pageController.hasClients) return false;
          if ((pageController.page ?? 0) > 0.05) return false;
          if (n is OverscrollNotification && n.overscroll > 0) {
            pageController.animateToPage(
              1,
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
            );
            return true;
          }
          if (n is ScrollEndNotification) {
            final pos = n.metrics;
            if (pos.atEdge && pos.pixels > 0 && pos.maxScrollExtent > 0) {
              pageController.animateToPage(
                1,
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
              );
              return true;
            }
          }
          return false;
        },
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── 1. Hero dark (title + search + chips) ──
              // No incluye topbar: el AppLayout global ya pinta logo +
              // plus + bell + burger menu. Que el hero los duplique
              // confunde y roba espacio vertical.
              HomeHero(
                onSearchTap: () => context.push('/search'),
                onMicTap: () => context.push('/search?voice=1'),
                // Categorias reales del catalogo (BusinessCategories.all)
                // con icono propio y color de acento por grupo.
                categories: _homeCategories,
                onCategoryTap: (c) =>
                    context.push('/search?category=${c.value}'),
              ),
              const SizedBox(height: 16),

              // ── 2. Stats bar (2.000+ Business | 50+ Categories | 4.9 ★) ──
              const DsStatsBar(
                items: [
                  DsStatItem(value: '2.000+', label: 'Business'),
                  DsStatItem(value: '50+', label: 'Categories'),
                  DsStatItem(value: '4.9 ⭐', label: 'Rating'),
                ],
              ),
              const SizedBox(height: 16),

              // ── 3. Featured service cards (horizontal scroll) ──
              if (featured.isNotEmpty)
                SizedBox(
                  height: 220,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: featured.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, i) {
                      final p = featured[i];
                      return DsServiceCard(
                        imageUrl: p.imageUrl,
                        title: p.businessName.isNotEmpty
                            ? p.businessName
                            : 'Service',
                        price: '\$20.5/h',
                        businessName: p.businessName,
                        onTap: () => context.push('/discover'),
                      );
                    },
                  ),
                ),

              const SizedBox(height: 40),

              // ── 4. Discover Teaser (Peek-a-boo) ──
              // El usuario ya sabe que tirar para arriba aquí entra al
              // feed de reels: este bloque pasa de mini-card con borde
              // redondeado a full-bleed mientras `pageController.page`
              // crece de 0 → 1.
              if (firstPost != null)
                AnimatedBuilder(
                  animation: pageController,
                  builder: (context, child) {
                    double t = 0.0;
                    if (pageController.hasClients &&
                        pageController.position.haveDimensions) {
                      t = pageController.page ?? 0.0;
                    }
                    t = t.clamp(0.0, 1.0);
                    final effectT = (t * 3).clamp(0.0, 1.0);
                    final currentPadding = 14.0 * (1 - effectT);
                    final currentRadius = 32.0 * (1 - effectT);
                    final currentBorder = 1.5 * (1 - effectT);

                    return Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: currentPadding),
                      child: Container(
                        height: screenHeight * 0.50,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: CkColors.neutral1000,
                          borderRadius: BorderRadius.vertical(
                              top: Radius.circular(currentRadius)),
                          border: Border(
                            top: BorderSide(
                              color: CkColors.black12,
                              width: currentBorder,
                            ),
                            left: BorderSide(
                              color: CkColors.black12,
                              width: currentBorder,
                            ),
                            right: BorderSide(
                              color: CkColors.black12,
                              width: currentBorder,
                            ),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: CkColors.neutral1000
                                  .withValues(alpha: 0.15 * (1 - effectT)),
                              blurRadius: 24,
                              offset: const Offset(0, -8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.vertical(
                              top: Radius.circular(currentRadius)),
                          child: IgnorePointer(
                            child: _DiscoverTeaserPreview(post: firstPost),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Lightweight peek of the first Discover post. Renders just the cover image
// (or a gradient when only video is available) so the home page never spins
// up a VideoPlayerController or registers a VisibilityDetector key that
// collides with the real reel on page 1.
// ═══════════════════════════════════════════════════════════════════════════════
class _DiscoverTeaserPreview extends StatelessWidget {
  final DiscoverPost post;
  const _DiscoverTeaserPreview({required this.post});

  @override
  Widget build(BuildContext context) {
    final hasImage = post.imageUrl != null && post.imageUrl!.isNotEmpty;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasImage)
          CachedNetworkImage(
            imageUrl: post.imageUrl!,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: post.bannerGradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: post.bannerGradient,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.transparent, CkColors.black87],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 24,
          child: Text(
            post.businessName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: CkColors.neutral0,
              shadows: const [Shadow(color: CkColors.black54, blurRadius: 4)],
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// Overlay: Welcome Splash that displays over the first reel for 3 seconds
// ═══════════════════════════════════════════════════════════════════════════════
class _DiscoverWelcomeOverlay extends StatefulWidget {
  final bool isActive;
  final VoidCallback onDone;
  const _DiscoverWelcomeOverlay({required this.isActive, required this.onDone});

  @override
  State<_DiscoverWelcomeOverlay> createState() =>
      _DiscoverWelcomeOverlayState();
}

class _DiscoverWelcomeOverlayState extends State<_DiscoverWelcomeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl = AnimationController(
    vsync: this,
    value: 1.0, // Start fully opaque
    duration: const Duration(milliseconds: 700),
  );
  Timer? _timer;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) _start();
  }

  @override
  void didUpdateWidget(covariant _DiscoverWelcomeOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive && !_started) {
      _start();
    }
  }

  void _start() {
    _started = true;
    _timer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        _fadeCtrl.reverse().then((_) {
          if (mounted) widget.onDone();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fg = CkColors.neutral0;
    final fgSub = CkColors.white70;
    final logoAsset = 'assets/images/conneck_logo_white.png';

    return FadeTransition(
      opacity: _fadeCtrl,
      child: Container(
        color: CkColors.neutral1000.withOpacity(0.85),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── App Logo ──
                Image.asset(
                  logoAsset,
                  height: 56,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) =>
                      Icon(Icons.explore_rounded, size: 56, color: fg),
                ),

                const SizedBox(height: 40),

                // ── H4: "Bienvenido al" ──
                Text(
                  'Bienvenido al',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    color: fgSub,
                  ),
                ),

                const SizedBox(height: 6),

                // ── H1: "DISCOVER" ──
                Text(
                  'DISCOVER',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 52,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 3,
                    color: fg,
                    height: 1.0,
                  ),
                ),

                // ── H2: "CONNEKTIONS" ──
                Text(
                  'CONNEKTIONS',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 5,
                    color: fgSub,
                  ),
                ),

                const SizedBox(height: 32),

                // ── Divider ──
                Container(width: 40, height: 1.5, color: fgSub),

                const SizedBox(height: 28),

                // ── H4: Tagline ──
                Text(
                  'Un lugar donde conectar\ncon el mundo comercial\nen una sola app.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: fgSub,
                    height: 1.7,
                  ),
                ),

                const SizedBox(height: 52),

                // ── Thin loading line ──
                SizedBox(
                  width: 80,
                  child: LinearProgressIndicator(
                    backgroundColor: fgSub.withOpacity(0.15),
                    color: fg.withOpacity(0.5),
                    minHeight: 1.5,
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
