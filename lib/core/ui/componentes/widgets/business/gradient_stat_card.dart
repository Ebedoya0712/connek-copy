import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # GradientStatCard
///
/// Card de stat con icon en cuadradito-gradient + número grande +
/// label. Pensado para grids 2x2 de KPIs (Connektores, Bookings,
/// Leads, Clients) en dashboards business.
///
/// El icon vive en un container 44×44 con un gradient lineal vertical
/// (color base → color sombra). Cada KPI usa su par de colores propio:
/// yellow para clients, blue para bookings, pink/magenta para
/// connektores, green para leads, etc.
///
/// ## Uso
///
/// ```dart
/// GridView.count(
///   crossAxisCount: 2,
///   crossAxisSpacing: 12,
///   mainAxisSpacing: 12,
///   children: [
///     GradientStatCard(
///       icon: HugeIcons.strokeRoundedUserGroup,
///       value: '234',
///       label: 'Clients',
///       gradient: [CkColors.warning300, CkColors.warning500],
///     ),
///     GradientStatCard(
///       icon: HugeIcons.strokeRoundedCalendar03,
///       value: '129',
///       label: 'Bookings',
///       gradient: [CkColors.info500, CkColors.primary700],
///     ),
///     ...
///   ],
/// );
/// ```
class GradientStatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final List<Color> gradient;
  final VoidCallback? onTap;

  /// Color del background del card. Si null, usa
  /// `AppColors.surface(context)` (light: white, dark: neutral-800).
  final Color? backgroundColor;

  /// Border radius del card. Default 18.
  final double borderRadius;

  const GradientStatCard({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    required this.gradient,
    this.onTap,
    this.backgroundColor,
    this.borderRadius = 18,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = backgroundColor ??
        (isDark
            ? CkColors.neutral0.withValues(alpha: 0.04)
            : CkColors.neutral50);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(
            color: AppColors.outline(context).withValues(alpha: isDark ? 0.4 : 0.5),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: gradient,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: CkColors.neutral0, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    value,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: AppColors.primary(context),
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: AppColors.muted(context),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
