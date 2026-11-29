// Copyright Jody M Sankey 2025
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/values.dart';

/// The max allowed error in the time old values are removed.
/// This also sets the maximum rate at which timers will be scheduled.
const Duration _removalTolerance = Duration(milliseconds: 500);

/// A optionally present statistic tracking statistics of some property over a
/// time window. Only present when one or more change notifiers are connected.
class OptionalStats<V extends Value> with ChangeNotifier {
  /// The interval that we store over.
  final StatsInterval interval;

  /// A unique identifier for the data being tracked.
  final String dataId;

  /// The history, populated while this object has a manager and listeners.
  Stats<V>? _inner;

  OptionalStats(this.interval, this.dataId);

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (hasListeners && _inner == null) {
      _inner = Stats(interval, dataId);
      _inner!.addListener(() => notifyListeners());
    }
  }

  // Don't actually remove the inner stats when the last listener is
  // removed - often its only a resize/redraw before immediately adding a new
  // listener and we don't want to disrupt the recording of stats for this.
  // Not removing means we use a bit more memory than strictly necessary if
  // the user removes a stats cell, until the next restart.

  /// Adds a new value into the history.
  void addValue(V newValue) {
    _inner?.addValue(newValue);
  }

  Stats? get inner => _inner;
}

/// A statistic tracking mean, minimum, and maximum of some property over a time window.
class Stats<V extends Value> with ChangeNotifier {
  /// The interval that we store over.
  final StatsInterval interval;

  /// A unique identifier for the data being tracked.
  final String dataId;

  /// The times of values added into the accumulator.
  final Queue<DateTime> _expiries;

  /// A class to accumulate data over an interval.
  final ValueAccumulator<V> _accumulator;

  /// A timer to remove the next expiring value.
  Timer? _timer;

  Stats(this.interval, this.dataId)
    : _expiries = Queue(),
      _accumulator = ValueAccumulator.forType(V) as ValueAccumulator<V>;

  /// Adds a new value into the statistics.
  void addValue(final V newValue) {
    final now = clock.now();
    final expiry = now.add(interval.duration);
    _expiries.add(expiry);
    _accumulator.add(newValue);
    // Only add an expiry timer if we don't already have one running.
    _timer ??= Timer(interval.duration, () => _handleTimer());
    notifyListeners();
  }

  /// Handles a timer to remove a value, always starting a new timer if there are values
  /// remaining to expire.
  void _handleTimer() {
    final now = clock.now();
    bool removedEntries = false;
    // Don't rely on this timer having fired at the correct time. Always remove everying that
    // has expired or is close to expiry.
    while (_expiries.isNotEmpty && _expiries.first.isBefore(now.add(_removalTolerance))) {
      _expiries.removeFirst();
      _accumulator.removeFirst();
      removedEntries = true;
    }
    // And add the next timer if there is still more stuff to expire.
    if (_expiries.isEmpty) {
      _timer = null;
    } else {
      _timer = Timer(_expiries.first.difference(now), () => _handleTimer());
    }
    // Notify listeners if anything changed.
    if (removedEntries) {
      notifyListeners();
    }
  }

  /// The average value over the window, if it exists
  V? get mean => _accumulator.mean();

  /// The minimum value over the window, if it exists
  V? get min => _accumulator.min();

  /// The maximum value over the window, if it exists
  V? get max => _accumulator.max();

  /// The most recent value in the window, if it exists
  V? get last => _accumulator.last();
}

/// Time-based display smoothing. It owns no source data, timer or alarm state.
class DampedDisplayValue {
  final bool angular;
  final double tolerance;
  double? _value;
  double? _target;

  DampedDisplayValue({this.angular = false, this.tolerance = 0.001});

  double? get value => _value;
  bool get settled => _value == _target;

  double _normalize(double value) => angular ? (value + 180) % 360 - 180 : value;
  double _difference(double target, double current) =>
      angular ? (target - current + 180) % 360 - 180 : target - current;

  /// Missing/stale fields and first valid readings change immediately.
  void setTarget(double? sample, {bool reset = false}) {
    _target = sample != null && sample.isFinite ? _normalize(sample) : null;
    if (reset ||
        _target == null ||
        _value == null ||
        _difference(_target!, _value!).abs() <= tolerance) {
      _value = _target;
    }
  }

  void advance(Duration elapsed, Duration response) {
    if (_target == null || _value == null) {
      return;
    }
    if (response <= Duration.zero) {
      _value = _target;
      return;
    }
    if (elapsed <= Duration.zero) {
      return;
    }
    final alpha = 1 - math.exp(-elapsed.inMicroseconds / response.inMicroseconds);
    final difference = _difference(_target!, _value!);
    _value = _normalize(_value! + difference * alpha);
    if (_difference(_target!, _value!).abs() <= tolerance) {
      _value = _target;
    }
  }
}
