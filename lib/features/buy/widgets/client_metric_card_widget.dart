import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ClientMetricCardWidget extends StatelessWidget {
  final String title;
  final String value;
  final String change;
  final IconData icon;
  final bool isCurrency;

  const ClientMetricCardWidget({
    super.key,
    required this.title,
    required this.value,
    required this.change,
    required this.icon,
    this.isCurrency = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? CkColors.neutral1000.withValues(alpha: 0.3)
                : CkColors.neutral1000.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
              ),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: CkColors.info500,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: CkColors.neutral0, size: 16),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: isDark ? CkColors.neutral0 : CkColors.neutral800,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(HugeIcons.strokeRoundedArrowUp01, color: CkColors.success500, size: 16),
              Text(
                change,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10,
                  color: CkColors.success500,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Flexible(
                child: Text(
                  ' desde el mes pasado',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    color: CkColors.neutral500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
