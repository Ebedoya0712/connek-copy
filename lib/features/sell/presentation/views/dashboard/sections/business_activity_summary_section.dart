import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../leads/models/lead_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessActivitySummarySection extends StatelessWidget {
  final List<Lead> leads;
  final List<Map<String, dynamic>> quotes;
  final Map<String, dynamic> t;

  const BusinessActivitySummarySection({
    super.key,
    required this.leads,
    required this.quotes,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final now = DateTime.now();
    final days = List<DateTime>.generate(7, (i) {
      final d = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: 6 - i));
      return d;
    });

    final localeTag = Localizations.localeOf(context).toLanguageTag();
    final labels = days
        .map((d) => DateFormat('EEE', localeTag).format(d))
        .toList();

    final trafficByDay = List<double>.filled(7, 0);
    final paymentsByDay = List<double>.filled(7, 0);
    for (final lead in leads) {
      for (var i = 0; i < days.length; i++) {
        if (_isSameDay(lead.createdAt, days[i])) {
          trafficByDay[i] += 1;
          if (lead.paymentMade) paymentsByDay[i] += 1;
          break;
        }
      }
    }

    final earningsByDayCents = List<double>.filled(7, 0);
    for (final q in quotes) {
      final createdAt = _tryParseQuoteDate(q);
      if (createdAt == null) continue;

      final status = q['status']?.toString();
      final paid = q['paid'] == true;
      final isPaidStatus = paid || status == 'paid' || status == 'completed';
      if (!isPaidStatus) continue;

      final amountCents = _numToDouble(q['amountCents'] ?? q['amount_cents']);
      if (amountCents <= 0) continue;

      for (var i = 0; i < days.length; i++) {
        if (_isSameDay(createdAt, days[i])) {
          earningsByDayCents[i] += amountCents;
          break;
        }
      }
    }

    final earningsByDay = earningsByDayCents.map((c) => c / 100.0).toList();

    final total7dEarnings = earningsByDay.fold<double>(0, (a, b) => a + b);
    final total7dTraffic = trafficByDay
        .fold<double>(0, (a, b) => a + b)
        .toInt();
    final total7dPayments = paymentsByDay
        .fold<double>(0, (a, b) => a + b)
        .toInt();

    // Normalize each series independently so the chart reads well.
    final earningsMax = earningsByDay.fold<double>(0, (m, v) => v > m ? v : m);
    final trafficMax = trafficByDay.fold<double>(0, (m, v) => v > m ? v : m);
    final paymentsMax = paymentsByDay.fold<double>(0, (m, v) => v > m ? v : m);

    List<double> normalize(List<double> values, double max) {
      if (max <= 0) return values.map((_) => 0.0).toList();
      return values.map((v) => (v / max) * 100.0).toList();
    }

    final earningsNorm = normalize(earningsByDay, earningsMax);
    final trafficNorm = normalize(trafficByDay, trafficMax);
    final paymentsNorm = normalize(paymentsByDay, paymentsMax);

    final earningsColor = scheme.primary;
    final trafficColor = scheme.secondary;
    final paymentsColor = scheme.tertiary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: isDark ? 0.18 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t['business_activity_title'] ?? 'Actividad',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t['business_activity_subtitle'] ??
                          'Ganancias • Tráfico • Pagos (últimos 7 días)',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.6),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _StatChip(
                color: earningsColor,
                label: t['business_activity_earnings'] ?? 'Ganancias',
                value: _formatMoney(total7dEarnings),
              ),
              const SizedBox(width: 10),
              _StatChip(
                color: trafficColor,
                label: t['business_activity_traffic'] ?? 'Tráfico',
                value: total7dTraffic.toString(),
              ),
              const SizedBox(width: 10),
              _StatChip(
                color: paymentsColor,
                label: t['business_activity_payments'] ?? 'Pagos',
                value: total7dPayments.toString(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: LineChart(
              _chartData(
                context,
                labels: labels,
                earnings: earningsNorm,
                traffic: trafficNorm,
                payments: paymentsNorm,
                rawEarnings: earningsByDay,
                rawTraffic: trafficByDay,
                rawPayments: paymentsByDay,
                earningsColor: earningsColor,
                trafficColor: trafficColor,
                paymentsColor: paymentsColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  LineChartData _chartData(
    BuildContext context, {
    required List<String> labels,
    required List<double> earnings,
    required List<double> traffic,
    required List<double> payments,
    required List<double> rawEarnings,
    required List<double> rawTraffic,
    required List<double> rawPayments,
    required Color earningsColor,
    required Color trafficColor,
    required Color paymentsColor,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    FlSpot spotAt(List<double> values, int i) =>
        FlSpot(i.toDouble(), values[i]);

    final earningsSpots = List<FlSpot>.generate(
      earnings.length,
      (i) => spotAt(earnings, i),
    );
    final trafficSpots = List<FlSpot>.generate(
      traffic.length,
      (i) => spotAt(traffic, i),
    );
    final paymentsSpots = List<FlSpot>.generate(
      payments.length,
      (i) => spotAt(payments, i),
    );

    return LineChartData(
      minX: 0,
      maxX: 6,
      minY: 0,
      maxY: 100,
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: 25,
        getDrawingHorizontalLine: (value) => FlLine(
          color: isDark ? CkColors.white10 : CkColors.black12,
          strokeWidth: 1,
        ),
      ),
      titlesData: FlTitlesData(
        show: true,
        rightTitles: const AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            interval: 1,
            getTitlesWidget: (value, meta) {
              if (value % 1 != 0) return const SizedBox.shrink();
              final i = value.toInt();
              if (i < 0 || i >= labels.length) return const SizedBox.shrink();

              // Keep it readable on small screens.
              if (labels.length > 6 && i.isOdd && i != labels.length - 1) {
                return const SizedBox.shrink();
              }

              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              );
            },
          ),
        ),
      ),
      borderData: FlBorderData(show: false),
      lineTouchData: LineTouchData(
        handleBuiltInTouches: true,
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (touchedSpot) => CkColors.neutral800,
          getTooltipItems: (touchedSpots) {
            return touchedSpots.map((s) {
              final i = s.x.toInt();
              final isEarnings = s.barIndex == 0;
              final isTraffic = s.barIndex == 1;
              // final isPayments = s.barIndex == 2; // Unused

              final title = isEarnings
                  ? (t['business_activity_earnings'] ?? 'Ganancias')
                  : isTraffic
                  ? (t['business_activity_traffic'] ?? 'Tráfico')
                  : (t['business_activity_payments'] ?? 'Pagos');

              final rawValue = isEarnings
                  ? rawEarnings[i]
                  : isTraffic
                  ? rawTraffic[i]
                  : rawPayments[i];

              final formatted = isEarnings
                  ? _formatMoney(rawValue)
                  : rawValue.toInt().toString();

              final color = isEarnings
                  ? earningsColor
                  : isTraffic
                  ? trafficColor
                  : paymentsColor;

              final dayLabel = (i >= 0 && i < labels.length) ? labels[i] : '';

              return LineTooltipItem(
                '${dayLabel.isNotEmpty ? "$dayLabel\n" : ""}$formatted\n',
                const TextStyle(
                  color: CkColors.neutral0,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
                children: [
                  TextSpan(
                    text: title,
                    style: TextStyle(
                      color: color.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
              );
            }).toList();
          },
        ),
      ),
      lineBarsData: [
        _bar(
          spots: earningsSpots,
          color: earningsColor,
          fillOpacity: isDark ? 0.18 : 0.14,
        ),
        _bar(
          spots: trafficSpots,
          color: trafficColor,
          fillOpacity: isDark ? 0.14 : 0.10,
        ),
        _bar(
          spots: paymentsSpots,
          color: paymentsColor,
          fillOpacity: isDark ? 0.12 : 0.08,
        ),
      ],
    );
  }

  LineChartBarData _bar({
    required List<FlSpot> spots,
    required Color color,
    required double fillOpacity,
  }) {
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      color: color,
      barWidth: 3,
      isStrokeCapRound: true,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(
        show: true,
        color: color.withValues(alpha: fillOpacity),
      ),
    );
  }

  static bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  static DateTime? _tryParseQuoteDate(Map<String, dynamic> quote) {
    final raw =
        quote['created_at'] ??
        quote['createdAt'] ??
        quote['created'] ??
        quote['date'];
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    return DateTime.tryParse(raw.toString());
  }

  static double _numToDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0;
    return 0;
  }

  static String _formatMoney(double value) {
    // Keep it simple (currency symbol only) to avoid relying on currency codes.
    if (value.abs() >= 1000) {
      return '\$${value.toStringAsFixed(0)}';
    }
    return '\$${value.toStringAsFixed(2)}';
  }
}

class _StatChip extends StatelessWidget {
  final Color color;
  final String label;
  final String value;

  const _StatChip({
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.18)),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurface.withValues(alpha: 0.65),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
