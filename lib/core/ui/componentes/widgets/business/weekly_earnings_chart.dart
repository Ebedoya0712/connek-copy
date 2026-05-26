import 'package:flutter/material.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// # WeeklyEarningsChart
///
/// Bar chart vertical para earnings semanales (Lun → Dom). Cada barra
/// tiene un gradient azul vertical (top más claro, bottom más fuerte)
/// y un radio rounded en el tope. Eje Y con grid lines discreto.
///
/// Sin dependencias externas — pintado con `CustomPainter` para
/// performance y máxima customización.
///
/// ## Uso
///
/// ```dart
/// WeeklyEarningsChart(
///   values: [120, 200, 90, 60, 150, 80, 110],
///   yAxisMax: 200,
///   yAxisStops: [0, 50, 100, 150, 200],
///   labels: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
///   height: 220,
/// );
/// ```
class WeeklyEarningsChart extends StatelessWidget {
  /// Valores de cada barra (mismo length que `labels`).
  final List<double> values;

  /// Valor máximo del eje Y. Si null, se usa el max de `values`
  /// redondeado al múltiplo de 50 más cercano.
  final double? yAxisMax;

  /// Stops del eje Y para las líneas de la grilla.
  final List<double> yAxisStops;

  final List<String> labels;

  /// Altura total del chart (incluye labels). Default 220.
  final double height;

  /// Colores del gradient de cada barra (top → bottom).
  final List<Color> barGradient;

  const WeeklyEarningsChart({
    super.key,
    required this.values,
    required this.labels,
    this.yAxisMax,
    this.yAxisStops = const [0, 50, 100, 150, 200],
    this.height = 220,
    this.barGradient = const [
      CkColors.info200,
      CkColors.info500,
    ],
  }) : assert(values.length == labels.length);

  @override
  Widget build(BuildContext context) {
    final maxValue = yAxisMax ??
        (values.isEmpty
            ? 200.0
            : (values.reduce((a, b) => a > b ? a : b) / 50).ceil() * 50.0);
    // Colores theme-aware: ejes/grilla y labels usan muted; las barras
    // mantienen el gradient azul (legible en ambos modos).
    final gridColor = AppColors.outline(context).withValues(alpha: 0.6);
    final axisLabelColor = AppColors.muted(context);

    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Eje Y con stops
          _YAxis(stops: yAxisStops, labelColor: axisLabelColor),
          const SizedBox(width: 8),
          // Bars
          Expanded(
            child: CustomPaint(
              painter: _ChartPainter(
                values: values,
                labels: labels,
                maxValue: maxValue,
                yAxisStops: yAxisStops,
                barGradient: barGradient,
                gridColor: gridColor,
                labelColor: axisLabelColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _YAxis extends StatelessWidget {
  final List<double> stops;
  final Color labelColor;
  const _YAxis({required this.stops, required this.labelColor});

  @override
  Widget build(BuildContext context) {
    // Reverse para que el mayor quede arriba.
    final sortedDesc = [...stops]..sort((a, b) => b.compareTo(a));
    return SizedBox(
      width: 28,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final s in sortedDesc)
            Text(
              s.toInt().toString(),
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: labelColor,
                fontSize: 10,
                fontWeight: FontWeight.w500,
              ),
            ),
          // Reserve para el label-bottom
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final double maxValue;
  final List<double> yAxisStops;
  final List<Color> barGradient;
  final Color gridColor;
  final Color labelColor;

  _ChartPainter({
    required this.values,
    required this.labels,
    required this.maxValue,
    required this.yAxisStops,
    required this.barGradient,
    required this.gridColor,
    required this.labelColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const labelHeight = 18.0;
    final chartHeight = size.height - labelHeight;
    final chartWidth = size.width;

    // Guard: si `maxValue` es 0/negativo, `stop / maxValue` → NaN/Infinity
    // y `drawLine` revienta con "Offset contained a NaN value".
    // Usamos un piso seguro para que el chart se vea vacío pero NO crashee.
    final safeMax = maxValue > 0 ? maxValue : 1.0;

    // Grid lines horizontales
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final stop in yAxisStops) {
      final ratio = (stop / safeMax).clamp(0.0, 1.0);
      final y = chartHeight - ratio * chartHeight;
      if (y.isNaN || y.isInfinite) continue;
      canvas.drawLine(Offset(0, y), Offset(chartWidth, y), gridPaint);
    }

    if (values.isEmpty) return;

    // Bars
    final barWidth = chartWidth / values.length * 0.55;
    final slotWidth = chartWidth / values.length;
    for (var i = 0; i < values.length; i++) {
      final v = values[i].clamp(0.0, safeMax);
      final barHeight = (v / safeMax) * chartHeight;
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final top = chartHeight - barHeight;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, top, barWidth, barHeight),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      final paint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: barGradient,
        ).createShader(rect.outerRect);
      canvas.drawRRect(rect, paint);
    }

    // Labels (Mon, Tue, ...)
    for (var i = 0; i < labels.length; i++) {
      final textPainter = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: labelColor,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = i * slotWidth + (slotWidth - textPainter.width) / 2;
      textPainter.paint(canvas, Offset(x, chartHeight + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.values != values ||
      old.labels != labels ||
      old.maxValue != maxValue ||
      old.barGradient != barGradient ||
      old.gridColor != gridColor ||
      old.labelColor != labelColor;
}
