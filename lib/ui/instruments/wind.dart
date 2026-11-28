// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/values.dart';

/// Position on a bow-at-top dial. Positive angles are to starboard.
Offset windDialPosition(Offset center, double radius, double degrees) {
  final radians = degrees * math.pi / 180.0;
  return center + Offset(math.sin(radians), -math.cos(radians)) * radius;
}

/// A presentation-only wind instrument. Speeds are m/s and angles signed degrees
/// from the bow; null represents missing or stale data, never a zero reading.
class WindInstrument extends StatelessWidget {
  final double? apparentSpeed;
  final double? apparentAngle;
  final double? trueSpeed;
  final double? trueAngle;
  final Formatter speedFormatter;

  WindInstrument({
    this.apparentSpeed,
    this.apparentAngle,
    this.trueSpeed,
    this.trueAngle,
    Formatter? speedFormatter,
    super.key,
  }) : speedFormatter = speedFormatter ?? formattersFor(Dimension.speed)['knots']!;

  String _speed(double? value) {
    return value == null || !value.isFinite ? '--' : speedFormatter.format(SingleValue(value));
  }

  String _angle(double? value) {
    if (value == null || !value.isFinite) {
      return '--';
    }
    final signed = (value + 180) % 360 - 180;
    final side = signed == 0 || signed.abs() == 180 ? '' : (signed < 0 ? ' P' : ' S');
    return '${signed.abs().round()}°$side';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final aws = _speed(apparentSpeed);
    final tws = _speed(trueSpeed);
    final awa = _angle(apparentAngle);
    final twa = _angle(trueAngle);
    final units = speedFormatter.units ?? '';
    return Semantics(
      label:
          'Apparent wind speed $aws $units, angle $awa. '
          'True wind speed $tws $units, angle $twa. P port, S starboard.',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = math.min(constraints.maxWidth, constraints.maxHeight);
            return Center(
              child: SizedBox.square(
                dimension: side,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _WindFace(
                            theme.colorScheme,
                            theme.textTheme.headlineMedium?.fontFamily,
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: WindPointersPainter(
                          apparentAngle: apparentAngle,
                          trueAngle: trueAngle,
                          fontFamily: theme.textTheme.headlineMedium?.fontFamily,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: side * 0.49,
                      height: side * 0.48,
                      child: FittedBox(
                        child: DefaultTextStyle(
                          style: theme.textTheme.headlineLarge!,
                          child: Column(
                            children: [
                              const Text('APPARENT WIND', style: TextStyle(fontSize: 13)),
                              Text(aws, style: const TextStyle(fontSize: 64)),
                              Text(units, style: const TextStyle(fontSize: 16)),
                              const SizedBox(height: 12),
                              Text('AWA $awa', style: const TextStyle(fontSize: 17)),
                              Text('TWS $tws $units', style: const TextStyle(fontSize: 17)),
                              Text('TWA $twa', style: const TextStyle(fontSize: 17)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _WindFace extends CustomPainter {
  final ColorScheme colors;
  final String? fontFamily;

  _WindFace(this.colors, this.fontFamily);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * 0.47;
    canvas.drawCircle(center, radius, Paint()..color = colors.surfaceContainerHighest);
    canvas.drawCircle(center, radius * 0.67, Paint()..color = colors.surface);
    // Side accents identify port/starboard, not calculated sailing targets.
    for (final (start, color) in [(-60.0, Colors.red), (20.0, Colors.green)]) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius * 0.94),
        (start - 90) * math.pi / 180,
        40 * math.pi / 180,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = radius * 0.045,
      );
    }
    final tick = Paint()..color = colors.onSurface;
    for (int degrees = 0; degrees < 360; degrees += 10) {
      final major = degrees % 30 == 0;
      tick.strokeWidth = major ? 2 : 1;
      canvas.drawLine(
        windDialPosition(center, radius * (major ? 0.9 : 0.94), degrees.toDouble()),
        windDialPosition(center, radius * 0.99, degrees.toDouble()),
        tick,
      );
      if (major) {
        final label = TextPainter(
          text: TextSpan(
            text: '${degrees <= 180 ? degrees : 360 - degrees}',
            style: TextStyle(
              color: colors.onSurface,
              fontSize: radius * 0.075,
              fontFamily: fontFamily,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        label.paint(
          canvas,
          windDialPosition(center, radius * 0.8, degrees.toDouble()) -
              Offset(label.width / 2, label.height / 2),
        );
      }
    }
    final bow = Path()
      ..moveTo(center.dx - radius * 0.07, center.dy - radius * 0.58)
      ..lineTo(center.dx, center.dy - radius * 0.68)
      ..lineTo(center.dx + radius * 0.07, center.dy - radius * 0.58);
    canvas.drawPath(
      bow,
      Paint()
        ..color = colors.onSurface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_WindFace oldDelegate) =>
      oldDelegate.colors != colors || oldDelegate.fontFamily != fontFamily;
}

/// Separate pointer layer so changing data does not repaint the static face.
class WindPointersPainter extends CustomPainter {
  final double? apparentAngle;
  final double? trueAngle;
  final String? fontFamily;

  WindPointersPainter({this.apparentAngle, this.trueAngle, this.fontFamily});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * 0.47;
    // Different lengths and labels distinguish overlapping pointers without colour.
    _pointer(canvas, center, radius, trueAngle, Colors.yellow, 'T', 0.66);
    _pointer(canvas, center, radius, apparentAngle, Colors.orange, 'A', 0.57);
  }

  void _pointer(
    Canvas canvas,
    Offset center,
    double radius,
    double? angle,
    Color color,
    String label,
    double inner,
  ) {
    if (angle == null || !angle.isFinite) {
      return;
    }
    final spread = label == 'T' ? 7.0 : 4.0;
    final path = Path()
      ..moveTo(
        windDialPosition(center, radius * inner, angle).dx,
        windDialPosition(center, radius * inner, angle).dy,
      )
      ..lineTo(
        windDialPosition(center, radius * 0.96, angle - spread).dx,
        windDialPosition(center, radius * 0.96, angle - spread).dy,
      )
      ..lineTo(
        windDialPosition(center, radius * 0.96, angle + spread).dx,
        windDialPosition(center, radius * 0.96, angle + spread).dy,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: Colors.black,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.065,
          fontFamily: fontFamily,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(
      canvas,
      windDialPosition(center, radius * (label == 'T' ? 0.92 : 0.79), angle) -
          Offset(text.width / 2, text.height / 2),
    );
  }

  @override
  bool shouldRepaint(WindPointersPainter oldDelegate) =>
      apparentAngle != oldDelegate.apparentAngle ||
      trueAngle != oldDelegate.trueAngle ||
      fontFamily != oldDelegate.fontFamily;
}
