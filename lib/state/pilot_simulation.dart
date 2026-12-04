// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'dart:async';
import 'package:flutter/foundation.dart';

enum SimulatedPilotMode { standby, auto, wind, track }

class SimulatedPilotRequest {
  final int id;
  final String description;
  final SimulatedPilotMode mode;
  final double heading, windAngle;
  final int? turnId;
  const SimulatedPilotRequest(
    this.id,
    this.description,
    this.mode,
    this.heading,
    this.windAngle, {
    this.turnId,
  });
}

class SimulatedPilotTurn {
  final int id;
  final String waypoint;
  final double heading;
  const SimulatedPilotTurn(this.id, this.waypoint, this.heading);
}

/// Session-only test state. Deliberately has no transport or DataElement references.
class PilotSimulation extends ChangeNotifier {
  final Duration replyDelay, requestTimeout, turnLifetime;
  PilotSimulation({
    this.replyDelay = const Duration(milliseconds: 750),
    this.requestTimeout = const Duration(seconds: 8),
    this.turnLifetime = const Duration(seconds: 30),
  });
  bool _enabled = false, _locked = true, _connected = true, _autoConfirm = true;
  bool _disposed = false;
  int _sequence = 0;
  Timer? _replyTimer, _timeoutTimer, _turnTimer;
  SimulatedPilotMode _mode = SimulatedPilotMode.standby;
  double _heading = 180, _windAngle = 45;
  SimulatedPilotRequest? _pending;
  SimulatedPilotTurn? _turn;
  String _status = 'Simulation is off';

  bool get enabled => _enabled;
  bool get locked => _locked;
  bool get connected => _connected;
  bool get autoConfirm => _autoConfirm;
  SimulatedPilotMode get mode => _mode;
  double get heading => _heading;
  double get windAngle => _windAngle;
  SimulatedPilotRequest? get pending => _pending;
  SimulatedPilotTurn? get turn => _turn;
  String get status => _status;
  bool get canRequest => _enabled && !_locked && _connected && _pending == null && _turn == null;
  bool get canAdjust =>
      canRequest && (_mode == SimulatedPilotMode.auto || _mode == SimulatedPilotMode.wind);
  bool get canSimulateTurn =>
      _enabled &&
      _connected &&
      _mode == SimulatedPilotMode.track &&
      _pending == null &&
      _turn == null;
  bool get canAcceptTurn => _enabled && !_locked && _connected && _pending == null && _turn != null;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _clearTurn() {
    _turnTimer?.cancel();
    _turnTimer = null;
    _turn = null;
  }

  void _cancelPending() {
    _replyTimer?.cancel();
    _timeoutTimer?.cancel();
    _replyTimer = null;
    _timeoutTimer = null;
    _pending = null;
  }

  void start() {
    if (_disposed || _enabled) {
      return;
    }
    _cancelPending();
    _clearTurn();
    _enabled = true;
    _locked = true;
    _connected = true;
    _autoConfirm = true;
    _mode = SimulatedPilotMode.standby;
    _heading = 180;
    _windAngle = 45;
    _status = 'Simulated pilot ready; controls locked';
    _notify();
  }

  void stop() {
    if (_disposed || !_enabled) {
      return;
    }
    _cancelPending();
    _clearTurn();
    _enabled = false;
    _locked = true;
    _status = 'Simulation is off';
    _notify();
  }

  void lock() {
    if (!_enabled || (_locked && _pending == null && _turn == null)) {
      return;
    }
    _cancelPending();
    _clearTurn();
    _locked = true;
    _status = 'Locked; pending simulated actions cancelled';
    _notify();
  }

  void unlock() {
    if (!_enabled || !_connected || !_locked) {
      return;
    }
    _locked = false;
    _status = 'Simulation controls unlocked';
    _notify();
  }

  void setAutoConfirm(bool value) {
    if (!_enabled || _pending != null) {
      return;
    }
    _autoConfirm = value;
    _notify();
  }

  bool canSelectMode(SimulatedPilotMode value) {
    if (!_enabled || !_connected) {
      return false;
    }
    if (value == SimulatedPilotMode.standby) {
      return true;
    }
    return canRequest && (value == SimulatedPilotMode.auto || _mode != SimulatedPilotMode.standby);
  }

  bool requestMode(SimulatedPilotMode value) {
    if (!canSelectMode(value)) {
      return false;
    }
    if (value == SimulatedPilotMode.standby) {
      _cancelPending();
      _clearTurn();
    }
    return _request('Mode ${value.name.toUpperCase()}', value, _heading, _windAngle);
  }

  bool adjust(int degrees) {
    if (!canAdjust || ![-10, -1, 1, 10].contains(degrees)) {
      return false;
    }
    final heading = _mode == SimulatedPilotMode.auto ? (_heading + degrees) % 360 : _heading;
    final angle = _mode == SimulatedPilotMode.wind
        ? (_windAngle + degrees).clamp(-179.0, 179.0).toDouble()
        : _windAngle;
    return _request(
      '${_mode == SimulatedPilotMode.wind ? 'Wind angle' : 'Heading'} ${degrees > 0 ? '+' : ''}$degrees°',
      _mode,
      heading,
      angle,
    );
  }

  bool _request(
    String description,
    SimulatedPilotMode mode,
    double heading,
    double windAngle, {
    int? turnId,
  }) {
    if (_disposed || !_enabled || !_connected || _pending != null) {
      return false;
    }
    final request = SimulatedPilotRequest(
      ++_sequence,
      description,
      mode,
      heading,
      windAngle,
      turnId: turnId,
    );
    _pending = request;
    _status = 'Awaiting simulated reply';
    if (_autoConfirm) {
      _replyTimer = Timer(replyDelay, () => confirm(request.id));
    }
    _timeoutTimer = Timer(requestTimeout, () => _fail(request.id, 'Simulated request timed out'));
    _notify();
    return true;
  }

  bool confirm(int id) {
    final request = _pending;
    if (_disposed || !_enabled || !_connected || request == null || request.id != id) {
      return false;
    }
    if (_locked && request.mode != SimulatedPilotMode.standby) {
      return false;
    }
    if (request.turnId != null && _turn?.id != request.turnId) {
      return false;
    }
    _mode = request.mode;
    _heading = request.heading;
    _windAngle = request.windAngle;
    if (request.turnId != null) {
      _clearTurn();
    }
    _cancelPending();
    _status = 'Confirmed by simulated pilot';
    _notify();
    return true;
  }

  void _fail(int id, String message) {
    if (_pending?.id != id) {
      return;
    }
    if (_pending?.turnId != null) {
      _clearTurn();
    }
    _cancelPending();
    _status = '$message; confirmed state unchanged';
    _notify();
  }

  void reject(int id) => _fail(id, 'Simulated pilot rejected request');
  void setConnected(bool value) {
    if (!_enabled || _connected == value) {
      return;
    }
    _cancelPending();
    _clearTurn();
    _connected = value;
    _locked = true;
    _status = value
        ? 'Simulated connection restored; unlock to continue'
        : 'Simulated connection lost; actions cancelled';
    _notify();
  }

  bool simulateTurn() {
    if (!canSimulateTurn) {
      return false;
    }
    _turn = SimulatedPilotTurn(++_sequence, 'Simulated waypoint 2', (_heading + 35) % 360);
    final id = _turn!.id;
    _turnTimer = Timer(turnLifetime, () {
      if (_turn?.id != id) {
        return;
      }
      if (_pending?.turnId == id) {
        _cancelPending();
      }
      _clearTurn();
      _status = 'Simulated turn request expired; heading unchanged';
      _notify();
    });
    _status = 'Simulated pilot requests a turn';
    _notify();
    return true;
  }

  bool acceptTurn(int id) {
    if (!canAcceptTurn || _turn?.id != id) {
      return false;
    }
    return _request(
      'Accept turn to ${_turn!.waypoint}',
      _mode,
      _turn!.heading,
      _windAngle,
      turnId: id,
    );
  }

  void cancelTurn(int id) {
    if (_turn?.id != id) {
      return;
    }
    if (_pending?.turnId == id) {
      _cancelPending();
    }
    _clearTurn();
    _status = 'Simulated turn cancelled; heading unchanged';
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _enabled = false;
    _locked = true;
    _cancelPending();
    _clearTurn();
    super.dispose();
  }
}
