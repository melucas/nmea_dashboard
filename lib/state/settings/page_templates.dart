// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:nmea_dashboard/state/settings/specs.dart';

/// Each template creates independent, locally editable page and cell keys.
enum PageTemplate {
  wind('Wind', 'Wind dial with apparent wind speed'),
  multiWind('Speed/depth + Wind', 'Large boat speed, depth and wind dial'),
  sailing('Sailing', 'Wind with boat speed, depth, heading and wind readings'),
  navigation('Navigation', 'Wind with course, position and available waypoint readings'),
  routeNavigation('Route Navigation', 'Wind with route, waypoint and boat readings'),
  pilot('Pilot', 'Received pilot steering mode, target heading and navigation status');

  final String title;
  final String description;
  const PageTemplate(this.title, this.description);

  DataPageSpec createPage() {
    DataCellSpec cell(String element, String format, {String source = 'network'}) {
      return DataCellSpec(source, element, 'current', format);
    }

    switch (this) {
      case PageTemplate.pilot:
        return DataPageSpec(title, [], layout: 'pilot');
      case PageTemplate.wind:
        return DataPageSpec(title, [], layout: 'wind');
      case PageTemplate.multiWind:
        return DataPageSpec(title, [], layout: 'multiWind', multiWind: const MultiWindSpec());
      case PageTemplate.sailing:
        return DataPageSpec(
          title,
          [],
          layout: 'windReadouts',
          windBar: 'rudder',
          windCells: [
            cell('speedThroughWater', 'knots'),
            cell('depthUncalibrated', 'meters'),
            cell('heading', 'mag'),
            cell('speedOverGround', 'knots'),
            cell('trueWindSpeed', 'knots'),
            cell('apparentWindAngle', 'degrees'),
            cell('trueWindAngle', 'degrees'),
            cell('vmgWind', 'knots2dp', source: 'computed'),
          ],
        );
      case PageTemplate.navigation:
        return DataPageSpec(
          title,
          [],
          layout: 'windReadouts',
          navigation: const NavigationSpec(),
          windBar: 'crossTrack',
          crossTrackScaleMeters: 50,
          windCells: [
            cell('speedOverGround', 'knots'),
            cell('courseOverGround', 'true'),
            cell('heading', 'mag'),
            cell('depthUncalibrated', 'meters'),
            cell('waypointRange', 'nm'),
            cell('waypointBearing', 'true'),
            cell('waypointName', 'text'),
            cell('gpsPosition', 'degMin'),
          ],
        );
      case PageTemplate.routeNavigation:
        return DataPageSpec(
          title,
          [],
          layout: 'windReadouts',
          navigation: const NavigationSpec(),
          windBar: 'crossTrack',
          crossTrackScaleMeters: 50,
          windLeftRows: 6,
          windCells: [
            cell('routeName', 'text', source: 'computed'),
            cell('routeTime', 'hoursMinutes', source: 'computed'),
            cell('routeRange', 'nm', source: 'computed'),
            cell('waypointName', 'text'),
            cell('speedOverGround', 'knots'),
            cell('courseOverGround', 'true'),
            cell('heading', 'mag'),
            cell('depthUncalibrated', 'meters'),
            cell('waypointTime', 'hoursMinutes'),
            cell('waypointRange', 'nm'),
          ],
        );
    }
  }
}
