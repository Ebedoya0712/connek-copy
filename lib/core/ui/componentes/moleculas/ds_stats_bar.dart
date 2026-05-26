import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';

/// # DsStatsBar
///
/// Fila horizontal de stats con separadores verticales entre cada item.
/// Reemplaza el patron `2.000+ | 50+ | 4.9 ★` que aparece en homes y
/// landing-style pages.
///
/// Cada `DsStatItem` es: valor grande (16 w600) sobre label pequeño
/// (12 w400 muted). El divisor es una linea fina vertical. Colores
/// son **theme-aware por default** — pasa `valueColor`/`labelColor`/
/// `dividerColor` para overridear.
///
/// ## Uso
///
/// ```dart
/// DsStatsBar(
///   items: [
///     DsStatItem(value: '2.000+', label: 'Business'),
///     DsStatItem(value: '50+', label: 'Categories'),
///     DsStatItem(value: '4.9 ⭐', label: 'Rating'),
///   ],
/// );
/// ```
class DsStatsBar extends StatelessWidget {
  final List<DsStatItem> items;

  /// Color del valor grande. Si null usa `AppColors.primary(context)`.
  final Color? valueColor;

  /// Color del label pequeño. Si null usa `AppColors.muted(context)`.
  final Color? labelColor;

  /// Color del divisor vertical entre items. Si null usa
  /// `AppColors.outline(context)`.
  final Color? dividerColor;

  /// Padding vertical externo. Default 16.
  final double verticalPadding;

  const DsStatsBar({
    super.key,
    required this.items,
    this.valueColor,
    this.labelColor,
    this.dividerColor,
    this.verticalPadding = 16,
  });

  @override
  Widget build(BuildContext context) {
    final vc = valueColor ?? AppColors.primary(context);
    final lc = labelColor ?? AppColors.muted(context);
    final dc = dividerColor ?? AppColors.outline(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: verticalPadding),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 32,
                color: dc,
                margin: const EdgeInsets.symmetric(horizontal: 20),
              ),
            _Stat(
              value: items[i].value,
              label: items[i].label,
              valueColor: vc,
              labelColor: lc,
            ),
          ],
        ],
      ),
    );
  }
}

class DsStatItem {
  final String value;
  final String label;
  const DsStatItem({required this.value, required this.label});
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  final Color valueColor;
  final Color labelColor;

  const _Stat({
    required this.value,
    required this.label,
    required this.valueColor,
    required this.labelColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          value,
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: valueColor,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: labelColor,
            fontSize: 12,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}
