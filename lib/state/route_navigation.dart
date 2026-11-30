// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/data_element.dart';
import 'package:nmea_dashboard/state/values.dart';

/// Static route metadata, separate from the freshness of current navigation.
class RouteWaypoint {
  final String name;
  final DoubleValue<double>? position;
  const RouteWaypoint(this.name, this.position);
}

class RouteDefinition {
  final String source;
  final String name;
  final bool working;
  final List<RouteWaypoint> waypoints;

  RouteDefinition(this.source, this.name, List<RouteWaypoint> waypoints, {this.working = false})
    : waypoints = List.unmodifiable(waypoints);

  String get key => '$source/$name';
}

double routeLegDistance(DoubleValue<double> a, DoubleValue<double> b) {
  final lat1 = a.first * math.pi / 180;
  final lat2 = b.first * math.pi / 180;
  final dLat = lat2 - lat1;
  final dLon = (b.second - a.second) * math.pi / 180;
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLon / 2), 2);
  return 2 * 6371008.8 * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
}

/// Matches a complete received route to the fresh active waypoint. Route
/// geometry is static; range, waypoint validity and SOG must remain fresh.
class RouteNavigation extends ChangeNotifier {
  final Map<String, DataElement> _network;
  final Map<String, RouteDefinition> _routes = {};
  final List<DataElement> _dependencies = [];
  String? _published;

  RouteNavigation(this._network) {
    for (final property in [
      Property.activeWaypoint,
      Property.waypointName,
      Property.waypointRange,
      Property.speedOverGround,
    ]) {
      final element = _network[property.name];
      if (element != null) {
        _dependencies.add(element);
        element.addListener(_refresh);
      }
    }
  }

  void updateDefinition(RouteDefinition definition) {
    if (!_routes.containsKey(definition.key) && _routes.length >= 32) {
      _routes.remove(_routes.keys.first);
    }
    if (definition.waypoints.isEmpty) {
      _routes.remove(definition.key);
    } else {
      _routes[definition.key] = definition;
    }
    _refresh();
  }

  void clearRoutes() {
    _routes.clear();
    _refresh();
  }

  String? get waypointName {
    final active = _network[Property.activeWaypoint.name]?.value;
    final name = _network[Property.waypointName.name]?.value;
    return active is SingleValue<int> &&
            active.data == 1 &&
            name is SingleValue<String> &&
            name.data.isNotEmpty
        ? name.data
        : null;
  }

  (RouteDefinition, int)? get _selected {
    final name = waypointName;
    if (name == null) {
      return null;
    }
    final candidates = <(RouteDefinition, int)>[];
    for (final route in _routes.values) {
      final indices = [
        for (int i = 0; i < route.waypoints.length; i++)
          if (route.waypoints[i].name == name) i,
      ];
      // A working route explicitly identifies its second point as active.
      if (route.working) {
        if (route.waypoints.length > 1 && route.waypoints[1].name == name) {
          candidates.add((route, 1));
        }
      } else if (indices.length == 1) {
        candidates.add((route, indices.single));
      }
    }
    final working = candidates.where((entry) => entry.$1.working).toList();
    final matches = working.isNotEmpty ? working : candidates;
    return matches.length == 1 ? matches.single : null;
  }

  String? get routeName => _selected?.$1.name;
  String? get combinedName =>
      waypointName == null ? null : '${routeName ?? "Route n/a"}\n$waypointName';

  double? get remainingRange {
    final selected = _selected;
    final range = _network[Property.waypointRange.name]?.value;
    if (selected == null ||
        range is! SingleValue<double> ||
        !range.data.isFinite ||
        range.data < 0) {
      return null;
    }
    double total = range.data;
    final points = selected.$1.waypoints;
    for (int i = selected.$2; i + 1 < points.length; i++) {
      final a = points[i].position;
      final b = points[i + 1].position;
      if (a == null || b == null) {
        return null;
      }
      total += routeLegDistance(a, b);
    }
    return total.isFinite ? total : null;
  }

  double? get remainingTime {
    final distance = remainingRange;
    final speed = _network[Property.speedOverGround.name]?.value;
    if (distance == null ||
        speed is! SingleValue<double> ||
        !speed.data.isFinite ||
        speed.data <= 0.05) {
      return null;
    }
    return distance / speed.data;
  }

  void _refresh() {
    final signature = '$routeName/$combinedName/$remainingRange/$remainingTime';
    if (signature != _published) {
      _published = signature;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final element in _dependencies) {
      element.removeListener(_refresh);
    }
    super.dispose();
  }
}

class RouteTextDataElement extends ConsistentDataElement<SingleValue<String>> {
  final RouteNavigation _route;
  RouteTextDataElement(this._route, Property property) : super(Source.computed, property, null) {
    _route.addListener(_refresh);
    _refresh();
  }

  void _refresh() {
    final text = property == Property.routeName ? _route.routeName : _route.combinedName;
    if (text == null) {
      invalidateValue();
    } else {
      updateValue(BoundValue<SingleValue<String>>(Source.computed, property, SingleValue(text)));
    }
  }

  @override
  void dispose() {
    _route.removeListener(_refresh);
    super.dispose();
  }
}

class RouteNumericDataElement extends SingleValueDoubleConsistentDataElement {
  final RouteNavigation _route;
  RouteNumericDataElement(this._route, Property property) : super(Source.computed, property, null) {
    _route.addListener(_refresh);
    _refresh();
  }

  @override
  bool get isCalculated => value != null;

  void _refresh() {
    final number = property == Property.routeRange ? _route.remainingRange : _route.remainingTime;
    if (number == null) {
      invalidateValue();
    } else {
      updateValue(BoundValue<SingleValue<double>>(Source.computed, property, SingleValue(number)));
    }
  }

  @override
  void dispose() {
    _route.removeListener(_refresh);
    super.dispose();
  }
}
