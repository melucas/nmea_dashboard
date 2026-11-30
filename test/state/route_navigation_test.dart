// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'package:fake_async/fake_async.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/data_element.dart';
import 'package:nmea_dashboard/state/parsing/0183/common.dart';
import 'package:nmea_dashboard/state/parsing/validators.dart';
import 'package:nmea_dashboard/state/route_navigation.dart';
import 'package:nmea_dashboard/state/values.dart';
import 'package:test/test.dart';

void main() {
  late Map<String, DataElement> inputs;
  late RouteNavigation navigation;
  void put<T>(Property property, T value) {
    inputs[property.name]!.updateValue(
      BoundValue<SingleValue<T>>(Source.network, property, SingleValue<T>(value)),
    );
  }

  setUp(() {
    inputs = {
      for (final property in [
        Property.activeWaypoint,
        Property.waypointName,
        Property.waypointRange,
        Property.speedOverGround,
      ])
        property.name: ConsistentDataElement.newForProperty(
          Source.network,
          property,
          Staleness(const Duration(seconds: 10)),
        ),
    };
    navigation = RouteNavigation(inputs);
  });
  tearDown(() {
    navigation.dispose();
    for (final element in inputs.values) {
      element.invalidateValue();
      element.dispose();
    }
  });

  RouteDefinition route(String name, {bool missing = false, bool working = false}) =>
      RouteDefinition('GP', name, [
        RouteWaypoint('A', DoubleValue(0.0, 0.0)),
        RouteWaypoint('B', DoubleValue(0.0, 1.0)),
        RouteWaypoint('C', missing ? null : DoubleValue(0.0, 2.0)),
      ], working: working);

  void activate() {
    put(Property.waypointName, 'B');
    put(Property.waypointRange, 1000.0);
    put(Property.speedOverGround, 5.0);
    put(Property.activeWaypoint, 1);
  }

  test('remaining route uses current range plus future legs, with calculated indicators', () {
    navigation.updateDefinition(route('To Wingfield'));
    activate();
    final distance = RouteNumericDataElement(navigation, Property.routeRange);
    final time = RouteNumericDataElement(navigation, Property.routeTime);
    final name = RouteTextDataElement(navigation, Property.routeWaypointName);
    expect(navigation.remainingRange, closeTo(112195.08, 0.1));
    expect(navigation.remainingTime, closeTo(22439.016, 0.1));
    expect(distance.isCalculated, isTrue);
    expect(time.isCalculated, isTrue);
    expect(name.value!.data, 'To Wingfield\nB');
    put(Property.activeWaypoint, 0);
    expect(distance.value, isNull);
    expect(time.value, isNull);
    expect(name.value, isNull);
    distance.dispose();
    time.dispose();
    name.dispose();
  });

  test('missing coordinates and zero speed never produce a route time', () {
    navigation.updateDefinition(route('Incomplete', missing: true));
    activate();
    expect(navigation.routeName, 'Incomplete');
    expect(navigation.remainingRange, isNull);
    navigation.updateDefinition(route('Incomplete'));
    expect(navigation.remainingRange, isNotNull);
    put(Property.speedOverGround, 0.0);
    expect(navigation.remainingTime, isNull);
    expect(navigation.remainingRange, isNotNull);
  });

  test('ambiguous complete routes are unavailable; a matching working route is explicit', () {
    navigation.updateDefinition(route('First'));
    navigation.updateDefinition(route('Second'));
    activate();
    expect(navigation.routeName, isNull);
    navigation.updateDefinition(route('Working', working: true));
    expect(navigation.routeName, 'Working');
    navigation.clearRoutes();
    expect(navigation.remainingRange, isNull);
    expect(navigation.combinedName, 'Route n/a\nB');
  });

  test('stale navigation clears computed route readings', () {
    fakeAsync((async) {
      navigation.updateDefinition(route('Test'));
      activate();
      final time = RouteNumericDataElement(navigation, Property.routeTime);
      expect(time.value, isNotNull);
      async.elapse(const Duration(seconds: 11));
      expect(time.value, isNull);
      expect(navigation.routeName, isNull);
      time.dispose();
    });
  });

  test('final waypoint needs no future geometry; repeated names are ambiguous', () {
    activate();
    navigation.updateDefinition(RouteDefinition('GP', 'Last', [const RouteWaypoint('B', null)]));
    expect(navigation.remainingRange, 1000);
    navigation.updateDefinition(
      RouteDefinition('GP', 'Last', [
        const RouteWaypoint('B', null),
        const RouteWaypoint('B', null),
      ]),
    );
    expect(navigation.remainingRange, isNull);
  });

  test('RTE fragments assemble in order and WPL updates fill geometry', () {
    final parser = Nmea0183Parser(onRouteDefinition: navigation.updateDefinition);
    void parse(String type, String payload, [String sender = 'GP']) {
      expect(parser.parse(ValidatedMessage(type, sender, payload)), isEmpty);
    }

    activate();
    parse('RTE', '2,2,c,To Wingfield,C');
    expect(navigation.routeName, isNull);
    parse('RTE', '2,1,c,To Wingfield,A,B');
    expect(navigation.routeName, 'To Wingfield');
    expect(navigation.remainingRange, isNull);
    parse('WPL', '0000.000,N,00100.000,E,B');
    parse('WPL', '0000.000,N,00200.000,E,C', 'II');
    expect(navigation.remainingRange, isNull);
    parse('WPL', '0000.000,N,00200.000,E,C');
    expect(navigation.remainingRange, closeTo(112195.08, 0.1));
    parse('RTE', '2,1,c,To Wingfield,A,B');
    expect(navigation.routeName, 'To Wingfield');
    parse('RTE', '2,2,c,To Wingfield,C');
    expect(navigation.routeName, 'To Wingfield');
    parse('RTE', '2,1,c,To Wingfield,A,B');
    parse('RTE', '2,2,c,To Wingfield,Other');
    expect(navigation.remainingRange, isNull);
    parser.resetRoutes();
    expect(navigation.routeName, isNull);
    parse('RTE', '1,1,c,To Wingfield,B');
    expect(navigation.routeName, 'To Wingfield');
    // New parser instances must not reuse another connection's metadata.
    Nmea0183Parser(
      onRouteDefinition: navigation.updateDefinition,
    ).parse(ValidatedMessage('RTE', 'GP', '2,1,c,To Wingfield,A,B'));
    expect(navigation.routeName, isNull);
  });

  test('renamed route from the same sender replaces its identical cached path', () {
    final parser = Nmea0183Parser(onRouteDefinition: navigation.updateDefinition);
    void parse(String type, String payload, [String sender = 'GP']) {
      parser.parse(ValidatedMessage(type, sender, payload));
    }

    activate();
    parse('WPL', '0000.000,N,00100.000,E,B');
    parse('WPL', '0000.000,N,00200.000,E,C');
    parse('RTE', '2,1,c,SIM,A,B');
    parse('RTE', '2,2,c,SIM,C');
    expect(navigation.routeName, 'SIM');
    final distance = navigation.remainingRange;
    parse('RTE', '2,1,c,To Wingfield,A,B');
    expect(navigation.routeName, 'SIM');
    parse('RTE', '2,2,c,To Wingfield,C');
    expect(navigation.routeName, 'To Wingfield');
    expect(navigation.remainingRange, distance);
    expect(navigation.remainingTime, isNotNull);
    // A WPL refresh must not resurrect the retired alias.
    parse('WPL', '0000.000,N,00200.000,E,C');
    expect(navigation.routeName, 'To Wingfield');
    // A genuinely different path sharing the target remains ambiguous.
    parse('RTE', '1,1,c,Another,A,B,D');
    expect(navigation.routeName, isNull);
  });

  test('malformed metadata is rejected, including invalid coordinate minutes', () {
    final parser = Nmea0183Parser();
    for (final payload in ['0,1,c,R,A', '2,3,c,R,A', '1,1,x,R,A', '1,1,c,,A', '1,1,c,R,']) {
      expect(() => parser.parse(ValidatedMessage('RTE', 'GP', payload)), throwsFormatException);
    }
    for (final payload in [
      '4560.000,N,08000.000,W,B',
      '9100.000,N,08000.000,W,B',
      '4500.000,N,18100.000,W,B',
      '4500.000,N,08000.000,W,',
    ]) {
      expect(() => parser.parse(ValidatedMessage('WPL', 'GP', payload)), throwsFormatException);
    }
    parser.parse(ValidatedMessage('RTE', 'GP', '3,2,c,R,B'));
    expect(
      () => parser.parse(ValidatedMessage('RTE', 'GP', '3,2,c,R,Other')),
      throwsFormatException,
    );
  });
}
