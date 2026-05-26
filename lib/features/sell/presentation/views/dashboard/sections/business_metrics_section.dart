import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessMetricsSection extends StatelessWidget {
  final int totalRequests;
  final double monthEarnings;
  final Map<String, dynamic> t;

  const BusinessMetricsSection({
    super.key,
    required this.totalRequests,
    required this.monthEarnings,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth > 600;

        if (isDesktop) {
          return Row(
            children: [
              Expanded(
                child: _MetricCard(
                  label: t['total_requests'] ?? 'TOTAL REQUESTS',
                  value: '$totalRequests',
                  percentage: '+12%',
                  icon: HugeIcons.strokeRoundedUserAdd01,
                  iconColor: CkColors.primary500,
                  sinceText: t['since_last_month'] ?? 'since last month',
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _MetricCard(
                  label: t['earnings'] ?? 'EARNINGS',
                  value: '\$$monthEarnings',
                  percentage: '+12%',
                  icon: HugeIcons.strokeRoundedFlash,
                  iconColor: CkColors.warning500,
                  sinceText: t['since_last_month'] ?? 'since last month',
                ),
              ),
            ],
          );
        }

        return Column(
          children: [
            _MetricCard(
              label: t['total_requests'] ?? 'TOTAL REQUESTS',
              value: '$totalRequests',
              percentage: '+12%',
              icon: HugeIcons.strokeRoundedUserAdd01,
              iconColor: CkColors.primary500,
              sinceText: t['since_last_month'] ?? 'since last month',
            ),
            const SizedBox(height: 12),
            _MetricCard(
              label: t['earnings'] ?? 'EARNINGS',
              value: '\$$monthEarnings',
              percentage: '+12%',
              icon: HugeIcons.strokeRoundedFlash,
              iconColor: CkColors.warning500,
              sinceText: t['since_last_month'] ?? 'since last month',
            ),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String percentage;
  final IconData icon;
  final Color iconColor;
  final String sinceText;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.percentage,
    required this.icon,
    required this.iconColor,
    required this.sinceText,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = ShadTheme.of(context);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.07)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: isDark ? 0.25 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.45)
                        : CkColors.neutral1000.withValues(alpha: 0.4),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: iconColor.withValues(alpha: 0.22),
                  ),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            value,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 34,
              fontWeight: FontWeight.bold,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              height: 1.0,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: CkColors.success500.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: CkColors.success500.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      HugeIcons.strokeRoundedChartIncrease,
                      size: 12,
                      color: CkColors.success500,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      percentage,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.success500,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  sinceText,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.4)
                        : CkColors.neutral1000.withValues(alpha: 0.4),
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
