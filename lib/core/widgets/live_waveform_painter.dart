import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Real-time 120fps-friendly waveform canvas for live BLE weight stabilization
/// and closed-eye single-foot balance sway visualization.
class LiveWaveformCanvas extends StatelessWidget {
  const LiveWaveformCanvas({
    super.key,
    required this.samples,
    required this.lineColor,
    required this.gridColor,
    this.height = 58,
    this.centered = false,
    this.maxDeviation = 2.0,
  });

  final List<double> samples;
  final Color lineColor;
  final Color gridColor;
  final double height;

  /// When true, centers 0.0 vertically (ideal for balance sway delta in kg).
  final bool centered;
  final double maxDeviation;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _LiveWaveformPainter(
            samples: samples,
            lineColor: lineColor,
            gridColor: gridColor,
            centered: centered,
            maxDeviation: maxDeviation,
          ),
        ),
      ),
    );
  }
}

class _LiveWaveformPainter extends CustomPainter {
  _LiveWaveformPainter({
    required this.samples,
    required this.lineColor,
    required this.gridColor,
    required this.centered,
    required this.maxDeviation,
  });

  final List<double> samples;
  final Color lineColor;
  final Color gridColor;
  final bool centered;
  final double maxDeviation;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;

    // Subtle baseline
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), gridPaint);

    if (samples.isEmpty) return;

    double minV;
    double maxV;
    if (centered) {
      final peak = samples.fold<double>(
        maxDeviation,
        (prev, v) => math.max(prev, v.abs() * 1.25),
      );
      minV = -peak;
      maxV = peak;
    } else {
      minV = samples.reduce(math.min);
      maxV = samples.reduce(math.max);
      if ((maxV - minV) < 0.8) {
        final center = (maxV + minV) / 2;
        minV = center - 0.6;
        maxV = center + 0.6;
      } else {
        final pad = (maxV - minV) * 0.18;
        minV -= pad;
        maxV += pad;
      }
    }

    final count = samples.length;
    final dx = count <= 1 ? 0.0 : size.width / (count - 1);

    Offset pointAt(int i) {
      final norm = ((samples[i] - minV) / (maxV - minV)).clamp(0.0, 1.0);
      final y = size.height - 6 - norm * (size.height - 12);
      return Offset(count <= 1 ? size.width : i * dx, y);
    }

    final path = Path();
    final first = pointAt(0);
    path.moveTo(first.dx, first.dy);

    for (var i = 0; i < count - 1; i++) {
      final p0 = pointAt(i);
      final p1 = pointAt(i + 1);
      final cx = (p0.dx + p1.dx) / 2;
      path.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
    }

    // Soft vertical area fill
    if (count > 1) {
      final fillPath = Path.from(path)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.24),
            lineColor.withValues(alpha: 0.0),
          ],
        ).createShader(Offset.zero & size);
      canvas.drawPath(fillPath, fillPaint);
    }

    final strokePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, strokePaint);

    // Live glowing head dot
    final last = pointAt(count - 1);
    canvas.drawCircle(
      last,
      6.5,
      Paint()..color = lineColor.withValues(alpha: 0.22),
    );
    canvas.drawCircle(last, 3.6, Paint()..color = lineColor);
  }

  @override
  bool shouldRepaint(covariant _LiveWaveformPainter old) => true;
}
