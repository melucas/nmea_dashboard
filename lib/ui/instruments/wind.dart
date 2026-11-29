// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:nmea_dashboard/state/data_element_stats.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/values.dart';
import 'package:nmea_dashboard/ui/instruments/numeric.dart';

/// Position on a bow-at-top dial. Positive angles are to starboard.
Offset windDialPosition(Offset center, double radius, double degrees) {
  final radians = degrees * math.pi / 180.0;
  return center + Offset(math.sin(radians), -math.cos(radians)) * radius;
}

/// True bearings can only be drawn on this bow-at-top dial with true heading.
double? windRelativeBearing(double? bearing, double? heading) {
  if (bearing == null || heading == null || !bearing.isFinite || !heading.isFinite) {
    return null;
  }
  return (bearing - heading + 180) % 360 - 180;
}

/// A presentation-only wind instrument. Speeds are m/s and angles signed degrees
/// from the bow; null represents missing or stale data, never a zero reading.
class WindInstrument extends StatelessWidget {
  final double? apparentSpeed;
  final double? apparentAngle;
  final double? trueSpeed;
  final double? trueAngle;
  final Formatter speedFormatter;
  final bool showTrueSpeed;
  final bool trueSpeedCalculated;
  final bool trueAngleCalculated;
  final double? cogAngle;
  final double? waypointAngle;

  WindInstrument({
    this.apparentSpeed,
    this.apparentAngle,
    this.trueSpeed,
    this.trueAngle,
    this.showTrueSpeed = false,
    this.trueSpeedCalculated = false,
    this.trueAngleCalculated = false,
    this.cogAngle,
    this.waypointAngle,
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
          'True wind speed $tws $units, angle $twa. P port, S starboard. '
          'COG marker ${_angle(cogAngle)}. Waypoint marker ${_angle(waypointAngle)}. '
          'True wind speed ${trueSpeedCalculated ? "calculated" : "received or unavailable"}, '
          'true wind angle ${trueAngleCalculated ? "calculated" : "received or unavailable"}.',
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
                    if (cogAngle != null || waypointAngle != null)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: NavigationMarkersPainter(
                            cogAngle: cogAngle,
                            waypointAngle: waypointAngle,
                            fontFamily: theme.textTheme.headlineMedium?.fontFamily,
                          ),
                        ),
                      ),
                    SizedBox(
                      width: side * 0.49,
                      height: side * 0.34,
                      child: FittedBox(
                        child: DefaultTextStyle(
                          style: theme.textTheme.headlineLarge!,
                          child: Column(
                            children: [
                              Text(
                                showTrueSpeed ? 'TRUE WIND' : 'APPARENT WIND',
                                style: const TextStyle(fontSize: 13),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    showTrueSpeed ? tws : aws,
                                    style: const TextStyle(fontSize: 72),
                                  ),
                                  if (showTrueSpeed && trueSpeedCalculated) ...[
                                    const SizedBox(width: 4),
                                    const CalculatedValueIndicator(
                                      size: 16,
                                      description: 'Calculated true wind speed',
                                    ),
                                  ],
                                ],
                              ),
                              Text(units, style: const TextStyle(fontSize: 16)),
                              if (trueAngleCalculated && !(showTrueSpeed && trueSpeedCalculated))
                                const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('T', style: TextStyle(fontSize: 10)),
                                    SizedBox(width: 3),
                                    CalculatedValueIndicator(
                                      size: 12,
                                      description: 'Calculated true wind angle',
                                    ),
                                  ],
                                ),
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

/// Display-only filtering around the presentation widget. Incoming values,
/// calculated fields, side cells and alarms retain their original inputs.
class DampedWindInstrument extends StatefulWidget {
  final WindInstrument instrument;
  final Duration response;

  const DampedWindInstrument({required this.instrument, required this.response, super.key});

  @override
  State<DampedWindInstrument> createState() => _DampedWindInstrumentState();
}

class _DampedWindInstrumentState extends State<DampedWindInstrument>
    with SingleTickerProviderStateMixin {
  final _fields = [
    DampedDisplayValue(),
    DampedDisplayValue(angular: true, tolerance: 0.05),
    DampedDisplayValue(),
    DampedDisplayValue(angular: true, tolerance: 0.05),
  ];
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _setTargets(reset: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (_enabled != enabled) {
      _enabled = enabled;
      // Hidden pages do not keep animating or retain an old filtered reading.
      _setTargets(reset: true);
    }
    _schedule();
  }

  @override
  void didUpdateWidget(DampedWindInstrument oldWidget) {
    super.didUpdateWidget(oldWidget);
    _setTargets(
      reset: widget.response != oldWidget.response || !_enabled,
      oldInstrument: oldWidget.instrument,
    );
    _schedule();
  }

  void _setTargets({required bool reset, WindInstrument? oldInstrument}) {
    final input = widget.instrument;
    final samples = [input.apparentSpeed, input.apparentAngle, input.trueSpeed, input.trueAngle];
    for (int i = 0; i < _fields.length; i++) {
      final sourceChanged =
          oldInstrument != null &&
          ((i == 2 && oldInstrument.trueSpeedCalculated != input.trueSpeedCalculated) ||
              (i == 3 && oldInstrument.trueAngleCalculated != input.trueAngleCalculated));
      _fields[i].setTarget(
        samples[i],
        reset: reset || sourceChanged || widget.response == Duration.zero,
      );
    }
  }

  void _schedule() {
    final moving =
        _enabled && widget.response > Duration.zero && _fields.any((field) => !field.settled);
    if (moving && !_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    } else if (!moving && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final delta = elapsed - _lastElapsed;
    // Twenty display updates per second is sufficient for these instruments.
    if (delta < const Duration(milliseconds: 50)) {
      return;
    }
    _lastElapsed = elapsed;
    setState(() {
      for (final field in _fields) {
        field.advance(delta, widget.response);
      }
    });
    _schedule();
  }

  @override
  Widget build(BuildContext context) {
    final input = widget.instrument;
    return WindInstrument(
      apparentSpeed: _fields[0].value,
      apparentAngle: _fields[1].value,
      trueSpeed: _fields[2].value,
      trueAngle: _fields[3].value,
      showTrueSpeed: input.showTrueSpeed,
      speedFormatter: input.speedFormatter,
      trueSpeedCalculated: input.trueSpeedCalculated,
      trueAngleCalculated: input.trueAngleCalculated,
      cogAngle: input.cogAngle,
      waypointAngle: input.waypointAngle,
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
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
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = colors.onSurface.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, radius * 0.006),
    );
    // Separate the reading area from the dial ring while respecting day/night colours.
    final innerColor = Color.alphaBlend(
      colors.onSurface.withValues(alpha: 0.10),
      colors.surfaceContainerHighest,
    );
    canvas.drawCircle(center, radius * 0.67, Paint()..color = innerColor);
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
    _pointer(canvas, center, radius, trueAngle, Colors.yellow, 'T', 0.48);
    _pointer(canvas, center, radius, apparentAngle, Colors.orange, 'A', 0.50);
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
    final isTrue = label == 'T';
    final halfWidth = radius * (isTrue ? 0.075 : 0.055);
    final outer = radius * (isTrue ? 0.91 : 0.80);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle * math.pi / 180);
    final path = Path()
      ..moveTo(0, -radius * inner)
      ..lineTo(-halfWidth, -outer + radius * 0.075)
      ..lineTo(-halfWidth, -outer + radius * 0.02)
      ..lineTo(-halfWidth * 0.65, -outer)
      ..lineTo(halfWidth * 0.65, -outer)
      ..lineTo(halfWidth, -outer + radius * 0.02)
      ..lineTo(halfWidth, -outer + radius * 0.075)
      ..close();
    canvas.drawShadow(path, Colors.black, radius * 0.012, false);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.006,
    );
    final labelStyle = TextStyle(
      fontWeight: FontWeight.w900,
      fontSize: radius * 0.078,
      fontFamily: fontFamily,
    );
    // Some selectable fonts only bundle a regular face. Stroke the glyphs as
    // well so the marker letters stay visibly bold with any chosen font.
    final outline = TextPainter(
      text: TextSpan(
        text: label,
        style: labelStyle.copyWith(
          foreground: Paint()
            ..color = Colors.black
            ..style = PaintingStyle.stroke
            ..strokeWidth = radius * 0.004,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: labelStyle.copyWith(color: Colors.black),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final labelOffset = Offset(-text.width / 2, -outer + radius * 0.025);
    outline.paint(canvas, labelOffset);
    text.paint(canvas, labelOffset);
    canvas.restore();
  }

  @override
  bool shouldRepaint(WindPointersPainter oldDelegate) =>
      apparentAngle != oldDelegate.apparentAngle ||
      trueAngle != oldDelegate.trueAngle ||
      fontFamily != oldDelegate.fontFamily;
}

/// Blue overlays use separate shapes and C/W labels, even when angles coincide.
class NavigationMarkersPainter extends CustomPainter {
  final double? cogAngle;
  final double? waypointAngle;
  final String? fontFamily;

  NavigationMarkersPainter({this.cogAngle, this.waypointAngle, this.fontFamily});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * 0.47;
    void marker(double? angle, bool waypoint) {
      if (angle == null || !angle.isFinite) {
        return;
      }
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(angle * math.pi / 180);
      final blue = Paint()..color = const Color(0xff42a5f5);
      if (waypoint) {
        final path = Path()
          ..moveTo(0, -radius * 0.75)
          ..lineTo(-radius * 0.045, -radius * 0.88)
          ..lineTo(-radius * 0.045, -radius * 0.97)
          ..lineTo(radius * 0.045, -radius * 0.97)
          ..lineTo(radius * 0.045, -radius * 0.88)
          ..close();
        canvas.drawPath(path, blue);
        canvas.drawPath(
          path,
          Paint()
            ..color = Colors.black
            ..style = PaintingStyle.stroke
            ..strokeWidth = radius * 0.005,
        );
      } else {
        blue.strokeWidth = radius * 0.012;
        canvas.drawLine(Offset(0, -radius * 1.035), Offset(0, -radius * 0.80), blue);
        canvas.drawPath(
          Path()
            ..moveTo(0, -radius * 0.80)
            ..lineTo(-radius * 0.025, -radius * 0.87)
            ..lineTo(radius * 0.025, -radius * 0.87)
            ..close(),
          blue,
        );
      }
      final text = TextPainter(
        text: TextSpan(
          text: waypoint ? 'W' : 'C',
          style: TextStyle(
            color: waypoint ? Colors.black : const Color(0xff42a5f5),
            fontSize: radius * 0.065,
            fontWeight: FontWeight.bold,
            fontFamily: fontFamily,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(
        canvas,
        Offset(-text.width / 2, -radius * (waypoint ? 0.93 : 1.035) - text.height / 2),
      );
      canvas.restore();
    }

    marker(waypointAngle, true);
    marker(cogAngle, false);
  }

  @override
  bool shouldRepaint(NavigationMarkersPainter oldDelegate) =>
      cogAngle != oldDelegate.cogAngle ||
      waypointAngle != oldDelegate.waypointAngle ||
      fontFamily != oldDelegate.fontFamily;
}
