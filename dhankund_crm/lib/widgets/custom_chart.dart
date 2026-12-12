import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Computes a clean Y-axis ceiling so small counts (e.g. 2, 8, 25) and large
/// counts both scale accurately without flattening near 0.
double computeChartCeiling(List<double> data) {
  if (data.isEmpty) return 4.0;
  final maxVal = data.reduce((a, b) => a > b ? a : b);
  if (maxVal <= 0) return 4.0;
  if (maxVal <= 4) return 4.0;
  if (maxVal <= 8) return 8.0;
  if (maxVal <= 12) return 12.0;
  if (maxVal <= 20) return 20.0;
  if (maxVal <= 40) return 40.0;
  if (maxVal <= 100) return ((maxVal / 20).ceil() * 20).toDouble();
  if (maxVal <= 1000) return ((maxVal / 100).ceil() * 100).toDouble();
  return ((maxVal / 500).ceil() * 500).toDouble();
}

class CustomChart extends StatelessWidget {
  final List<double> data;
  final List<String> labels;
  final String title;

  const CustomChart({
    super.key,
    required this.data,
    required this.labels,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 14.0),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return CustomPaint(
                size: Size(constraints.maxWidth, constraints.maxHeight),
                painter: _ChartPainter(data: data, labels: labels),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ChartPainter extends CustomPainter {
  final List<double> data;
  final List<String> labels;

  _ChartPainter({required this.data, required this.labels});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    const double paddingLeft = 40.0;
    const double paddingBottom = 30.0;
    const double paddingTop = 22.0;
    const double paddingRight = 18.0;

    final double chartWidth = (size.width - paddingLeft - paddingRight).clamp(1.0, double.infinity);
    final double chartHeight = (size.height - paddingTop - paddingBottom).clamp(1.0, double.infinity);

    final double ceiling = computeChartCeiling(data);

    final gridPaint = Paint()
      ..color = Colors.black.withOpacity(0.06)
      ..strokeWidth = 1.0;

    const labelStyle = TextStyle(
      color: AppTheme.textSecondary,
      fontSize: 10.5,
      fontWeight: FontWeight.w500,
    );

    const valueStyle = TextStyle(
      color: AppTheme.royalGold,
      fontSize: 11,
      fontWeight: FontWeight.bold,
    );

    const int horizontalGridCount = 4;
    for (int i = 0; i <= horizontalGridCount; i++) {
      final double ratio = i / horizontalGridCount;
      final double y = paddingTop + chartHeight * (1 - ratio);

      canvas.drawLine(
        Offset(paddingLeft, y),
        Offset(size.width - paddingRight, y),
        gridPaint,
      );

      final double valueLabel = ceiling * ratio;
      final String formattedValue = valueLabel >= 1000
          ? '${(valueLabel / 1000).toStringAsFixed(1)}k'
          : valueLabel.round().toString();

      final textPainter = TextPainter(
        text: TextSpan(text: formattedValue, style: labelStyle),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(paddingLeft - textPainter.width - 8, y - textPainter.height / 2),
      );
    }

    final List<Offset> points = [];
    final double stepX = data.length > 1 ? chartWidth / (data.length - 1) : 0;

    for (int i = 0; i < data.length; i++) {
      final double x = data.length > 1 ? paddingLeft + i * stepX : paddingLeft + chartWidth / 2;
      final double ratio = (data[i] / ceiling).clamp(0.0, 1.0);
      final double y = paddingTop + chartHeight * (1 - ratio);
      points.add(Offset(x, y));
    }

    // X-axis month labels
    for (int i = 0; i < labels.length && i < points.length; i++) {
      final double x = points[i].dx;
      final textPainter = TextPainter(
        text: TextSpan(text: labels[i], style: labelStyle),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(x - textPainter.width / 2, size.height - paddingBottom + 8),
      );
    }

    // Gradient area & smooth line
    if (points.length > 1) {
      final Path fillPath = Path();
      fillPath.moveTo(points.first.dx, paddingTop + chartHeight);
      fillPath.lineTo(points.first.dx, points.first.dy);
      for (int i = 1; i < points.length; i++) {
        final prev = points[i - 1];
        final curr = points[i];
        final cx = (prev.dx + curr.dx) / 2;
        fillPath.cubicTo(cx, prev.dy, cx, curr.dy, curr.dx, curr.dy);
      }
      fillPath.lineTo(points.last.dx, paddingTop + chartHeight);
      fillPath.close();

      final fillPaint = Paint()
        ..shader = ui.Gradient.linear(
          Offset(size.width / 2, paddingTop),
          Offset(size.width / 2, paddingTop + chartHeight),
          [
            AppTheme.royalGold.withOpacity(0.24),
            AppTheme.royalGold.withOpacity(0.02),
          ],
        )
        ..style = PaintingStyle.fill;

      canvas.drawPath(fillPath, fillPaint);

      final Path linePath = Path();
      linePath.moveTo(points.first.dx, points.first.dy);
      for (int i = 1; i < points.length; i++) {
        final prev = points[i - 1];
        final curr = points[i];
        final cx = (prev.dx + curr.dx) / 2;
        linePath.cubicTo(cx, prev.dy, cx, curr.dy, curr.dx, curr.dy);
      }

      final linePaint = Paint()
        ..shader = ui.Gradient.linear(
          Offset(paddingLeft, 0),
          Offset(size.width - paddingRight, 0),
          [
            AppTheme.royalGold,
            AppTheme.brightGold,
          ],
        )
        ..strokeWidth = 3.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      canvas.drawPath(linePath, linePaint);
    }

    // Point markers + numeric count labels above every month
    final pointPaint = Paint()
      ..color = AppTheme.brightGold
      ..style = PaintingStyle.fill;

    final pointOutlinePaint = Paint()
      ..color = AppTheme.obsidianMedium
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < points.length; i++) {
      final pt = points[i];
      canvas.drawCircle(pt, 5.0, pointPaint);
      canvas.drawCircle(pt, 5.0, pointOutlinePaint);

      final countText = data[i].round().toString();
      final tp = TextPainter(
        text: TextSpan(text: countText, style: valueStyle),
        textDirection: TextDirection.ltr,
      );
      tp.layout();
      tp.paint(canvas, Offset(pt.dx - tp.width / 2, pt.dy - tp.height - 7));
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) =>
      oldDelegate.data != data || oldDelegate.labels != labels;
}
