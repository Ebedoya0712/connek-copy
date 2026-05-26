import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # EarningsSummaryCard
///
/// Card de resumen de ganancias del business. Muestra:
///
/// - Label discreto arriba ("Total Earnings (Feb)").
/// - Monto grande formateado ($2,850.00).
/// - Badge verde a la derecha con porcentaje de cambio y flecha
///   (▲ +12.5% en verde, ▼ -12.5% en rojo).
///
/// Se usa típicamente en el top del overview business / dashboards
/// de earnings.
///
/// ## Uso
///
/// ```dart
/// EarningsSummaryCard(
///   label: 'Total Earnings (Feb)',
///   amount: 2850.00,
///   changePercent: 12.5,
/// );
/// ```
class EarningsSummaryCard extends StatelessWidget {
  final String label;

  /// Monto a mostrar. Se formatea con `\$NumberFormat.currency`.
  final double amount;

  /// Cambio porcentual vs período anterior. Positivo = verde con
  /// flecha arriba, negativo = rojo con flecha abajo, null = sin badge.
  final double? changePercent;

  /// Currency symbol. Default "\$".
  final String currencySymbol;

  /// Padding interior del card.
  final EdgeInsetsGeometry padding;

  const EarningsSummaryCard({
    super.key,
    required this.label,
    required this.amount,
    this.changePercent,
    this.currencySymbol = '\$',
    this.padding = const EdgeInsets.fromLTRB(0, 0, 0, 16),
  });

  @override
  Widget build(BuildContext context) {
    final formatted = NumberFormat.currency(
      symbol: currencySymbol,
      decimalDigits: 2,
    ).format(amount);

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: AppColors.muted(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  formatted,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: AppColors.primary(context),
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
          ),
          if (changePercent != null)
            _ChangeBadge(percent: changePercent!),
        ],
      ),
    );
  }
}

class _ChangeBadge extends StatelessWidget {
  final double percent;
  const _ChangeBadge({required this.percent});

  @override
  Widget build(BuildContext context) {
    final isUp = percent >= 0;
    final color = isUp ? CkColors.success500 : CkColors.error500;
    final bgColor = color.withValues(alpha: 0.12);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isUp
                ? HugeIcons.strokeRoundedArrowUp01
                : HugeIcons.strokeRoundedArrowDown01,
            color: color,
            size: 14,
          ),
          const SizedBox(width: 4),
          Text(
            '${isUp ? '+' : ''}${percent.toStringAsFixed(1)}%',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
