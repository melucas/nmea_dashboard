// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/data_set.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/settings/page.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/state/values.dart';
import 'package:nmea_dashboard/ui/forms/edit_page.dart';
import 'package:nmea_dashboard/ui/instruments/pilot_controls.dart';
import 'package:provider/provider.dart';

/// Receive-only pilot status. The normal page shell retains alarms and swiping.
class PilotPageContents extends StatelessWidget {
  const PilotPageContents({super.key});
  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataSet>();
    final properties = [
      Property.pilotSteeringMode,
      Property.pilotHeadingToSteer,
      Property.pilotHeadingReference,
      Property.pilotOverride,
      Property.heading,
      Property.rudderAngle,
      Property.waypointName,
      Property.waypointId,
      Property.waypointRange,
      Property.activeWaypoint,
      Property.waypointArrival,
      Property.waypointPassed,
      Property.navigationTerminated,
    ];
    final elements = properties.map((p) => data.find(Source.network, p.name)).toList();
    return ListenableBuilder(
      listenable: Listenable.merge(elements),
      builder: (context, _) {
        Value? value(Property property) => elements[properties.indexOf(property)]?.value;
        String text(Property property) {
          final v = value(property);
          return v is SingleValue<String> && v.data.isNotEmpty ? v.data : '--';
        }

        String numeric(Property property, Dimension dimension, String format) {
          final v = value(property);
          if (v is! SingleValue<double> || !v.data.isFinite) {
            return '--';
          }
          return formattersFor(dimension)[format]!.format(v);
        }

        final heading = value(Property.heading);
        final headingFormat = heading is AugmentedBearing && heading.variation != null
            ? 'mag'
            : 'true';
        final reference = text(Property.pilotHeadingReference);
        final target = numeric(Property.pilotHeadingToSteer, Dimension.angle, 'degrees');
        final ended = text(Property.navigationTerminated);
        final active = value(Property.activeWaypoint);
        final hasWaypoint = active is SingleValue<int> && active.data == 1 && ended != 'Yes';
        final name = text(Property.waypointName);
        return PilotSimulationPane(
          simulation: data.pilotSimulation,
          received: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: () {
              final page = context.read<DataPageSpec>();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      EditPagePage(pageSpec: page, onCreate: context.read<PageSettings>().setPage),
                ),
              );
            },
            child: PilotStatusView(
              mode: text(Property.pilotSteeringMode),
              target: reference == '--' || target == '--' ? '--' : '$target°',
              targetReference: reference == '--' ? '' : '°$reference',
              heading: heading is AugmentedBearing && heading.bearing.isFinite
                  ? formattersFor(Dimension.bearing)[headingFormat]!.format(heading)
                  : '--',
              headingReference: headingFormat == 'mag' ? '°M' : '°T',
              rudder: numeric(Property.rudderAngle, Dimension.lateralAngle, 'degrees'),
              waypoint: !hasWaypoint
                  ? '--'
                  : name != '--'
                  ? name
                  : text(Property.waypointId),
              range: hasWaypoint ? numeric(Property.waypointRange, Dimension.distance, 'nm') : '--',
              arrival: ended == 'Yes' ? '--' : text(Property.waypointArrival),
              passed: ended == 'Yes' ? '--' : text(Property.waypointPassed),
              ended: ended,
              overrideStatus: text(Property.pilotOverride),
            ),
          ),
        );
      },
    );
  }
}

/// Presentation shared with the planned compact Pilot panel; no command callbacks.
class PilotStatusView extends StatelessWidget {
  final String mode, target, targetReference, heading, headingReference, rudder;
  final String waypoint, range, arrival, passed, ended, overrideStatus;
  const PilotStatusView({
    required this.mode,
    required this.target,
    required this.targetReference,
    required this.heading,
    required this.headingReference,
    required this.rudder,
    required this.waypoint,
    required this.range,
    required this.arrival,
    required this.passed,
    required this.ended,
    required this.overrideStatus,
    super.key,
  });
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 700;
        final mainHeight = math.max(260.0, constraints.maxHeight - 160);
        final primary = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _PilotReading(label: 'Reported steering mode', value: mode, size: 42),
            ),
            const SizedBox(height: 12),
            Expanded(
              flex: 2,
              child: _PilotReading(
                label: 'Target heading',
                value: target,
                units: targetReference,
                size: 96,
              ),
            ),
          ],
        );
        final details = Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: _PilotReading(label: 'Heading', value: heading, units: headingReference),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PilotReading(label: 'Rudder', value: rudder, units: '°'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: _PilotReading(label: 'Waypoint', value: waypoint, size: 32),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PilotReading(label: 'Wpt distance', value: range, units: 'nm'),
                  ),
                ],
              ),
            ),
          ],
        );
        return SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Status only • No steering commands', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                if (wide)
                  SizedBox(
                    height: mainHeight,
                    child: Row(
                      children: [
                        Expanded(child: primary),
                        const SizedBox(width: 12),
                        Expanded(child: details),
                      ],
                    ),
                  )
                else ...[
                  SizedBox(height: 260, child: primary),
                  const SizedBox(height: 12),
                  SizedBox(height: 230, child: details),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 20,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    Text('Arrival circle: $arrival'),
                    Text('Waypoint passed: $passed'),
                    Text('Navigation ended: $ended'),
                    Text('Override: $overrideStatus'),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PilotReading extends StatelessWidget {
  final String label, value, units;
  final double size;
  const _PilotReading({required this.label, required this.value, this.units = '', this.size = 64});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: theme.textTheme.titleMedium)),
                Text(units),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value, style: theme.textTheme.headlineLarge?.copyWith(fontSize: size)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
