import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/network/api_client.dart';
import 'package:connek_frontend/features/sell/services/business_analytics_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Provider que carga `FinancialStats` para un business.
/// Si hay error o no hay datos, devuelve stats vacíos (la UI muestra línea neutra).
final businessFinancialStatsProvider = FutureProvider.autoDispose
    .family<FinancialStats, int>((ref, businessId) async {
  final api = ref.read(apiClientProvider);
  final svc = BusinessAnalyticsService(api);
  try {
    return await svc.getFinancialStats(businessId, 'month');
  } catch (_) {
    return FinancialStats(
      incomeSpots: const [],
      expenseSpots: const [],
      stats: StatsSummary(
        totalIncome: 0,
        totalExpense: 0,
        profit: 0,
        margin: 0,
      ),
      labels: const [],
      incomeByCategory: const {},
    );
  }
});

/// Mini-chart financiero para el Business Dashboard.
/// - Carga sus propios datos
/// - Muestra línea neutra horizontal si no hay data (nunca vacío)
/// - Compacto: aspect ratio 2.2 para que ocupe poco vertical
class BusinessDashboardFinancialChart extends ConsumerWidget {
  final int businessId;
  const BusinessDashboardFinancialChart({super.key, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statsAsync = ref.watch(businessFinancialStatsProvider(businessId));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 4,
                height: 14,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF23b6e6), CkColors.success500],
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Ingresos vs Gastos',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
              const Spacer(),
              Text(
                'Mes actual',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: isDark
                      ? CkColors.neutral0.withValues(alpha: 0.4)
                      : CkColors.neutral1000.withValues(alpha: 0.4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Chart (2.2 aspect ratio) + legend
          statsAsync.when(
            loading: () => const SizedBox(
              height: 120,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => _buildChart(isDark, const [], const [], const []),
            data: (stats) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _Legend(
                      color: CkColors.success500,
                      label: 'Ingresos',
                      value: stats.stats.totalIncome,
                      isDark: isDark,
                    ),
                    const SizedBox(width: 16),
                    _Legend(
                      color: CkColors.error400,
                      label: 'Gastos',
                      value: stats.stats.totalExpense,
                      isDark: isDark,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildChart(
                  isDark,
                  stats.incomeSpots,
                  stats.expenseSpots,
                  stats.labels,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChart(
    bool isDark,
    List<GraphSpot> income,
    List<GraphSpot> expense,
    List<String> labels,
  ) {
    final hasAnyData = income.isNotEmpty || expense.isNotEmpty;

    // Synthesize neutral flat line spots if no data so we always show something
    List<FlSpot> incomeSpots;
    List<FlSpot> expenseSpots;
    double maxY;
    double maxX;

    if (!hasAnyData) {
      // Neutral baseline — 7 flat points at y=0
      incomeSpots = List.generate(7, (i) => FlSpot(i.toDouble(), 0));
      expenseSpots = List.generate(7, (i) => FlSpot(i.toDouble(), 0));
      maxY = 10;
      maxX = 6;
    } else {
      incomeSpots = income.map((e) => FlSpot(e.x, e.y)).toList();
      expenseSpots = expense.map((e) => FlSpot(e.x, e.y)).toList();
      maxY = 0;
      for (final s in [...incomeSpots, ...expenseSpots]) {
        if (s.y > maxY) maxY = s.y;
      }
      maxY = (maxY * 1.2).ceilToDouble();
      if (maxY == 0) maxY = 10;
      maxX = (labels.length - 1).toDouble();
      if (maxX <= 0) maxX = 6;
    }

    return AspectRatio(
      aspectRatio: 2.2,
      child: LineChart(
        LineChartData(
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: maxY / 4,
            getDrawingHorizontalLine: (_) => FlLine(
              color: isDark ? CkColors.white10 : CkColors.black12,
              strokeWidth: 1,
            ),
          ),
          titlesData: const FlTitlesData(show: false),
          borderData: FlBorderData(show: false),
          minX: 0,
          maxX: maxX,
          minY: 0,
          maxY: maxY,
          lineBarsData: [
            LineChartBarData(
              spots: incomeSpots,
              isCurved: true,
              color: hasAnyData
                  ? CkColors.success500
                  : (isDark ? CkColors.white24 : CkColors.black26),
              barWidth: hasAnyData ? 3 : 2,
              isStrokeCapRound: true,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: hasAnyData,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x3302d39a),
                    Color(0x0002d39a),
                  ],
                ),
              ),
            ),
            LineChartBarData(
              spots: expenseSpots,
              isCurved: true,
              color: hasAnyData
                  ? CkColors.error400
                  : (isDark ? CkColors.white24 : CkColors.black26),
              barWidth: hasAnyData ? 3 : 2,
              isStrokeCapRound: true,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: hasAnyData,
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x33FF5252),
                    Color(0x00FF5252),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  final double value;
  final bool isDark;

  const _Legend({
    required this.color,
    required this.label,
    required this.value,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.7)
                : CkColors.neutral1000.withValues(alpha: 0.65),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '\$${value.toStringAsFixed(0)}',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
      ],
    );
  }
}
