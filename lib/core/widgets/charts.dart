import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utils/fmt.dart';

/// A tiny trend line for list rows. No axes, no labels: shape only.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.highlight = false,
    this.width = 64,
    this.height = 26,
  });

  final List<double> values;
  final bool highlight;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: width,
      height: height,
      child: values.length < 2
          ? null
          : CustomPaint(
              painter: _SparkPainter(values, highlight ? c.accent : c.inkFaint),
            ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.color);

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = values.reduce(math.min);
    final hi = values.reduce(math.max);
    final span = hi - lo == 0 ? 1 : hi - lo;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - 2 - (size.height - 4) * (values[i] - lo) / span;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final last = Offset(
      size.width,
      size.height - 2 - (size.height - 4) * (values.last - lo) / span,
    );
    canvas.drawCircle(last, 2.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.values != values || old.color != color;
}

/// A dated line chart: one point per session or weigh-in.
class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.points,
    required this.format,
    this.height = 200,
  });

  final List<({DateTime date, double value})> points;
  final String Function(double) format;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (points.length < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'Two sessions draw the first line.',
            style: TextStyle(color: c.inkMuted, fontSize: 14),
          ),
        ),
      );
    }
    final origin = points.first.date;
    double x(DateTime d) => d.difference(origin).inHours / 24;
    final spots = [for (final p in points) FlSpot(x(p.date), p.value)];
    final lo = points.map((p) => p.value).reduce(math.min);
    final hi = points.map((p) => p.value).reduce(math.max);
    final pad = math.max((hi - lo) * 0.15, hi * 0.02);
    final maxX = spots.last.x;

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minY: lo - pad,
          maxY: hi + pad,
          minX: 0,
          maxX: maxX,
          clipData: const FlClipData.all(),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: _niceStep(hi - lo + 2 * pad),
            getDrawingHorizontalLine: (_) =>
                FlLine(color: c.line, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                interval: _niceStep(hi - lo + 2 * pad),
                getTitlesWidget: (v, meta) {
                  if (v == meta.min || v == meta.max) return const SizedBox.shrink();
                  return Text(
                    format(v),
                    style: TextStyle(fontSize: 11, color: c.inkFaint),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: math.max(1, maxX / 3),
                getTitlesWidget: (v, meta) {
                  // The edge labels would be clipped; the interval ones
                  // are enough to read the time span.
                  if (v == meta.max || v == meta.min) {
                    return const SizedBox.shrink();
                  }
                  final d = origin.add(Duration(hours: (v * 24).round()));
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      Fmt.shortDate(d),
                      style: TextStyle(fontSize: 11, color: c.inkFaint),
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => c.ink,
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${format(s.y)}\n',
                    TextStyle(color: c.page, fontWeight: FontWeight.w600),
                    children: [
                      TextSpan(
                        text: Fmt.shortDate(
                          origin.add(Duration(hours: (s.x * 24).round())),
                        ),
                        style: TextStyle(
                          color: c.page.withValues(alpha: 0.7),
                          fontWeight: FontWeight.w400,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            getTouchedSpotIndicator: (_, indexes) => [
              for (final _ in indexes)
                TouchedSpotIndicatorData(
                  FlLine(color: c.inkFaint, strokeWidth: 1),
                  FlDotData(
                    getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                      radius: 4.5,
                      color: c.accent,
                      strokeWidth: 2,
                      strokeColor: c.surface,
                    ),
                  ),
                ),
            ],
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              color: c.accent,
              barWidth: 2.4,
              isCurved: true,
              curveSmoothness: 0.2,
              preventCurveOverShooting: true,
              dotData: FlDotData(
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 2.4,
                  color: c.accent,
                  strokeWidth: 0,
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    c.accent.withValues(alpha: 0.16),
                    c.accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ],
        ),
        duration: const Duration(milliseconds: 450),
      ),
    );
  }

  static double _niceStep(double range) {
    if (range <= 0) return 1;
    final raw = range / 3;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final n = raw / mag;
    final nice = n < 1.5 ? 1 : n < 3.5 ? 2.5 : n < 7.5 ? 5 : 10;
    return nice * mag;
  }
}

/// Weekly tonnage columns. The current week is the accent.
class WeeklyBars extends StatelessWidget {
  const WeeklyBars({super.key, required this.weeks, this.height = 120});

  final List<({DateTime week, double volume})> weeks;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hi = weeks.map((w) => w.volume).fold<double>(0, math.max);
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, w) in weeks.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: hi == 0 ? 0 : w.volume / hi),
                    duration: Duration(milliseconds: 500 + i * 40),
                    curve: const Cubic(0.05, 0.7, 0.1, 1.0),
                    builder: (context, t, _) => Container(
                      height: math.max(3, (height - 22) * t),
                      decoration: BoxDecoration(
                        color: i == weeks.length - 1 ? c.accent : c.inkFaint.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    i == weeks.length - 1 ? 'Now' : '${w.week.day}/${w.week.month}',
                    style: TextStyle(fontSize: 10.5, color: c.inkFaint),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
