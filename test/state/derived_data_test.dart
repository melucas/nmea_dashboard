// Copyright Jody M Sankey 2023
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'dart:math';

import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/data_element.dart';
import 'package:nmea_dashboard/state/derived_data.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/values.dart';
import 'package:test/test.dart';
import 'package:fake_async/fake_async.dart';

import 'utils.dart';

final _staleness = Staleness(const Duration(milliseconds: 100));
const _testName = 'Test element';
const _testSource = Source.local;

void main() {
  group('automatic true wind', () {
    late Map<String, DataElement> network;
    late TrueWindNumericDataElement speed;
    late TrueWindNumericDataElement angle;
    late TrueWindDirectionDataElement direction;
    void put(Property property, double value) {
      network[property.name]!.updateValue(
        BoundValue<SingleValue<double>>(Source.network, property, SingleValue(value)),
      );
    }

    setUp(() {
      final inputStale = Staleness(const Duration(seconds: 10));
      final receivedStale = Staleness(const Duration(seconds: 1));
      final variation = VariationDataElement(Source.network, inputStale);
      speed = TrueWindNumericDataElement(Source.network, Property.trueWindSpeed, receivedStale);
      angle = TrueWindNumericDataElement(Source.network, Property.trueWindAngle, receivedStale);
      direction = TrueWindDirectionDataElement(Source.network, variation, receivedStale);
      network = {
        for (final property in [
          Property.apparentWindSpeed,
          Property.apparentWindAngle,
          Property.speedThroughWater,
        ])
          property.name: ConsistentDataElement<SingleValue<double>>(
            Source.network,
            property,
            inputStale,
          ),
        Property.variation.name: variation,
        Property.heading.name: BearingDataElement(
          Source.network,
          variation,
          Property.heading,
          inputStale,
        ),
        Property.trueWindSpeed.name: speed,
        Property.trueWindAngle.name: angle,
        Property.trueWindDirection.name: direction,
      };
      for (final element in [speed, angle, direction]) {
        (element as CalculatedFallback).bindFallbackInputs(network);
      }
    });
    tearDown(() {
      for (final element in [speed, angle, direction]) {
        (element as CalculatedFallback).detachFallbackInputs();
      }
      for (final element in network.values) {
        element.invalidateValue();
      }
    });

    test('wind triangle handles port/starboard, headwind, downwind, wrap and calm', () {
      expect(calculateTrueWind(10, 0, 5)!.speed, closeTo(5, 1e-9));
      expect(calculateTrueWind(10, 0, 5)!.angle, 0);
      expect(calculateTrueWind(10, 180, 5)!.speed, closeTo(15, 1e-9));
      for (final sign in [-1, 1]) {
        final wind = calculateTrueWind(10, sign * 90, 5)!;
        expect(wind.speed, closeTo(sqrt(125), 1e-9));
        expect(wind.angle, closeTo(sign * 116.565051, 1e-6));
      }
      expect(calculateTrueWind(10, 270, 5)!.angle, closeTo(-116.565051, 1e-6));
      expect(calculateTrueWind(8, 45, 0)!.speed, closeTo(8, 1e-9));
      expect(calculateTrueWind(8, 45, 0)!.angle, closeTo(45, 1e-9));
      expect(calculateTrueWind(5, 0, 5)!.speed, 0);
      expect(calculateTrueWind(5, 0, 5)!.angle, isNull);
      expect(calculateTrueWind(null, 0, 5), isNull);
      expect(calculateTrueWind(10, double.nan, 5), isNull);
      expect(calculateTrueWind(-1, 0, 5), isNull);
      expect(calculateTrueWind(10, 0, -1), isNull);
      expect(calculateTrueWind(double.infinity, 0, 5), isNull);
    });

    test(
      'uses STW without heading, then calculates north-referenced direction with true heading',
      () {
        put(Property.apparentWindSpeed, 10);
        put(Property.apparentWindAngle, 90);
        expect(speed.value, isNull);
        put(Property.speedThroughWater, 5);
        expect(speed.value!.data, closeTo(sqrt(125), 1e-9));
        expect(angle.value!.data, closeTo(116.565051, 1e-6));
        expect(speed.isCalculated, isTrue);
        expect(direction.value, isNull);
        put(Property.heading, 300);
        expect(direction.value!.bearing, closeTo(56.565051, 1e-6));
        expect(direction.isCalculated, isTrue);
        network[Property.heading.name]!.invalidateValue();
        expect(direction.value, isNull);
        expect(speed.value, isNotNull);
        expect(angle.value, isNotNull);
      },
    );

    test('received fields win independently and stale/missing inputs clear only calculations', () {
      put(Property.apparentWindSpeed, 10);
      put(Property.apparentWindAngle, -90);
      put(Property.speedThroughWater, 5);
      put(Property.trueWindSpeed, 7);
      expect(speed.value!.data, 7);
      expect(speed.isCalculated, isFalse);
      expect(angle.isCalculated, isTrue);
      put(Property.trueWindAngle, -60);
      expect(angle.value!.data, -60);
      expect(angle.isCalculated, isFalse);
      speed.invalidateValue();
      expect(speed.value!.data, closeTo(sqrt(125), 1e-9));
      expect(speed.isCalculated, isTrue);
      network[Property.speedThroughWater.name]!.invalidateValue();
      expect(speed.value, isNull);
      expect(angle.value!.data, -60); // Received angle remains usable.
      angle.invalidateValue();
      expect(angle.value, isNull);
    });

    test('zero received wind remains authoritative and invalid readings use the fallback', () {
      put(Property.apparentWindSpeed, 10);
      put(Property.apparentWindAngle, 0);
      put(Property.speedThroughWater, 5);
      put(Property.trueWindSpeed, 0);
      expect(speed.value!.data, 0);
      expect(speed.isCalculated, isFalse);
      put(Property.trueWindSpeed, double.nan);
      expect(speed.value!.data, 5);
      expect(speed.isCalculated, isTrue);
      network[Property.apparentWindSpeed.name]!.invalidateValue();
      expect(speed.value, isNull);
      expect(speed.isCalculated, isFalse);
    });

    test('received data expiry returns to calculation while inputs remain fresh', () {
      fakeAsync((clock) {
        put(Property.apparentWindSpeed, 10);
        put(Property.apparentWindAngle, 0);
        put(Property.speedThroughWater, 5);
        put(Property.trueWindSpeed, 8);
        expect(speed.value!.data, 8);
        clock.elapse(const Duration(seconds: 2));
        expect(speed.value!.data, 5);
        expect(speed.isCalculated, isTrue);
        clock.elapse(const Duration(seconds: 9));
        expect(speed.value, isNull);
        expect(angle.value, isNull);
      });
    });

    test('direction can use received TWA and heading without apparent wind or STW', () {
      put(Property.trueWindAngle, -30);
      put(Property.heading, 10);
      expect(direction.value!.bearing, 340);
      put(Property.trueWindDirection, 40);
      expect(direction.value!.bearing, 40);
      expect(direction.isCalculated, isFalse);
      network[Property.heading.name]!.invalidateValue();
      expect(direction.value!.bearing, 40);
      direction.invalidateValue();
      expect(direction.value, isNull);
    });

    test('zero calculated wind has speed but no invented angle or direction', () {
      put(Property.apparentWindSpeed, 5);
      put(Property.apparentWindAngle, 0);
      put(Property.speedThroughWater, 5);
      put(Property.heading, 100);
      expect(speed.value!.data, 0);
      expect(angle.value, isNull);
      expect(direction.value, isNull);
    });
  });

  group('time to waypoint fallback', () {
    late Map<String, DataElement> network;
    late WaypointTimeDataElement time;
    void put(Property property, double value) {
      network[property.name]!.updateValue(
        BoundValue<SingleValue<double>>(Source.network, property, SingleValue(value)),
      );
    }

    void active(int value) {
      network[Property.activeWaypoint.name]!.updateValue(
        BoundValue<SingleValue<int>>(Source.network, Property.activeWaypoint, SingleValue(value)),
      );
    }

    void navigation() {
      active(1);
      put(Property.waypointRange, 1200);
      put(Property.speedOverGround, 4);
      put(Property.courseOverGround, 10);
      put(Property.waypointBearing, 10);
    }

    setUp(() {
      final stale = Staleness(const Duration(seconds: 10));
      final variation = VariationDataElement(Source.network, stale);
      time = WaypointTimeDataElement(Source.network, Staleness(const Duration(seconds: 1)));
      network = {
        Property.activeWaypoint.name: ConsistentDataElement<SingleValue<int>>(
          Source.network,
          Property.activeWaypoint,
          stale,
        ),
        for (final p in [Property.waypointRange, Property.speedOverGround])
          p.name: ConsistentDataElement<SingleValue<double>>(Source.network, p, stale),
        for (final p in [Property.courseOverGround, Property.waypointBearing])
          p.name: BearingDataElement(Source.network, variation, p, stale),
        Property.waypointTime.name: time,
      };
      time.bindFallbackInputs(network);
    });
    tearDown(() {
      time.detachFallbackInputs();
      for (final element in network.values) {
        element.invalidateValue();
      }
    });

    test('range divided by positive closing speed returns seconds with no heading requirement', () {
      navigation();
      expect(time.value!.data, closeTo(300, 1e-9));
      expect(time.isCalculated, isTrue);
      expect(time.hasCalculatedFallback, isTrue);
      expect(calculateWaypointVmg(4, 355, 5), closeTo(4 * cos(10 * pi / 180), 1e-9));
      expect(calculateWaypointTime(0, 4), 0);
    });

    test('uses received time first and restores fallback after invalidation or expiry', () {
      fakeAsync((clock) {
        navigation();
        put(Property.waypointTime, 120);
        expect(time.value!.data, 120);
        expect(time.isCalculated, isFalse);
        clock.elapse(const Duration(seconds: 2));
        expect(time.value!.data, 300);
        expect(time.isCalculated, isTrue);
        clock.elapse(const Duration(seconds: 9));
        expect(time.value, isNull);
      });
    });

    test('requires active waypoint and all fresh finite inputs', () {
      navigation();
      active(0);
      expect(time.value, isNull);
      active(1);
      expect(time.value!.data, 300);
      for (final p in [
        Property.waypointRange,
        Property.courseOverGround,
        Property.waypointBearing,
        Property.speedOverGround,
        Property.activeWaypoint,
      ]) {
        network[p.name]!.invalidateValue();
        expect(time.value, isNull);
        navigation();
      }
      put(Property.waypointRange, -1);
      expect(time.value, isNull);
      expect(calculateWaypointTime(double.nan, 4), isNull);
      expect(calculateWaypointTime(100, double.infinity), isNull);
      expect(calculateWaypointVmg(double.nan, 10, 10), isNull);
    });

    test('stationary, abeam, or sailing away has no finite time estimate', () {
      navigation();
      put(Property.speedOverGround, 0);
      expect(time.value, isNull);
      put(Property.speedOverGround, 4);
      put(Property.courseOverGround, 100);
      expect(time.value, isNull);
      put(Property.courseOverGround, 190);
      expect(time.value, isNull);
      put(Property.courseOverGround, 10);
      expect(time.value!.data, 300);
    });

    test('cancellation clears received time and it is not reused on navigation restart', () {
      fakeAsync((clock) {
        navigation();
        put(Property.waypointTime, 123);
        active(0);
        expect(time.value, isNull);
        put(Property.waypointTime, 456);
        active(1);
        expect(time.value!.data, 300);
        expect(time.isCalculated, isTrue);
        clock.elapse(const Duration(seconds: 11));
      });
    });
  });

  test('Operation.fromString should return matching value or null', () {
    expect(Operation.fromString('add'), Operation.add);
    expect(Operation.fromString('invalid'), null);
  });

  test('add operation should give correct results', () {
    expect(Operation.add.apply(3, 2), 5);
    expect(Operation.add.reverse(3, 2), 1);
  });

  test('subtract operation should give correct results', () {
    expect(Operation.subtract.apply(3, 2), 1);
    expect(Operation.subtract.reverse(3, 2), 5);
  });

  test('multiply operation should give correct results', () {
    expect(Operation.multiply.apply(3, 2), 6);
    expect(Operation.multiply.reverse(3, 2), 1.5);
  });

  test('derived data element accepts updates', () async {
    final source = ConsistentDataElement<SingleValue<double>>(
      _testSource,
      Property.depthUncalibrated,
      _staleness,
    );
    final formatter = formattersFor(Dimension.depth)['feet'] as NumericFormatter;
    final derived = DerivedDataElement(_testName, source, formatter, Operation.add, 100);

    int eventCount = 0;
    derived.addListener(() => eventCount++);

    // We should echo updates on the source and pass through notifications.
    expect(derived.value, null);
    expect(derived.shortName, _testName);
    expect(derived.longName, _testName);
    expect(derived.name, _testName);
    expect(derived.source, Source.derived);
    source.updateValue(BoundValue(_testSource, Property.depthUncalibrated, SingleValue(5)));
    expect(derived.value, ValueMatches(SingleValue((5 * metersToFeet + 100) / metersToFeet)));
    expect(eventCount, 1);

    // And go stale when our source does.
    await Future.delayed(_staleness.duration * 2);
    expect(source.value, null);
    expect(derived.value, null);
    expect(eventCount, 2);
  });

  group('VmgWindCalculatedDataElement', () {
    late ConsistentDataElement<SingleValue<double>> sog;
    late ConsistentDataElement<SingleValue<double>> twa;
    late VmgWindCalculatedDataElement vmg;

    setUp(() {
      sog = ConsistentDataElement<SingleValue<double>>(
        _testSource,
        Property.speedOverGround,
        _staleness,
      );
      twa = ConsistentDataElement<SingleValue<double>>(
        _testSource,
        Property.trueWindAngle,
        _staleness,
      );
      vmg = VmgWindCalculatedDataElement({
        Property.speedOverGround.name: sog as DataElement<Value, Value>,
        Property.trueWindAngle.name: twa as DataElement<Value, Value>,
      });
    });

    void setSog(double v) =>
        sog.updateValue(BoundValue(_testSource, Property.speedOverGround, SingleValue(v)));
    void setTwa(double v) =>
        twa.updateValue(BoundValue(_testSource, Property.trueWindAngle, SingleValue(v)));

    test('starts null', () {
      expect(vmg.value, null);
    });

    test('stays null when only SOG is set', () {
      setSog(5.0);
      expect(vmg.value, null);
    });

    test('stays null when only TWA is set', () {
      setTwa(45.0);
      expect(vmg.value, null);
    });

    test('calculates correctly heading directly into wind', () {
      setSog(5.0);
      setTwa(0.0);
      expect(vmg.value, ValueMatches(SingleValue(5.0)));
    });

    test('calculates correctly heading at an angle to wind', () {
      setSog(5.0);
      setTwa(60.0);
      expect(vmg.value, ValueMatches(SingleValue(5.0 * cos(60.0 * pi / 180.0))));
    });

    test('calculates correctly heading directly downwind', () {
      setSog(5.0);
      setTwa(180.0);
      expect(vmg.value, ValueMatches(SingleValue(5.0)));
    });

    test('calculates correctly when SOG is set after TWA', () {
      setTwa(60.0);
      setSog(5.0);
      expect(vmg.value, ValueMatches(SingleValue(5.0 * cos(60.0 * pi / 180.0))));
    });

    test('invalidates when SOG goes stale', () async {
      setSog(5.0);
      setTwa(60.0);
      expect(vmg.value, isNotNull);
      await Future.delayed(_staleness.duration * 2);
      expect(vmg.value, null);
    });
  });

  group('VmgWptCalculatedDataElement', () {
    late ConsistentDataElement<SingleValue<double>> sog;
    late BearingDataElement cog;
    late BearingDataElement wptBearing;
    late VmgWptCalculatedDataElement vmg;

    setUp(() {
      final variation = ConsistentDataElement<SingleValue<double>>(
        _testSource,
        Property.variation,
        _staleness,
      );
      sog = ConsistentDataElement<SingleValue<double>>(
        _testSource,
        Property.speedOverGround,
        _staleness,
      );
      cog = BearingDataElement(_testSource, variation, Property.courseOverGround, _staleness);
      wptBearing = BearingDataElement(_testSource, variation, Property.waypointBearing, _staleness);
      vmg = VmgWptCalculatedDataElement({
        Property.speedOverGround.name: sog as DataElement<Value, Value>,
        Property.courseOverGround.name: cog as DataElement<Value, Value>,
        Property.waypointBearing.name: wptBearing as DataElement<Value, Value>,
      });
    });

    void setSog(double v) =>
        sog.updateValue(BoundValue(_testSource, Property.speedOverGround, SingleValue(v)));
    void setCog(double v) =>
        cog.updateValue(BoundValue(_testSource, Property.courseOverGround, SingleValue(v)));
    void setWptBearing(double v) =>
        wptBearing.updateValue(BoundValue(_testSource, Property.waypointBearing, SingleValue(v)));

    test('starts null', () {
      expect(vmg.value, null);
    });

    test('stays null until all three inputs are set', () {
      setSog(5.0);
      expect(vmg.value, null);
      setCog(90.0);
      expect(vmg.value, null);
      setWptBearing(90.0);
      expect(vmg.value, isNotNull);
    });

    test('calculates correctly when heading directly toward waypoint', () {
      setSog(5.0);
      setCog(90.0);
      setWptBearing(90.0);
      expect(vmg.value, ValueMatches(SingleValue(5.0)));
    });

    test('calculates correctly when heading at 90 degrees to waypoint', () {
      setSog(5.0);
      setCog(0.0);
      setWptBearing(90.0);
      expect(vmg.value, ValueMatches(SingleValue(0.0)));
    });

    test('calculates correctly when heading away from waypoint', () {
      setSog(5.0);
      setCog(225.0);
      setWptBearing(45.0);
      expect(vmg.value, ValueMatches(SingleValue(-5.0)));
    });

    test('handles bearing wraparound correctly', () {
      setSog(5.0);
      setCog(10.0);
      setWptBearing(350.0);
      // relAngle = (10 - 350) % 360 = 20
      expect(vmg.value, ValueMatches(SingleValue(5.0 * cos(20.0 * pi / 180.0))));
    });

    test('calculates correctly when COG is set last', () {
      setSog(5.0);
      setWptBearing(240.0);
      setCog(180.0);
      expect(vmg.value, ValueMatches(SingleValue(5.0 * cos(60.0 * pi / 180.0))));
    });

    test('invalidates when inputs go stale', () async {
      setSog(5.0);
      setCog(0.0);
      setWptBearing(0.0);
      expect(vmg.value, isNotNull);
      await Future.delayed(_staleness.duration * 2);
      expect(vmg.value, null);
    });
  });
}
