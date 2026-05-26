import 'dart:async';

import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/ui/componentes/widgets/empty_space.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # HomeHero — sección dark del home (título + search + categorías)
///
/// Pantalla principal estilo "Find & book services". Header dark con:
///
/// - Título grande **centrado** con efecto **typewriter** — cicla entre
///   varias frases (ej. "Find & book **services**" → "Hire trusted
///   **pros**" → …). Cada frase ≤ 5 palabras.
/// - Trust badges horizontales **rotativos** — el set entero hace
///   fade-cross-fade a otro set cada N segundos.
/// - Pill search bar con icono `mic` (acción AI/voice).
/// - "Browse by category" + chips horizontales (emoji + label).
///
/// **No incluye topbar (logo + acciones)** — la app shell (`AppLayout`)
/// ya pinta el header global con logo, plus, bell y burger menu. Que
/// el hero duplique esos controles solo confunde y desperdicia espacio
/// vertical.
///
/// El componente es PURA UI — sin lógica de dominio. Recibe callbacks
/// por prop. Para customizar copy y categorías, pasá los parámetros.
///
/// Pensado para vivir como hero scrollable (curva inferior 18px). El
/// padre suele ser un `SingleChildScrollView` con contenido blanco
/// debajo (stats row + service cards).
class HomeHero extends StatelessWidget {
  /// Frases del título — cicla con typewriter. Cada frase = prefix
  /// (blanco) + accent (azul). Por convención, máx 5 palabras totales.
  /// Si pasás una sola frase, no anima.
  final List<HomeHeroTitle> titlePhrases;

  /// Sets de trust badges — el componente hace cross-fade entre sets.
  /// Cada set tiene 2-4 badges. Si pasás un solo set, no anima.
  final List<List<HomeHeroTrustBadge>> trustBadgeSets;

  /// Placeholder del search bar (texto gris adentro).
  final String searchHint;
  final VoidCallback? onSearchTap;

  /// Acción del botón "mic" / AI dentro del search bar (círculo azul).
  final VoidCallback? onMicTap;

  /// Label de la sección de categorías.
  final String categoriesLabel;

  /// Categorías a mostrar como chips horizontales.
  final List<HomeHeroCategory> categories;
  final ValueChanged<HomeHeroCategory>? onCategoryTap;

  /// Color de acento del título (palabra coloreada). Default azul Connek.
  final Color accentColor;

  /// Color de fondo del hero. Default `CkColors.heroDark` (#26262B).
  final Color backgroundColor;

  /// Milisegundos por carácter en el typewriter del título. Default 70ms.
  final int typingSpeedMs;

  /// Tiempo que la frase queda quieta antes de pasar a la siguiente.
  /// Default 2200ms.
  final int titleHoldMs;

  /// Intervalo entre cambios de trust-badge set. Default 4 seg.
  final Duration trustBadgeInterval;

  const HomeHero({
    super.key,
    this.titlePhrases = const [
      HomeHeroTitle(prefix: 'Find & book ', accent: 'services'),
      HomeHeroTitle(prefix: 'Hire trusted ', accent: 'pros'),
      HomeHeroTitle(prefix: 'Discover local ', accent: 'talent'),
      HomeHeroTitle(prefix: 'Get help ', accent: 'today'),
      HomeHeroTitle(prefix: 'Connect with ', accent: 'experts'),
    ],
    this.trustBadgeSets = const [
      [
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedShield01,
          label: 'Trusted business',
        ),
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedTick02,
          label: 'Verified services',
        ),
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedFlash,
          label: 'Fast hiring',
        ),
      ],
      [
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedSecurityLock,
          label: 'Secure payments',
        ),
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedStar,
          label: 'Real reviews',
        ),
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedTimer01,
          label: '24h response',
        ),
      ],
      [
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedUserCheck01,
          label: 'Vetted experts',
        ),
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedClock01,
          label: 'On-time work',
        ),
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedLocation01,
          label: 'Live tracking',
        ),
      ],
      [
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedDollarCircle,
          label: 'Fair pricing',
        ),
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedSparkles,
          label: 'Quality work',
        ),
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedRocket01,
          label: 'Quick booking',
        ),
      ],
      [
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedHome01,
          label: 'Local pros',
        ),
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedAward01,
          label: 'Top rated',
        ),
        HomeHeroTrustBadge(
          icon: HugeIcons.strokeRoundedCalendar03,
          label: 'Same day',
        ),
      ],
    ],
    this.searchHint = 'Search leads',
    this.onSearchTap,
    this.onMicTap,
    this.categoriesLabel = 'Browse by category',
    this.categories = const [],
    this.onCategoryTap,
    this.accentColor = CkColors.info600,
    this.backgroundColor = CkColors.heroDark,
    this.typingSpeedMs = 70,
    this.titleHoldMs = 2200,
    this.trustBadgeInterval = const Duration(seconds: 4),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(18),
        ),
      ),
      child: Padding(
        // Horizontal padding del hero se achica 16 → 12 en móviles muy
        // chicos (≤360dp) para dejar más ancho al contenido.
        padding: EdgeInsets.fromLTRB(
          CkResponsive.value(context, base: 16, xs: 12, md: 24, lg: 32),
          0,
          CkResponsive.value(context, base: 16, xs: 12, md: 24, lg: 32),
          28,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // ── Reserve para el AppLayout header (status bar + chrome
            //    flotante con logo + iconos + burger). Sin esto el title
            //    choca con los iconos del header global.
            const EmptySpace(),
            const SizedBox(height: 8),
            // ── Title centrado con typewriter ──
            _TypewriterTitle(
                phrases: titlePhrases,
                accentColor: accentColor,
                typingSpeedMs: typingSpeedMs,
                holdMs: titleHoldMs,
              ),
              const SizedBox(height: 12),
              // ── Trust badges rotativos ──
              _CycledTrustBadges(
                sets: trustBadgeSets,
                interval: trustBadgeInterval,
              ),
              const SizedBox(height: 24),
              // ── Search bar con mic ──
              _SearchBar(
                hint: searchHint,
                onTap: onSearchTap,
                onMicTap: onMicTap,
                accentColor: accentColor,
              ),
              const SizedBox(height: 24),
              // ── "Browse by category" label ──
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  categoriesLabel,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral500,
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // ── Category chips ──
              if (categories.isNotEmpty)
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, i) {
                      final c = categories[i];
                      return _CategoryChip(
                        icon: c.icon,
                        iconColor: c.iconColor,
                        label: c.label,
                        onTap: onCategoryTap == null
                            ? null
                            : () => onCategoryTap!(c),
                      );
                    },
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class HomeHeroTitle {
  final String prefix;
  final String accent;
  const HomeHeroTitle({required this.prefix, required this.accent});
}

class HomeHeroTrustBadge {
  final IconData icon;
  final String label;
  const HomeHeroTrustBadge({required this.icon, required this.label});
}

class HomeHeroCategory {
  /// Icono que representa la categoría (HugeIcons recomendado).
  final IconData icon;

  /// Color de acento del icono. Se usa para el tint del círculo (alpha
  /// 0.18) y el color sólido del icon. Default azul Connek.
  final Color iconColor;

  final String label;

  /// Identificador opcional para mapear a una ruta o filtro al hacer tap.
  final String? value;

  const HomeHeroCategory({
    required this.icon,
    required this.label,
    this.iconColor = CkColors.info600,
    this.value,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Typewriter title — escribe la frase letra a letra, mantiene unos
// segundos, borra letra a letra, salta a la siguiente.
// ─────────────────────────────────────────────────────────────────────────────

class _TypewriterTitle extends StatefulWidget {
  final List<HomeHeroTitle> phrases;
  final Color accentColor;
  final int typingSpeedMs;
  final int holdMs;

  const _TypewriterTitle({
    required this.phrases,
    required this.accentColor,
    required this.typingSpeedMs,
    required this.holdMs,
  });

  @override
  State<_TypewriterTitle> createState() => _TypewriterTitleState();
}

enum _TypePhase { typing, holding, deleting }

class _TypewriterTitleState extends State<_TypewriterTitle> {
  Timer? _ticker;
  int _index = 0;
  int _shown = 0;
  _TypePhase _phase = _TypePhase.typing;

  String get _currentFull =>
      '${widget.phrases[_index].prefix}${widget.phrases[_index].accent}';

  int get _prefixLen => widget.phrases[_index].prefix.length;

  @override
  void initState() {
    super.initState();
    if (widget.phrases.length <= 1) {
      _shown = _currentFull.length;
      return;
    }
    _scheduleTick();
  }

  void _scheduleTick() {
    _ticker?.cancel();
    final dur = _phase == _TypePhase.holding
        ? Duration(milliseconds: widget.holdMs)
        : _phase == _TypePhase.deleting
            ? Duration(milliseconds: (widget.typingSpeedMs * 0.45).round())
            : Duration(milliseconds: widget.typingSpeedMs);
    _ticker = Timer(dur, _onTick);
  }

  void _onTick() {
    if (!mounted) return;
    switch (_phase) {
      case _TypePhase.typing:
        if (_shown < _currentFull.length) {
          setState(() => _shown++);
        } else {
          _phase = _TypePhase.holding;
        }
        break;
      case _TypePhase.holding:
        _phase = _TypePhase.deleting;
        break;
      case _TypePhase.deleting:
        if (_shown > 0) {
          setState(() => _shown--);
        } else {
          setState(() {
            _index = (_index + 1) % widget.phrases.length;
            _phase = _TypePhase.typing;
          });
        }
        break;
    }
    _scheduleTick();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown.clamp(0, _currentFull.length);
    final prefixVisible = shown.clamp(0, _prefixLen);
    final accentVisible = (shown - _prefixLen).clamp(0, _currentFull.length);

    // Title se achica en móviles muy chicos para no overflowear / wrap feo.
    // 28pt en ≤360dp · 32pt default · 36pt en tablet · 40pt en desktop.
    final fz = CkResponsive.font(
      context,
      base: 32,
      xs: 28,
      md: 36,
      lg: 40,
    );

    return SizedBox(
      width: double.infinity,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Text.rich(
          textAlign: TextAlign.center,
          TextSpan(
            children: [
              TextSpan(
                text: _currentFull.substring(0, prefixVisible),
                style: TextStyle(fontFamily: 'GoogleSansFlex',
                  color: CkColors.neutral0,
                  fontSize: fz,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              TextSpan(
                text: _currentFull.substring(
                  _prefixLen,
                  _prefixLen + accentVisible,
                ),
                style: TextStyle(fontFamily: 'GoogleSansFlex',
                  color: widget.accentColor,
                  fontSize: fz,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              // Cursor parpadeante mientras escribe/borra
              if (_phase != _TypePhase.holding)
                TextSpan(
                  text: '|',
                  style: TextStyle(fontFamily: 'GoogleSansFlex',
                    color: widget.accentColor.withValues(alpha: 0.75),
                    fontSize: fz,
                    fontWeight: FontWeight.w400,
                    height: 1.15,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Trust badges — cross-fade entre sets cada N segundos.
// ─────────────────────────────────────────────────────────────────────────────

class _CycledTrustBadges extends StatefulWidget {
  final List<List<HomeHeroTrustBadge>> sets;
  final Duration interval;

  const _CycledTrustBadges({
    required this.sets,
    required this.interval,
  });

  @override
  State<_CycledTrustBadges> createState() => _CycledTrustBadgesState();
}

class _CycledTrustBadgesState extends State<_CycledTrustBadges> {
  Timer? _timer;
  int _currentSet = 0;

  @override
  void initState() {
    super.initState();
    if (widget.sets.length <= 1) return;
    _timer = Timer.periodic(widget.interval, (_) {
      if (!mounted) return;
      setState(() {
        _currentSet = (_currentSet + 1) % widget.sets.length;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final badges = widget.sets[_currentSet];
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: child,
      ),
      child: Wrap(
        key: ValueKey(_currentSet),
        spacing: 12,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          for (final b in badges)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  b.icon,
                  size: 14,
                  color: CkColors.neutral400,
                ),
                const SizedBox(width: 4),
                Text(
                  b.label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral400,
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Sub-widgets internos
// ─────────────────────────────────────────────────────────────────────────────

class _SearchBar extends StatelessWidget {
  final String hint;
  final VoidCallback? onTap;
  final VoidCallback? onMicTap;
  final Color accentColor;

  const _SearchBar({
    required this.hint,
    required this.accentColor,
    this.onTap,
    this.onMicTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        decoration: BoxDecoration(
          color: CkColors.white10,
          border: Border.all(
            color: CkColors.neutral600,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          children: [
            Icon(
              HugeIcons.strokeRoundedSearch01,
              size: 20,
              color: CkColors.neutral0.withValues(alpha: 0.6),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'GoogleSansFlex',
                  color: CkColors.neutral400,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            GestureDetector(
              onTap: onMicTap,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedMic01,
                  color: CkColors.neutral0,
                  size: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback? onTap;

  const _CategoryChip({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
        decoration: BoxDecoration(
          color: CkColors.neutral0.withValues(alpha: 0.04),
          border: Border.all(
            color: CkColors.neutral700,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon circle uniforme: fondo blanco + icono negro.
            // El `iconColor` por categoría se ignora a propósito —
            // el chip se ve consistente y minimal sobre el hero dark.
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: CkColors.neutral0,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 17, color: CkColors.neutral1000),
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
