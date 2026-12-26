import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'format.dart';
import 'theme.dart';

class DayPoint {
  const DayPoint(this.day, this.sales, this.profit);

  final DateTime day;
  final double sales;
  final double? profit;
}

class DailySalesChart extends StatefulWidget {
  const DailySalesChart({super.key, required this.points});

  final List<DayPoint> points;

  @override
  State<DailySalesChart> createState() => _DailySalesChartState();
}

const _axis = 46.0;
const _labels = 24.0;

class _DailySalesChartState extends State<DailySalesChart> {
  int? _active;

  double _step(double peak) {
    if (peak <= 0) return 25;
    final rough = peak / 4;
    final power = math.pow(10, (math.log(rough) / math.ln10).floor()).toDouble();
    for (final m in const [1, 2, 2.5, 5, 10]) {
      if (m * power >= rough) return m * power;
    }
    return 10 * power;
  }

  void _hover(Offset position, double width) {
    final slot = (width - _axis) / widget.points.length;
    final index = ((width - _axis - position.dx) / slot).floor();
    final next = index < 0 || index >= widget.points.length ? null : index;
    if (next != _active) setState(() => _active = next);
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final peak = points.fold(0.0, (m, p) => math.max(m, p.sales));
    final step = _step(peak);
    final top = math.max(step * 4, (peak / step).ceil() * step);
    return SizedBox(
      height: 230,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          final active = _active != null && _active! < points.length ? _active : null;
          final slot = (width - _axis) / points.length;
          const tip = 168.0;
          final center = active == null ? 0.0 : width - _axis - (active + 0.5) * slot;
          return MouseRegion(
            onHover: (e) => _hover(e.localPosition, width),
            onExit: (_) => setState(() => _active = null),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (e) => _hover(e.localPosition, width),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(child: CustomPaint(painter: _BarsPainter(points, top, step, active))),
                  if (active != null)
                    Positioned(
                      top: 0,
                      left: (center > width / 2 ? center - tip - 16 : center + 16).clamp(
                        0.0,
                        math.max(0.0, width - tip),
                      ),
                      child: IgnorePointer(child: _Tip(points[active], tip)),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.point, this.width);

  final DayPoint point;
  final double width;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, String value) => Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: type(12.5, color: const Color(0xFFC5CDE6))),
        Text(
          value,
          style: type(13, weight: strong, color: Colors.white),
        ),
      ],
    );
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: navy, borderRadius: BorderRadius.circular(6)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            shortDate(point.day),
            style: type(13, weight: strong, color: Colors.white),
          ),
          row('المبيعات', money(point.sales)),
          if (point.profit != null) row('الربح', money(point.profit!)),
        ],
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  const _BarsPainter(this.points, this.top, this.step, this.active);

  final List<DayPoint> points;
  final double top;
  final double step;
  final int? active;

  void _text(Canvas canvas, String text, Offset at, {bool centered = false, Color color = muted}) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: type(12, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at.translate(centered ? -painter.width / 2 : 0, -painter.height / 2));
    painter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(0, 10, size.width - _axis, size.height - _labels);
    final grid = Paint()
      ..color = const Color(0xFFE8EBF3)
      ..strokeWidth = 1;
    for (var v = 0.0; v <= top + step / 100; v += step) {
      final y = plot.bottom - v / top * plot.height;
      canvas.drawLine(
        Offset(plot.left, y),
        Offset(plot.right, y),
        v == 0 ? (Paint()..color = lineStrong) : grid,
      );
      _text(canvas, quantity(v), Offset(plot.right + 10, y));
    }

    final slot = plot.width / points.length;
    final bar = math.min(24.0, math.max(2.0, slot - math.max(2.0, slot * 0.3)));
    final every = slot < 14 ? 5 : (slot < 24 ? 3 : 1);
    for (final (i, p) in points.indexed) {
      final x = plot.right - (i + 0.5) * slot;
      if (i == active) {
        canvas.drawRect(
          Rect.fromLTRB(x - slot / 2, plot.top, x + slot / 2, plot.bottom),
          Paint()..color = brandSoft.withValues(alpha: 0.7),
        );
      }
      if (p.sales > 0) {
        final height = math.max(2.0, p.sales / top * plot.height);
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(x - bar / 2, plot.bottom - height, x + bar / 2, plot.bottom),
            topLeft: Radius.circular(math.min(4, bar / 2)),
            topRight: Radius.circular(math.min(4, bar / 2)),
          ),
          Paint()..color = brand,
        );
      }
      if (i % every == 0) {
        _text(canvas, '${p.day.day}', Offset(x, size.height - _labels / 2 + 2), centered: true);
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.points != points || old.active != active || old.top != top || old.step != step;
}
