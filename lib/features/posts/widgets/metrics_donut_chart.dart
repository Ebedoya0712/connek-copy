import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Donut chart compacto con leyenda lateral.
/// Reutilizable en Social y en Business dashboard.
///
/// Ejemplo:
/// ```dart
/// MetricsDonutChart(
///   title: 'Rendimiento',
///   segments: [
///     DonutSegment(label: 'Likes', value: 340, color: CkColors.error500),
///     DonutSegment(label: 'Comentarios', value: 45, color: CkColors.info500),
///     DonutSegment(label: 'Shares', value: 12, color: CkColors.success500),
///   ],
/// )
/// ```
class MetricsDonutChart extends StatefulWidget {
  final String title;
  final String? subtitle;
  final List<DonutSegment> segments;
  final String centerLabel;

  const MetricsDonutChart({
    super.key,
    required this.title,
    this.subtitle,
    required this.segments,
    this.centerLabel = 'Total',
  });

  @override
  State<MetricsDonutChart> createState() => _MetricsDonutChartState();
}

class _MetricsDonutChartState extends State<MetricsDonutChart> {
  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final total = widget.segments.fold<double>(0, (s, e) => s + e.value);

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
          // Title
          Row(
            children: [
              Container(
                width: 4,
                height: 14,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [CkColors.primary500, CkColors.primary700],
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                widget.title,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
              if (widget.subtitle != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.subtitle!,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.4)
                          : CkColors.neutral1000.withValues(alpha: 0.4),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          // Chart + legend — siempre renderizamos el donut; si no hay data
          // mostramos un anillo neutro gris con el total 0
          SizedBox(
              height: 130,
              child: Row(
                children: [
                  // Donut
                  Expanded(
                    flex: 4,
                    child: PieChart(
                      PieChartData(
                        pieTouchData: PieTouchData(
                          touchCallback: (event, response) {
                            setState(() {
                              if (!event.isInterestedForInteractions ||
                                  response == null ||
                                  response.touchedSection == null) {
                                _touchedIndex = -1;
                                return;
                              }
                              _touchedIndex = response
                                  .touchedSection!.touchedSectionIndex;
                            });
                          },
                        ),
                        borderData: FlBorderData(show: false),
                        sectionsSpace: 2,
                        centerSpaceRadius: 40,
                        sections: _buildSections(total),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Legend
                  Expanded(
                    flex: 5,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          total.toInt().toString(),
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                            height: 1.0,
                          ),
                        ),
                        Text(
                          widget.centerLabel,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? CkColors.neutral0.withValues(alpha: 0.45)
                                : CkColors.black45,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...widget.segments.map((seg) {
                          final pct = total == 0 ? 0 : (seg.value / total * 100);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: seg.color,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    seg.label,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? CkColors.neutral0.withValues(alpha: 0.75)
                                          : CkColors.neutral1000.withValues(alpha: 0.7),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${pct.toStringAsFixed(0)}%',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? CkColors.neutral0.withValues(alpha: 0.9)
                                        : CkColors.neutral1000.withValues(alpha: 0.85),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<PieChartSectionData> _buildSections(double total) {
    // Si total es 0, mostramos un anillo neutro completo (gris)
    if (total <= 0) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return [
        PieChartSectionData(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.08),
          value: 1,
          title: '',
          radius: 26,
          borderSide: BorderSide.none,
        ),
      ];
    }

    return List.generate(widget.segments.length, (i) {
      final seg = widget.segments[i];
      final isTouched = i == _touchedIndex;
      final radius = isTouched ? 32.0 : 26.0;
      return PieChartSectionData(
        color: seg.color,
        value: seg.value,
        title: '',
        radius: radius,
        borderSide: isTouched
            ? BorderSide(color: seg.color.withValues(alpha: 0.6), width: 2)
            : BorderSide.none,
      );
    });
  }
}

class DonutSegment {
  final String label;
  final double value;
  final Color color;

  const DonutSegment({
    required this.label,
    required this.value,
    required this.color,
  });
}
