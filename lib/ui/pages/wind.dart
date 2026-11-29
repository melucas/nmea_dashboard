// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/data_set.dart';
import 'package:nmea_dashboard/state/values.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/state/settings/page.dart';
import 'package:nmea_dashboard/state/settings/network.dart';
import 'package:nmea_dashboard/ui/forms/edit_page.dart';
import 'package:nmea_dashboard/ui/instruments/wind.dart';
import 'package:provider/provider.dart';

/// Binds the reusable instrument to the existing per-element notifications.
/// The enclosing DataTablePage retains navigation, settings, and alarm handling.
class WindPageContents extends StatelessWidget {
  const WindPageContents({super.key});

  @override
  Widget build(BuildContext context) {
    final dataSet = context.watch<DataSet>();
    final page = context.watch<DataPageSpec>();
    final response = WindDamping.fromSeconds(page.windDampingSeconds).response;
    final navigation = page.layout == 'windReadouts' ? page.navigation : null;
    final showTrueSpeed = page.windCenter == 'trueWindSpeed';
    final standard = context.select<NetworkSettings, NetworkStandard>((s) => s.protocol.standard);
    final showName = page.showWaypointName == true;
    final showBar = ['rudder', 'crossTrack'].contains(page.windBar);
    final needsNavigation = navigation != null || showName || page.windBar == 'crossTrack';
    final properties = [
      Property.apparentWindSpeed,
      Property.apparentWindAngle,
      Property.trueWindSpeed,
      Property.trueWindAngle,
      if (needsNavigation || showBar) ...[
        Property.heading,
        Property.courseOverGround,
        Property.waypointBearing,
        Property.waypointRange,
        Property.activeWaypoint,
        Property.waypointName,
        Property.crossTrackError,
        Property.rudderAngle,
      ],
    ];
    final elements = properties.map((p) => dataSet.find(Source.network, p.name)).toList();
    return ListenableBuilder(
      listenable: Listenable.merge(elements),
      builder: (context, _) {
        double? value(int index) {
          final value = elements[index]?.value;
          return value is SingleValue<double> ? value.data : null;
        }

        double? bearing(int index) {
          final value = elements[index]?.value;
          return value is AugmentedBearing ? value.bearing : null;
        }

        final heading = navigation == null ? null : bearing(4);
        final active = !needsNavigation ? null : elements[8]?.value;
        final range = !needsNavigation ? null : value(7);
        final hasWaypoint =
            active is SingleValue<int> &&
            active.data == 1 &&
            range != null &&
            range.isFinite &&
            range >= 0;
        final nameValue = needsNavigation ? elements[9]?.value : null;
        final waypointName =
            hasWaypoint && nameValue is SingleValue<String> && nameValue.data.isNotEmpty
            ? nameValue.data
            : '--';
        final cog = navigation?.showCog == true ? windRelativeBearing(bearing(5), heading) : null;
        final waypoint = navigation != null && hasWaypoint
            ? windRelativeBearing(bearing(6), heading)
            : null;
        final instrument = Padding(
          padding: const EdgeInsets.all(8),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onLongPress: () {
              final settings = context.read<PageSettings>();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EditPagePage(pageSpec: page, onCreate: settings.setPage),
                ),
              );
            },
            child: DampedWindInstrument(
              response: response,
              instrument: WindInstrument(
                showTrueSpeed: showTrueSpeed,
                trueSpeedCalculated: elements[2]?.isCalculated ?? false,
                trueAngleCalculated: elements[3]?.isCalculated ?? false,
                cogAngle: cog,
                waypointAngle: waypoint,
                apparentSpeed: value(0),
                apparentAngle: value(1),
                trueSpeed: value(2),
                trueAngle: value(3),
              ),
            ),
          ),
        );
        if (navigation == null && !showName && !showBar) {
          return instrument;
        }
        return Column(
          children: [
            Expanded(child: instrument),
            if (showName)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('WPT: $waypointName', style: Theme.of(context).textTheme.titleSmall),
                ),
              ),
            if (showBar)
              SizedBox(
                height: 64,
                child: NavigationStatusBar(
                  rudder: page.windBar == 'rudder',
                  value: page.windBar == 'rudder'
                      ? value(11)
                      : crossTrackDisplayDrift(value(10), standard),
                  fullScale: page.windBar == 'rudder' ? 50 : (page.crossTrackScaleMeters ?? 50),
                  activeNavigation: hasWaypoint,
                ),
              ),
            if (navigation != null &&
                (navigation.showCog || hasWaypoint) &&
                (heading == null || !heading.isFinite))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Navigation markers: true heading unavailable',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
          ],
        );
      },
    );
  }
}
