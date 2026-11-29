// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/values.dart';
import 'package:nmea_dashboard/ui/instruments/numeric.dart';

/// Two readings with a dominant top value. Speed is through water, depth is
/// metres in the selected reference; conversion happens only in formatters.
class StackedSpeedDepthInstrument extends StatelessWidget {
  final double? speed;
  final double? depth;
  final bool depthOnTop;
  final VoidCallback? onSpeedLongPress;
  final VoidCallback? onDepthLongPress;
  final bool depthWithOffset;
  final Formatter speedFormatter;
  final Formatter depthFormatter;
  final Color? speedBackground;
  final Color? speedForeground;
  final Color? depthBackground;
  final Color? depthForeground;

  StackedSpeedDepthInstrument({
    this.speed,
    this.onSpeedLongPress,
    this.onDepthLongPress,
    this.depth,
    this.depthOnTop = false,
    this.depthWithOffset = false,
    Formatter? speedFormatter,
    Formatter? depthFormatter,
    this.speedBackground,
    this.speedForeground,
    this.depthBackground,
    this.depthForeground,
    super.key,
  }) : speedFormatter = speedFormatter ?? formattersFor(Dimension.speed)['knots']!,
       depthFormatter = depthFormatter ?? formattersFor(Dimension.depth)['meters']!;

  String _format(double? value, Formatter formatter) {
    if (value == null || !value.isFinite) {
      return '--';
    }
    return formatter.format(SingleValue(value));
  }

  @override
  Widget build(BuildContext context) {
    final speedReading = InstrumentReadout(
      key: const ValueKey('speedReadout'),
      label: 'BOAT SPEED',
      value: _format(speed, speedFormatter),
      units: speedFormatter.units ?? '',
      reference: 'through water',
      backgroundColor: speedBackground,
      foregroundColor: speedForeground,
    );
    final depthReading = InstrumentReadout(
      key: const ValueKey('depthReadout'),
      label: 'DEPTH',
      value: _format(depth, depthFormatter),
      units: depthFormatter.units ?? '',
      reference: depthWithOffset ? 'network offset' : 'below transducer',
      backgroundColor: depthBackground,
      foregroundColor: depthForeground,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 7,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: depthOnTop ? onDepthLongPress : onSpeedLongPress,
            child: depthOnTop ? depthReading : speedReading,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          flex: 3,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: depthOnTop ? onSpeedLongPress : onDepthLongPress,
            child: depthOnTop ? speedReading : depthReading,
          ),
        ),
      ],
    );
  }
}
