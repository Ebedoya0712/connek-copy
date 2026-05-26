import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsActionListCard
///
/// Tarjeta de lista generica que cubre los patrones visibles en los
/// dashboards de cliente (Bookings, Invoices, Opportunities) y negocio
/// (Leads, Sales).
///
/// Layout:
///
/// ```
/// ┌────────────────────────────────────────────────┐
/// │ [leading] Title             [trailing]         │
/// │           subtitle                             │
/// │                                                │
/// │ [📅 icon] footerText                           │   <- footer opcional
/// └────────────────────────────────────────────────┘
/// ```
///
/// Slots:
///
/// - `leading`: Widget opcional (avatar, icon-square, foto). `null` = sin
///   leading; el texto arranca pegado al borde izquierdo.
/// - `title`: Texto principal en bold. Required.
/// - `subtitle`: Texto secundario en muted. Opcional.
/// - `footerIcon` + `footerText`: Fila inferior con icono + texto chico.
///   Tipico para fechas ("📅 May 10, 2026 at 2:30 PM"). Opcional — si no
///   se pasa, la card es solo top section.
/// - `trailing`: Widget opcional alineado a la derecha del title row.
///   Tipico: chevron, monto azul, label "45 offers".
/// - `onTap`: callback opcional.
///
/// ## Helpers de leading
///
/// - [DsActionLeadingAvatar] — avatar circular con imagen + fallback.
/// - [DsActionLeadingIconSquare] — icono dentro de cuadrado pintado.
///
/// ## Helpers de trailing
///
/// - [DsActionTrailingChevron] — flecha → muted.
/// - [DsActionTrailingAmount] — monto en azul brand.
/// - [DsActionTrailingLabel] — texto pequeno en azul ("45 offers").
///
/// ## Uso
///
/// ```dart
/// // Bookings card (con avatar + footer fecha + chevron)
/// DsActionListCard(
///   leading: DsActionLeadingAvatar(imageUrl: biz.image, fallbackText: biz.name),
///   title: biz.name,
///   subtitle: 'UX/UI Design',
///   footerIcon: HugeIcons.strokeRoundedCalendar03,
///   footerText: 'Apr 25, 2026 at 11:00 AM',
///   trailing: const DsActionTrailingChevron(),
///   onTap: () => openBooking(b.id),
/// );
///
/// // Invoice card (sin leading, con monto azul a la derecha)
/// DsActionListCard(
///   title: 'INV-578496',
///   subtitle: 'Gabriela Perez',
///   footerIcon: HugeIcons.strokeRoundedCalendar03,
///   footerText: 'Feb 16, 2026 at 11:30 AM',
///   trailing: const DsActionTrailingAmount('\$35.767,90'),
///   onTap: () => openInvoice(inv.id),
/// );
///
/// // Opportunity card (con folder icon-square + "X offers" a la derecha)
/// DsActionListCard(
///   leading: const DsActionLeadingIconSquare(
///     icon: HugeIcons.strokeRoundedFolder01,
///   ),
///   title: 'Landing page',
///   subtitle: 'Service',
///   footerIcon: HugeIcons.strokeRoundedCalendar03,
///   footerText: 'Feb 16, 2026 at 11:30 AM',
///   trailing: const DsActionTrailingLabel('45 offers'),
///   onTap: () => openRequest(r.id),
/// );
/// ```
class DsActionListCard extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final IconData? footerIcon;
  final String? footerText;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Border radius del card. Default rs6 (16).
  final double borderRadius;

  /// Padding interior del top section. Default sp5 (16).
  final EdgeInsetsGeometry padding;

  const DsActionListCard({
    super.key,
    required this.title,
    this.leading,
    this.subtitle,
    this.footerIcon,
    this.footerText,
    this.trailing,
    this.onTap,
    this.borderRadius = CkRadius.rs6,
    this.padding = const EdgeInsets.all(CkSpacing.sp5),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? CkColors.neutral800 : CkColors.neutral0;
    final footerBg = isDark ? CkColors.neutral900 : CkColors.neutral50;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.5)
        : CkColors.neutral500;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral100;
    final hasFooter =
        footerText != null && footerText!.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.02),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
        border: Border.all(
          color: borderColor,
          width: isDark ? 1 : 1.5,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 2),
        child: Material(
          color: cardBg,
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Top section: leading + title/subtitle + trailing ───
                Padding(
                  padding: padding,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (leading != null) ...[
                        leading!,
                        const SizedBox(width: CkSpacing.sp4),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'GoogleSansFlex',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            if (subtitle != null && subtitle!.isNotEmpty) ...[
                              const SizedBox(height: CkSpacing.sp1),
                              Text(
                                subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'GoogleSansFlex',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: mutedColor,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (trailing != null) ...[
                        const SizedBox(width: CkSpacing.sp3),
                        trailing!,
                      ],
                    ],
                  ),
                ),

                // ── Footer section (calendar + date row) ────────────────
                if (hasFooter)
                  Container(
                    color: footerBg,
                    padding: const EdgeInsets.symmetric(
                      horizontal: CkSpacing.sp5,
                      vertical: CkSpacing.sp4,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          footerIcon ?? HugeIcons.strokeRoundedCalendar03,
                          size: 16,
                          color: mutedColor,
                        ),
                        const SizedBox(width: CkSpacing.sp3),
                        Expanded(
                          child: Text(
                            footerText!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'GoogleSansFlex',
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

// ─────────────────────────────────────────────────────────────────────────────
// LEADING HELPERS — pasalos al `leading:` de [DsActionListCard].
// ─────────────────────────────────────────────────────────────────────────────

/// Avatar circular con imagen (CachedNetworkImage) y fallback a inicial.
class DsActionLeadingAvatar extends StatelessWidget {
  final String? imageUrl;
  final String fallbackText;
  final Color? bgColor;
  final double size;

  const DsActionLeadingAvatar({
    super.key,
    required this.fallbackText,
    this.imageUrl,
    this.bgColor,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    final initial = fallbackText.trim().isNotEmpty
        ? fallbackText.trim()[0].toUpperCase()
        : '?';
    final usable = imageUrl != null &&
        imageUrl!.isNotEmpty &&
        (imageUrl!.startsWith('http://') || imageUrl!.startsWith('https://'));
    final bg = bgColor ?? CkColors.secondary500;

    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: usable
            ? CachedNetworkImage(
                imageUrl: imageUrl!,
                fit: BoxFit.cover,
                placeholder: (_, _) => Container(color: bg),
                errorWidget: (_, _, _) => _initialsFallback(initial, bg),
              )
            : _initialsFallback(initial, bg),
      ),
    );
  }

  Widget _initialsFallback(String initial, Color bg) {
    return Container(
      color: bg,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: 'GoogleSansFlex',
          fontSize: size * 0.4,
          fontWeight: FontWeight.w700,
          color: CkColors.neutral0,
        ),
      ),
    );
  }
}

/// Icono dentro de un cuadrado con fondo tintado (variante "icon-square").
/// Util para opportunities/projects con folder icon, o categorias.
class DsActionLeadingIconSquare extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final Color? backgroundColor;
  final double size;

  const DsActionLeadingIconSquare({
    super.key,
    required this.icon,
    this.iconColor,
    this.backgroundColor,
    this.size = 44,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = iconColor ?? CkColors.primary500;
    final bg = backgroundColor ??
        (isDark
            ? CkColors.neutral0.withValues(alpha: 0.06)
            : CkColors.neutral100);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(CkRadius.rs5),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.5, color: fg),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TRAILING HELPERS — pasalos al `trailing:` de [DsActionListCard].
// ─────────────────────────────────────────────────────────────────────────────

/// Chevron muted estandar (`>`).
class DsActionTrailingChevron extends StatelessWidget {
  const DsActionTrailingChevron({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark
        ? CkColors.neutral0.withValues(alpha: 0.4)
        : CkColors.neutral400;
    return Icon(
      HugeIcons.strokeRoundedArrowRight01,
      size: 20,
      color: color,
    );
  }
}

/// Monto destacado en azul brand. Para invoice/cotizaciones.
class DsActionTrailingAmount extends StatelessWidget {
  final String label;
  final Color? color;

  const DsActionTrailingAmount(this.label, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontFamily: 'GoogleSansFlex',
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: color ?? CkColors.info500,
      ),
    );
  }
}

/// Label pequeno en azul ("45 offers", "10 propuestas").
class DsActionTrailingLabel extends StatelessWidget {
  final String label;
  final Color? color;

  const DsActionTrailingLabel(this.label, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontFamily: 'GoogleSansFlex',
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: color ?? CkColors.info500,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SKELETON — placeholder mientras carga la lista.
// ─────────────────────────────────────────────────────────────────────────────

/// Esqueleto pulsante que mimetiza la estructura de [DsActionListCard].
/// Render: leading circular + 2 lineas de texto + footer + trailing dot.
class DsActionListCardSkeleton extends StatefulWidget {
  /// Si es true incluye el footer (date row). Default true.
  final bool withFooter;

  /// Si es true incluye el leading circular. Default true.
  final bool withLeading;

  const DsActionListCardSkeleton({
    super.key,
    this.withFooter = true,
    this.withLeading = true,
  });

  @override
  State<DsActionListCardSkeleton> createState() =>
      _DsActionListCardSkeletonState();
}

class _DsActionListCardSkeletonState extends State<DsActionListCardSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? CkColors.neutral800 : CkColors.neutral0;
    final footerBg = isDark ? CkColors.neutral900 : CkColors.neutral50;
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.06)
        : CkColors.neutral100;

    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final base = isDark
            ? CkColors.neutral0.withValues(alpha: 0.06)
            : CkColors.neutral200;
        final highlight = isDark
            ? CkColors.neutral0.withValues(alpha: 0.10)
            : CkColors.neutral100;
        final pulse = Color.lerp(base, highlight, _c.value)!;

        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CkRadius.rs6),
            border: Border.all(color: borderColor, width: isDark ? 1 : 1.5),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(CkRadius.rs6 - 2),
            child: Container(
              color: cardBg,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(CkSpacing.sp5),
                    child: Row(
                      children: [
                        if (widget.withLeading) ...[
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: pulse,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: CkSpacing.sp4),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: double.infinity,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: pulse,
                                  borderRadius:
                                      BorderRadius.circular(CkRadius.rs2),
                                ),
                              ),
                              const SizedBox(height: CkSpacing.sp3),
                              Container(
                                width: 140,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: pulse,
                                  borderRadius:
                                      BorderRadius.circular(CkRadius.rs2),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: CkSpacing.sp3),
                        Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: pulse,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.withFooter)
                    Container(
                      color: footerBg,
                      padding: const EdgeInsets.symmetric(
                        horizontal: CkSpacing.sp5,
                        vertical: CkSpacing.sp4,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: pulse,
                              borderRadius:
                                  BorderRadius.circular(CkRadius.rs2),
                            ),
                          ),
                          const SizedBox(width: CkSpacing.sp3),
                          Container(
                            width: 180,
                            height: 11,
                            decoration: BoxDecoration(
                              color: pulse,
                              borderRadius:
                                  BorderRadius.circular(CkRadius.rs2),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
