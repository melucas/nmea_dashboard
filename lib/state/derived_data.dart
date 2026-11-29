// Copyright Jody M Sankey 2022
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'dart:math';
import 'dart:math' as math;

import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/data_element.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/values.dart';

/// An operation that may be performed on one data element to derive another.
enum Operation {
  add('+'),
  subtract('-'),
  multiply('*');

  /// The string to display.
  final String display;

  const Operation(this.display);

  /// Applies this operation to the supplied input.
  double apply(double input, double operand) {
    switch (this) {
      case Operation.add:
        return input + operand;
      case Operation.subtract:
        return input - operand;
      case Operation.multiply:
        return input * operand;
    }
  }

  /// Applies the inverse of this operation to the supplied input.
  double reverse(double input, double operand) {
    switch (this) {
      case Operation.add:
        return input - operand;
      case Operation.subtract:
        return input + operand;
      case Operation.multiply:
        return input / operand;
    }
  }

  /// Returns an operation from its unqualified name.
  static Operation? fromString(String? name) {
    return Operation.values.asNameMap()[name];
  }
}

/// A DataElement whose value is derived from some other value via a user-specified operation
/// and operand.
class DerivedDataElement extends DataElement<SingleValue<double>, SingleValue<double>>
    with WithHistory, WithStats, WithAlarms {
  final String _name;
  final DataElement<SingleValue<double>, Value> _sourceElement;
  final NumericFormatter _formatter;
  final Operation _operation;
  final double _operand;

  DerivedDataElement(
    this._name,
    this._sourceElement,
    this._formatter,
    this._operation,
    this._operand,
  ) : super(
        '${_name}_from_${_sourceElement.id}',
        Source.derived,
        _name,
        _sourceElement.property,
        /* No staleness, source will notify on invalid */ null,
      ) {
    // Update self when the sourceElement sends a notification.
    _sourceElement.addListener(() {
      final sourceValue = _sourceElement.value;
      final sourceConverted = _formatter.toNumber(sourceValue);
      // Convert the source value to the target units and check its not null
      if (sourceConverted == null) {
        invalidateValue();
      } else {
        // Apply the operation then convert back to the native units for its
        // dimension.
        final derivedConverted = _operation.apply(sourceConverted, _operand);
        updateValue(
          BoundValue(
            Source.derived,
            _sourceElement.property,
            _formatter.fromNumber(derivedConverted),
          ),
        );
      }
    });
  }

  @override
  bool updateValue(final BoundValue<SingleValue<double>> newValue) {
    final accepted = super.updateValue(newValue);
    if (accepted && value != null) {
      addStatsValue(value!);
      addHistoryValue(value!);
      onValueChange();
    }
    return accepted;
  }

  @override
  SingleValue<double> convertValue(SingleValue<double> newValue) {
    return newValue;
  }

  @override
  String get shortName => _name;

  @override
  String get longName => _name;
}

/// A DataElement for VMG to wind, calculated from SOG and TWA.
/// TODO: If we get more of these consider moving the calculations into a different file and
/// defining a common base class.
class VmgWindCalculatedDataElement extends SingleValueDoubleConsistentDataElement {
  final DataElement<SingleValue<double>, Value> _sog;
  final DataElement<SingleValue<double>, Value> _twa;

  VmgWindCalculatedDataElement(Map<String, DataElement<Value, Value>> network)
    : _sog = network[Property.speedOverGround.name]! as DataElement<SingleValue<double>, Value>,
      _twa = network[Property.trueWindAngle.name]! as DataElement<SingleValue<double>, Value>,
      super(
        Source.computed,
        Property.vmgWind,
        /* No staleness, source will notify on invalid */ null,
      ) {
    // Update self when either sourceElement sends a notification.
    for (final element in [_sog, _twa]) {
      element.addListener(() {
        final value = _calculateValue();
        if (value == null) {
          invalidateValue();
        } else {
          updateValue(BoundValue(Source.derived, Property.vmgWind, value));
        }
      });
    }
  }

  SingleValue<double>? _calculateValue() {
    final sog = _sog.value?.data;
    final twaDeg = _twa.value?.data;
    if (sog == null || twaDeg == null) {
      return null;
    }
    final twaRad = twaDeg * math.pi / 180.0;
    // Always display VMG for wind as positive; we assume if you're headed downwind then
    // your objective is to head downwind.
    return SingleValue<double>((sog * cos(twaRad)).abs());
  }
}

/// A DataElement for VMG to waypoint, calculated from SOG, COG, and waypoint bearing.
class VmgWptCalculatedDataElement extends SingleValueDoubleConsistentDataElement {
  final DataElement<SingleValue<double>, Value> _sog;
  final BearingDataElement _cog;
  final BearingDataElement _wptBearing;

  VmgWptCalculatedDataElement(Map<String, DataElement<Value, Value>> network)
    : _sog = network[Property.speedOverGround.name]! as DataElement<SingleValue<double>, Value>,
      _cog = network[Property.courseOverGround.name]! as BearingDataElement,
      _wptBearing = network[Property.waypointBearing.name]! as BearingDataElement,
      super(
        Source.computed,
        Property.vmgWaypoint,
        /* No staleness, source will notify on invalid */ null,
      ) {
    // Update self when either sourceElement sends a notification.
    for (final element in [_sog, _cog, _wptBearing]) {
      element.addListener(() {
        final value = _calculateValue();
        if (value == null) {
          invalidateValue();
        } else {
          updateValue(BoundValue(Source.computed, Property.vmgWaypoint, value));
        }
      });
    }
  }

  SingleValue<double>? _calculateValue() {
    final sog = _sog.value?.data;
    final cog = _cog.value?.bearing;
    final wptBearing = _wptBearing.value?.bearing;
    if (sog == null || cog == null || wptBearing == null) {
      return null;
    }
    var relAngle = (cog - wptBearing) % 360.0;
    if (relAngle > 180.0) {
      relAngle = 360.0 - relAngle;
    }
    return SingleValue<double>(sog * cos(relAngle * math.pi / 180.0));
  }
}

/// Water-referenced true wind, assuming STW acts along the bow (no leeway correction).
class TrueWindSolution {
  final double speed;
  final double? angle;
  const TrueWindSolution(this.speed, this.angle);
}

/// Inputs/outputs use m/s and signed bow-relative degrees. Wind angles describe
/// where wind comes FROM. Geographic direction additionally needs true heading.
TrueWindSolution? calculateTrueWind(double? aws, double? awa, double? stw) {
  if (aws == null ||
      awa == null ||
      stw == null ||
      !aws.isFinite ||
      !awa.isFinite ||
      !stw.isFinite ||
      aws < 0 ||
      stw < 0) {
    return null;
  }
  final radians = ((awa + 180) % 360 - 180) * math.pi / 180;
  final along = aws * math.cos(radians) - stw;
  final across = aws * math.sin(radians);
  final speed = math.sqrt(along * along + across * across);
  if (!speed.isFinite) {
    return null;
  }
  // At zero true-wind speed there is no defined wind angle/direction.
  return TrueWindSolution(
    speed < 1e-9 ? 0 : speed,
    speed < 1e-9 ? null : math.atan2(across, along) * 180 / math.pi,
  );
}

/// Shares dependency notifications while keeping received values and their stale
/// timers separate from fallback calculations. Never feed calculations back into
/// the received-value cache or they could mask subsequent real measurements.
mixin TrueWindFallback<V extends Value> on DataElement<V, SingleValue<double>> {
  Map<String, DataElement>? _windInputs;
  String? _publishedWind;
  bool _publishedCalculated = false;
  final List<DataElement> _windDependencies = [];

  double? windInput(Property property) {
    final input = _windInputs?[property.name]?.value;
    return input is SingleValue<double> ? input.data : null;
  }

  TrueWindSolution? get windSolution => calculateTrueWind(
    windInput(Property.apparentWindSpeed),
    windInput(Property.apparentWindAngle),
    windInput(Property.speedThroughWater),
  );

  void bindWindInputs(Map<String, DataElement> network) {
    detachWindInputs();
    _windInputs = network;
    for (final property in [
      Property.apparentWindSpeed,
      Property.apparentWindAngle,
      Property.speedThroughWater,
      if (this.property == Property.trueWindDirection) ...[
        Property.heading,
        Property.variation,
        Property.trueWindAngle,
      ],
    ]) {
      final element = network[property.name]!;
      _windDependencies.add(element);
      element.addListener(_refreshWindFallback);
    }
    _refreshWindFallback();
  }

  void rememberWindValue() {
    _publishedWind = value?.toString();
    _publishedCalculated = isCalculated;
  }

  void recordWindFallback(V? current);

  void _refreshWindFallback() {
    final current = value;
    final calculated = isCalculated;
    if (calculated) {
      recordWindFallback(current);
    }
    if (current?.toString() == _publishedWind && calculated == _publishedCalculated) {
      return;
    }
    rememberWindValue();
    if (!calculated && current == null) {
      recordWindFallback(current);
    }
    notifyListeners();
  }

  void detachWindInputs() {
    for (final element in _windDependencies) {
      element.removeListener(_refreshWindFallback);
    }
    _windDependencies.clear();
    _windInputs = null;
  }
}

/// Selected TWS/TWA: fresh received field first, otherwise the water-wind triangle.
class TrueWindNumericDataElement extends SingleValueDoubleConsistentDataElement
    with TrueWindFallback<SingleValue<double>> {
  TrueWindNumericDataElement(super.source, super.property, super.staleness);

  SingleValue<double>? get _received {
    final received = super.value;
    return received != null &&
            received.data.isFinite &&
            (property != Property.trueWindSpeed || received.data >= 0)
        ? received
        : null;
  }

  SingleValue<double>? get _fallback {
    final solution = windSolution;
    final number = property == Property.trueWindSpeed ? solution?.speed : solution?.angle;
    return number == null ? null : SingleValue(number);
  }

  @override
  SingleValue<double>? get value => _received ?? _fallback;

  @override
  bool get isCalculated => _received == null && _fallback != null;

  @override
  bool updateValue(BoundValue<SingleValue<double>> newValue) {
    if (!newValue.value.data.isFinite ||
        (property == Property.trueWindSpeed && newValue.value.data < 0)) {
      invalidateValue();
      return false;
    }
    final calculated = isCalculated;
    final accepted = super.updateValue(newValue);
    if (accepted && calculated != isCalculated) {
      notifyListeners();
    }
    rememberWindValue();
    return accepted;
  }

  @override
  void invalidateValue() {
    super.invalidateValue();
    rememberWindValue();
  }

  @override
  void recordWindFallback(SingleValue<double>? current) {
    if (current != null) {
      addStatsValue(current);
      addHistoryValue(current);
    }
    onValueChange();
  }

  @override
  void dispose() {
    detachWindInputs();
    stalenessTimer?.cancel();
    super.dispose();
  }
}

class TrueWindDirectionDataElement extends BearingDataElement
    with TrueWindFallback<AugmentedBearing> {
  TrueWindDirectionDataElement(Source source, VariationDataElement variation, Staleness staleness)
    : super(source, variation, Property.trueWindDirection, staleness);

  AugmentedBearing? get _received {
    final received = super.value;
    return received != null && received.bearing.isFinite ? received : null;
  }

  AugmentedBearing? get _fallback {
    final angle = windInput(Property.trueWindAngle);
    final heading = _windInputs?[Property.heading.name]?.value;
    if (angle == null ||
        !angle.isFinite ||
        heading is! AugmentedBearing ||
        !heading.bearing.isFinite) {
      return null;
    }
    return AugmentedBearing((heading.bearing + angle) % 360, variation.value?.data);
  }

  @override
  AugmentedBearing? get value => _received ?? _fallback;

  @override
  bool get isCalculated => _received == null && _fallback != null;

  @override
  bool updateValue(BoundValue<SingleValue<double>> newValue) {
    if (!newValue.value.data.isFinite) {
      invalidateValue();
      return false;
    }
    final calculated = isCalculated;
    final accepted = super.updateValue(newValue);
    if (accepted && calculated != isCalculated) {
      notifyListeners();
    }
    rememberWindValue();
    return accepted;
  }

  @override
  void invalidateValue() {
    super.invalidateValue();
    rememberWindValue();
  }

  @override
  void recordWindFallback(AugmentedBearing? current) {
    if (current != null) {
      addStatsValue(current);
      addHistoryValue(current);
    }
    onValueChange();
  }

  @override
  void dispose() {
    detachWindInputs();
    stalenessTimer?.cancel();
    super.dispose();
  }
}
