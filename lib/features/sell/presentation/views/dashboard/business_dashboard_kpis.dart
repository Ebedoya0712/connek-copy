import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fl_chart/fl_chart.dart';
import '../../../services/business_analytics_service.dart';
import 'sections/greg_suggestions_section.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

final kpiSummaryProvider = FutureProvider.family<KpiSummary, int>((
  ref,
  businessId,
) async {
  final service = ref.watch(businessAnalyticsServiceProvider);
  return service.getKpiSummary(businessId);
});

class BusinessDashboardKpis extends ConsumerWidget {
  final int businessId;

  const BusinessDashboardKpis({super.key, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kpiAsync = ref.watch(kpiSummaryProvider(businessId));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return kpiAsync.when(
      data: (kpi) => _buildKpiView(context, kpi, isDark),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) => Center(child: Text('Error: $err')),
    );
  }

  Widget _buildKpiView(BuildContext context, KpiSummary kpi, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GregSuggestionsSection(businessId: businessId),
          _buildScoreHeader(context, kpi, isDark),
          const SizedBox(height: 32),
          Text(
            'Componentes de Eficiencia',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
          const SizedBox(height: 16),
          _buildComponentsGrid(kpi, isDark),
          const SizedBox(height: 32),
          Text(
            'Tráfico vs Pagos',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
          const SizedBox(height: 16),
          _buildTrafficChart(kpi, isDark),
        ],
      ),
    );
  }

  Widget _buildScoreHeader(BuildContext context, KpiSummary kpi, bool isDark) {
    final scoreColor = _getScoreColor(kpi.score);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 100,
                height: 100,
                child: CircularProgressIndicator(
                  value: kpi.score / 100,
                  strokeWidth: 10,
                  backgroundColor: isDark
                      ? CkColors.white10
                      : CkColors.neutral1000.withValues(alpha: 0.05),
                  color: scoreColor,
                ),
              ),
              Text(
                '${kpi.score.round()}',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
            ],
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Efficiency Score',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _getScoreDescription(kpi.score),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    color: isDark ? CkColors.white70 : CkColors.black54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComponentsGrid(KpiSummary kpi, bool isDark) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.5,
      children: [
        _buildComponentCard(
          'Rating',
          kpi.components['rating'],
          HugeIcons.strokeRoundedStar,
          CkColors.warning500,
          isDark,
        ),
        _buildComponentCard(
          'Respuesta',
          kpi.components['response'],
          HugeIcons.strokeRoundedMessage01,
          CkColors.info500,
          isDark,
        ),
        _buildComponentCard(
          'Llegada',
          kpi.components['arrival'],
          HugeIcons.strokeRoundedTimer01,
          CkColors.success500,
          isDark,
        ),
        _buildComponentCard(
          'Resolución',
          kpi.components['resolution'],
          HugeIcons.strokeRoundedCheckmarkCircle01,
          CkColors.secondary500,
          isDark,
        ),
      ],
    );
  }

  Widget _buildComponentCard(
    String label,
    double? value,
    IconData icon,
    Color color,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 12,
                  color: isDark ? CkColors.white70 : CkColors.black54,
                ),
              ),
            ],
          ),
          const Spacer(),
          Text(
            value != null ? '${value.round()}%' : 'N/A',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrafficChart(KpiSummary kpi, bool isDark) {
    return Container(
      height: 250,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.1),
        ),
      ),
      child: LineChart(
        LineChartData(
          gridData: const FlGridData(show: false),
          titlesData: const FlTitlesData(show: false),
          borderData: FlBorderData(show: false),
          lineBarsData: [
            LineChartBarData(
              spots: List.generate(kpi.seriesTraffic.length, (i) {
                return FlSpot(i.toDouble(), kpi.seriesTraffic[i].toDouble());
              }),
              isCurved: true,
              color: CkColors.info500,
              barWidth: 3,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                color: CkColors.info500.withValues(alpha: 0.1),
              ),
            ),
            LineChartBarData(
              spots: List.generate(kpi.seriesPayments.length, (i) {
                return FlSpot(i.toDouble(), kpi.seriesPayments[i].toDouble());
              }),
              isCurved: true,
              color: CkColors.success500,
              barWidth: 3,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                color: CkColors.success500.withValues(alpha: 0.1),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getScoreColor(double score) {
    if (score >= 80) return CkColors.success500;
    if (score >= 50) return CkColors.warning500;
    return CkColors.error500;
  }

  String _getScoreDescription(double score) {
    if (score >= 90) return 'Excelente rendimiento operativo.';
    if (score >= 80) return 'Buen rendimiento, sigue así.';
    if (score >= 60) return 'Rendimiento aceptable con margen de mejora.';
    return 'Necesitas optimizar tus tiempos de respuesta.';
  }
}
