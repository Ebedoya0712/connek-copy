import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # DsStatCard family
///
/// Cards de estadística usadas en dashboards (cliente y business).
/// Dos variantes:
///
/// - [DsBigStatCard] — fila horizontal completa (icon + value + label).
///   Buena para métricas destacadas que ocupan ancho total ("spending
///   this month", "revenue today").
/// - [DsMiniStatCard] — vertical compacta. Buena en grids de 2-3
///   columnas para stats secundarias ("active requests", "upcoming
///   bookings", "unread messages").
///
/// Ambas heredan el mismo lenguaje visual (fondo neutro, icon en
/// pildora redondeada, value en bold, label muted) y respetan el
/// modo oscuro del tema actual.
///
/// ## Uso típico
///
/// ```dart
/// DsBigStatCard(
///   icon: HugeIcons.strokeRoundedCreditCard,
///   value: '\$1,250.00',
///   label: 'Spending this month',
///   onTap: () => context.push('/client/wallet'),
/// );
///
/// Row(children: [
///   Expanded(child: DsMiniStatCard(
///     icon: HugeIcons.strokeRoundedFlash,
///     value: '3',
///     label: 'Active requests',
///   )),
///   const SizedBox(width: 12),
///   Expanded(child: DsMiniStatCard(...)),
/// ]);
/// ```

const _kCardBgLight = CkColors.neutral100;
const _kCardBgDark = CkBnk.bnk2;
const _kIconBgDark = Color(0x0FFFFFFF); // white 6% alpha
const _kPrimaryLight = CkColors.neutral800;
const _kMutedLight = CkColors.neutral500;

/// Variante grande (full-width, icon a la izquierda + value + label).
class DsBigStatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final VoidCallback? onTap;

  const DsBigStatCard({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? CkColors.neutral0 : _kPrimaryLight;
    final muted = isDark ? CkColors.white60 : _kMutedLight;

    return Material(
      color: isDark ? _kCardBgDark : _kCardBgLight,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              _IconPill(
                icon: icon,
                color: primary,
                size: 44,
                radius: 14,
                bg: isDark ? _kIconBgDark : CkColors.neutral0,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: muted,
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
  }
}

/// Variante mini (vertical compacta, icon arriba-izq + value arriba-der
/// + label abajo). Pensada para grids de 2+ columnas.
class DsMiniStatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final VoidCallback? onTap;

  const DsMiniStatCard({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? CkColors.neutral0 : _kPrimaryLight;
    final muted = isDark ? CkColors.white60 : _kMutedLight;

    return Material(
      color: isDark ? _kCardBgDark : _kCardBgLight,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _IconPill(
                    icon: icon,
                    color: primary,
                    size: 36,
                    radius: 12,
                    bg: isDark ? _kIconBgDark : CkColors.neutral0,
                  ),
                  const Spacer(),
                  Text(
                    value,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Píldora con icono — átomo interno del DsStatCard family. No se
/// exporta porque `AppIcon` cubre el caso general; este es la
/// variante específica de las stat cards (con padding y radius
/// fijos para que las cards sean visualmente consistentes).
class _IconPill extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double radius;
  final Color bg;

  const _IconPill({
    required this.icon,
    required this.color,
    required this.size,
    required this.radius,
    required this.bg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, size: size * 0.5, color: color),
    );
  }
}
