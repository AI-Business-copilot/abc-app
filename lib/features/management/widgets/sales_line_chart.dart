import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import '../models/report_models.dart';

/// Biểu đồ đường 3 chỉ số doanh thu / giá vốn / lợi nhuận.
/// Vẽ bằng CustomPaint để không thêm dependency biểu đồ cho app.
class SalesLineChart extends StatelessWidget {
  final List<SalesPoint> points;

  const SalesLineChart({super.key, required this.points});

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return Container(
        height: 180,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Text(
          'Không có dữ liệu trong kỳ này.',
          style: TextStyle(fontSize: 12, color: AppTheme.muted),
        ),
      );
    }

    final dateFmt = DateFormat('dd/MM');
    final axis = _SalesAxis.fromPoints(points);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Số tiền (VND)',
            style: TextStyle(fontSize: 10, color: AppTheme.subtle),
          ),
          Row(
            children: [
              SizedBox(
                width: 48,
                height: 170,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var i = 0; i <= 4; i++)
                        Text(
                          compactVnd(
                            axis.maxValue -
                                ((axis.maxValue - axis.minValue) * i / 4)
                                    .round(),
                          ),
                          maxLines: 1,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontSize: 9,
                            color: AppTheme.muted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SizedBox(
                  height: 170,
                  child: CustomPaint(painter: _SalesLinePainter(points, axis)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                dateFmt.format(points.first.date),
                style: const TextStyle(fontSize: 10, color: AppTheme.subtle),
              ),
              if (points.length > 2)
                Text(
                  dateFmt.format(points[points.length ~/ 2].date),
                  style: const TextStyle(fontSize: 10, color: AppTheme.subtle),
                ),
              Text(
                dateFmt.format(points.last.date),
                style: const TextStyle(fontSize: 10, color: AppTheme.subtle),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            children: [
              _legend('Doanh thu', AppTheme.pastelMintInk),
              _legend('Giá vốn', AppTheme.pastelCreamInk),
              _legend('Lợi nhuận', AppTheme.pastelLavenderInk),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 3, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppTheme.muted),
        ),
      ],
    );
  }
}

class _SalesLinePainter extends CustomPainter {
  final List<SalesPoint> points;
  final _SalesAxis axis;
  _SalesLinePainter(this.points, this.axis);

  static const revenueColor = AppTheme.pastelMintInk;
  static const cogsColor = AppTheme.pastelCreamInk;
  static const profitColor = AppTheme.pastelLavenderInk;

  @override
  void paint(Canvas canvas, Size size) {
    final left = 4.0;
    final right = size.width - 4;
    final top = 8.0;
    final bottom = size.height - 8;
    final width = right - left;
    final height = bottom - top;

    final gridPaint = Paint()
      ..color = AppTheme.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = top + height * i / 4;
      canvas.drawLine(Offset(left, y), Offset(right, y), gridPaint);
    }
    if (axis.maxValue <= axis.minValue) return;

    double xAt(int index) => points.length == 1
        ? left + width / 2
        : left + width * index / (points.length - 1);
    double yAt(int value) =>
        bottom -
        height * (value - axis.minValue) / (axis.maxValue - axis.minValue);

    _drawSeries(
      canvas,
      points.map((p) => p.revenueCents).toList(),
      revenueColor,
      xAt,
      yAt,
    );
    _drawSeries(
      canvas,
      points.map((p) => p.cogsCents).toList(),
      cogsColor,
      xAt,
      yAt,
    );
    _drawSeries(
      canvas,
      points.map((p) => p.profitCents).toList(),
      profitColor,
      xAt,
      yAt,
    );
  }

  void _drawSeries(
    Canvas canvas,
    List<int> values,
    Color color,
    double Function(int) xAt,
    double Function(int) yAt,
  ) {
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final offset = Offset(xAt(i), yAt(values[i]));
      if (i == 0) {
        path.moveTo(offset.dx, offset.dy);
      } else {
        path.lineTo(offset.dx, offset.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    if (values.length <= 31) {
      final dotPaint = Paint()..color = color;
      for (var i = 0; i < values.length; i++) {
        canvas.drawCircle(Offset(xAt(i), yAt(values[i])), 2.5, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SalesLinePainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.axis.minValue != axis.minValue ||
      oldDelegate.axis.maxValue != axis.maxValue;
}

class _SalesAxis {
  final int minValue;
  final int maxValue;

  const _SalesAxis(this.minValue, this.maxValue);

  factory _SalesAxis.fromPoints(List<SalesPoint> points) {
    final minValue = points
        .map((point) => point.profitCents)
        .fold<int>(0, math.min);
    final maxValue = points
        .map(
          (point) => math.max(
            point.revenueCents,
            math.max(point.cogsCents, point.profitCents),
          ),
        )
        .fold<int>(0, math.max);
    final span = math.max(1, maxValue - minValue);
    final rawStep = span / 4;
    final magnitude = math
        .pow(10, (math.log(rawStep) / math.ln10).floor())
        .toDouble();
    final normalized = rawStep / magnitude;
    final factor = normalized <= 1
        ? 1
        : normalized <= 2
        ? 2
        : normalized <= 5
        ? 5
        : 10;
    final step = (factor * magnitude).ceil();
    final axisMin = (minValue / step).floor() * step;
    final axisMax = (maxValue / step).ceil() * step;
    return _SalesAxis(axisMin, axisMax == axisMin ? axisMin + step : axisMax);
  }
}

/// Nhãn giá trị ngắn gọn dùng trong tooltip/kết luận báo cáo.
String compactVnd(int cents) {
  final value = cents / 100;
  if (value >= 1000000000) {
    return '${(value / 1000000000).toStringAsFixed(1)} tỷ';
  }
  if (value >= 1000000) {
    return '${(value / 1000000).toStringAsFixed(1)} triệu';
  }
  if (value >= 1000) {
    return '${(value / 1000).toStringAsFixed(0)} nghìn';
  }
  return formatDecimalMoney(centsToDecimalMoney(cents));
}
