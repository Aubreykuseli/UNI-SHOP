import 'package:flutter/material.dart';

import '../utils/formatters.dart';
import '../theme/tokens.dart';

class ChartSeries {
  const ChartSeries(this.label, this.values, this.color);
  final String label;
  final List<num> values;
  final Color color;
}

/// Flat line chart for daily series. Draws grid lines, one line per series and
/// first and last day labels. No shadows or fills.
class LineChart extends StatelessWidget {
  const LineChart({super.key, required this.series, required this.labels, this.height = 180});

  final List<ChartSeries> series;
  final List<String> labels;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final semantic = series.map((s) => '${s.label} total ${s.values.fold<num>(0, (a, b) => a + b)}').join(', ');
    return Semantics(
      label: 'Line chart. $semantic',
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _LinePainter(series, labels, p.border, p.muted, context.text.bodySmall!),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.series, this.labels, this.grid, this.label, this.style);

  final List<ChartSeries> series;
  final List<String> labels;
  final Color grid;
  final Color label;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    const bottom = 22.0, left = 28.0;
    final w = size.width - left, h = size.height - bottom;
    final n = series.isEmpty ? 0 : series.first.values.length;
    var maxV = 1.0;
    for (final s in series) {
      for (final v in s.values) {
        if (v > maxV) maxV = v.toDouble();
      }
    }
    maxV = maxV <= 4 ? 4 : (maxV / 4).ceil() * 4.0;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = h - h * i / 4;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), gridPaint);
      _text(canvas, formatCount(maxV * i / 4), Offset(0, y - 7), label);
    }
    if (n == 0) return;
    double x(int i) => left + (n == 1 ? w / 2 : w * i / (n - 1));
    double y(num v) => h - h * (v / maxV);

    for (final s in series) {
      final path = Path();
      for (var i = 0; i < s.values.length; i++) {
        i == 0 ? path.moveTo(x(i), y(s.values[i])) : path.lineTo(x(i), y(s.values[i]));
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = s.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      if (n <= 31) {
        for (var i = 0; i < s.values.length; i++) {
          canvas.drawCircle(Offset(x(i), y(s.values[i])), 2.5, Paint()..color = s.color);
        }
      }
    }
    if (labels.isNotEmpty) {
      _text(canvas, labels.first, Offset(left, h + 6), label);
      _text(canvas, labels.last, Offset(size.width - 40, h + 6), label);
    }
  }

  void _text(Canvas c, String t, Offset o, Color color) {
    final tp = TextPainter(text: TextSpan(text: t, style: style.copyWith(color: color, fontSize: AppType.micro)), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, o);
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) => old.series != series || old.grid != grid;
}

/// Horizontal funnel: each stage is a bar sized against the first stage.
class FunnelChart extends StatelessWidget {
  const FunnelChart({super.key, required this.stages});

  final List<(String, int)> stages;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final top = stages.isEmpty ? 1 : (stages.first.$2 == 0 ? 1 : stages.first.$2);
    return Column(
      children: [
        for (var i = 0; i < stages.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Semantics(
              label: '${stages[i].$1}: ${stages[i].$2}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(stages[i].$1, style: context.text.labelMedium)),
                      Text(
                        i == 0 || stages[0].$2 == 0 ? formatCount(stages[i].$2) : '${formatCount(stages[i].$2)}  (${(stages[i].$2 * 100 / stages[0].$2).round()}%)',
                        style: context.text.labelMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xs + 2),
                  LayoutBuilder(
                    builder: (_, c) => Stack(children: [
                      Container(height: 10, width: c.maxWidth, decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(5))),
                      Container(
                        height: 10,
                        width: (c.maxWidth * (stages[i].$2 / top)).clamp(stages[i].$2 > 0 ? 6.0 : 0.0, c.maxWidth),
                        decoration: BoxDecoration(color: i == 0 ? p.primary : p.accent, borderRadius: BorderRadius.circular(5)),
                      ),
                    ]),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
