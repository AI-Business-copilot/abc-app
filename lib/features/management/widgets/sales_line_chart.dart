import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import '../models/report_models.dart';

/// Biểu đồ đường 3 chỉ số doanh thu / giá vốn / lợi nhuận.
/// Vẽ bằng CustomPaint để không thêm dependency biểu đồ cho app.
///
/// Nhãn ngày bên dưới đặt đúng theo toạ độ của từng chấm. Người dùng chạm
/// hoặc trỏ vào một mốc để xem số tiền cụ thể của ngày đó.
class SalesLineChart extends StatefulWidget {
  final List<SalesPoint> points;

  const SalesLineChart({super.key, required this.points});

  @override
  State<SalesLineChart> createState() => _SalesLineChartState();
}

class _SalesLineChartState extends State<SalesLineChart> {
  static const _chartHeight = 170.0;
  static final _dateTooltipFmt = DateFormat('dd/MM/yyyy');
  static final _dateAxisFmt = DateFormat('dd/MM');

  int? _activeIndex;

  @override
  void didUpdateWidget(covariant SalesLineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.points, widget.points)) {
      _activeIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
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

    final axis = _SalesAxis.fromPoints(points);
    final active = _activeIndex != null && _activeIndex! < points.length
        ? _activeIndex
        : null;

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
          Row(
            children: [
              const Text(
                'Số tiền (VND)',
                style: TextStyle(fontSize: 10, color: AppTheme.subtle),
              ),
              const Spacer(),
              if (active != null)
                Text(
                  _dateTooltipFmt.format(points[active].date),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: 52,
            child: active == null
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Chạm vào một điểm để xem số tiền.',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: AppTheme.subtle),
                    ),
                  )
                : _buildReadout(points[active]),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              SizedBox(
                width: 48,
                height: _chartHeight,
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
                  height: _chartHeight,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      return MouseRegion(
                        cursor: SystemMouseCursors.precise,
                        onHover: (event) =>
                            _updateActive(event.localPosition.dx, width),
                        onExit: (_) => _clearActive(),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (details) =>
                              _updateActive(details.localPosition.dx, width),
                          child: CustomPaint(
                            key: const ValueKey('sales-line-chart-canvas'),
                            size: Size(width, _chartHeight),
                            painter: _SalesLinePainter(
                              points,
                              axis,
                              activeIndex: active,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const SizedBox(width: 48),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) =>
                      _buildDateAxis(points, constraints.maxWidth),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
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

  void _updateActive(double dx, double width) {
    if (widget.points.length <= 1) {
      if (_activeIndex != 0) setState(() => _activeIndex = 0);
      return;
    }
    final usable = width - 8;
    final ratio = usable <= 0 ? 0.5 : ((dx - 4) / usable).clamp(0.0, 1.0);
    final index = (ratio * (widget.points.length - 1)).round();
    if (index != _activeIndex) setState(() => _activeIndex = index);
  }

  void _clearActive() {
    if (_activeIndex != null) setState(() => _activeIndex = null);
  }

  Widget _buildReadout(SalesPoint point) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 1,
          children: [
            _readoutValue(
              'Doanh thu',
              point.revenueCents,
              AppTheme.pastelMintInk,
            ),
            _readoutValue('Giá vốn', point.cogsCents, AppTheme.pastelCreamInk),
            _readoutValue(
              'Lợi nhuận',
              point.profitCents,
              AppTheme.pastelLavenderInk,
            ),
          ],
        ),
      ],
    );
  }

  Widget _readoutValue(String label, int cents, Color color) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: const TextStyle(fontSize: 9, color: AppTheme.muted),
          ),
          TextSpan(
            text: formatDecimalMoney(centsToDecimalMoney(cents)),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateAxis(List<SalesPoint> points, double width) {
    final indices = <int>{
      0,
      if (points.length > 2) points.length ~/ 2,
      points.length - 1,
    };
    return SizedBox(
      height: 15,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final index in indices)
            Positioned(
              left: _xAt(index, points.length, width),
              top: 0,
              child: FractionalTranslation(
                translation: Offset(_labelAnchor(index, points.length), 0),
                child: Text(
                  _dateAxisFmt.format(points[index].date),
                  style: const TextStyle(fontSize: 10, color: AppTheme.subtle),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Nhãn đầu/cuối bám mép chấm, nhãn giữa canh tâm đúng chấm.
  double _labelAnchor(int index, int count) {
    if (count <= 1) return -0.5;
    if (index == 0) return 0;
    if (index == count - 1) return -1;
    return -0.5;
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

/// Toạ độ X của chấm thứ [index] trong vùng vẽ.
double _xAt(int index, int count, double width) {
  const inset = 4.0;
  if (count <= 1) return width / 2;
  return inset + (width - inset * 2) * index / (count - 1);
}

/// Toạ độ Y của một giá trị, khớp với 5 đường lưới của biểu đồ.
double _yAt(int value, double height, _SalesAxis axis) {
  const top = 8.0;
  final bottom = height - 8;
  if (axis.maxValue <= axis.minValue) return bottom;
  return bottom -
      (bottom - top) *
          (value - axis.minValue) /
          (axis.maxValue - axis.minValue);
}

class _SalesLinePainter extends CustomPainter {
  final List<SalesPoint> points;
  final _SalesAxis axis;
  final int? activeIndex;
  _SalesLinePainter(this.points, this.axis, {this.activeIndex});

  static const revenueColor = AppTheme.pastelMintInk;
  static const cogsColor = AppTheme.pastelCreamInk;
  static const profitColor = AppTheme.pastelLavenderInk;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 4.0;
    final right = size.width - 4;
    const top = 8.0;
    final bottom = size.height - 8;

    final gridPaint = Paint()
      ..color = AppTheme.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = top + (bottom - top) * i / 4;
      canvas.drawLine(Offset(left, y), Offset(right, y), gridPaint);
    }
    if (axis.maxValue <= axis.minValue) return;

    double xAt(int index) => _xAt(index, points.length, size.width);
    double yAt(int value) => _yAt(value, size.height, axis);

    if (activeIndex != null) {
      final x = xAt(activeIndex!);
      canvas.drawLine(
        Offset(x, top),
        Offset(x, bottom),
        Paint()
          ..color = AppTheme.subtle.withValues(alpha: 0.35)
          ..strokeWidth = 1,
      );
    }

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

    if (activeIndex != null) {
      final index = activeIndex!;
      final point = points[index];
      _drawActiveDot(
        canvas,
        Offset(xAt(index), yAt(point.revenueCents)),
        revenueColor,
      );
      _drawActiveDot(
        canvas,
        Offset(xAt(index), yAt(point.cogsCents)),
        cogsColor,
      );
      _drawActiveDot(
        canvas,
        Offset(xAt(index), yAt(point.profitCents)),
        profitColor,
      );
    }
  }

  void _drawActiveDot(Canvas canvas, Offset center, Color color) {
    canvas.drawCircle(center, 5.5, Paint()..color = AppTheme.surface);
    canvas.drawCircle(center, 3.5, Paint()..color = color);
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
      oldDelegate.axis.maxValue != axis.maxValue ||
      oldDelegate.activeIndex != activeIndex;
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
