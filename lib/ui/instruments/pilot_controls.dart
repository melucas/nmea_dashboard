// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/pilot_simulation.dart';

/// A helm symbol that inherits the toolbar's size and enabled colour.
class PilotWheelIcon extends StatelessWidget {
  const PilotWheelIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return SizedBox.square(
      dimension: theme.size ?? 24,
      child: CustomPaint(painter: _PilotWheelPainter(theme.color ?? Colors.white)),
    );
  }
}

class _PilotWheelPainter extends CustomPainter {
  final Color colour;
  const _PilotWheelPainter(this.colour);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2;
    final paint = Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius / 7
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset.zero, radius * 0.63, paint);
    canvas.drawCircle(Offset.zero, radius * 0.18, paint);
    for (var spoke = 0; spoke < 8; spoke++) {
      canvas.drawLine(Offset(0, -radius * 0.18), Offset(0, -radius * 0.91), paint);
      canvas.rotate(0.7853981633974483);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PilotWheelPainter oldDelegate) => oldDelegate.colour != colour;
}

class PilotSimulationSwitch extends StatelessWidget {
  final PilotSimulation simulation;
  const PilotSimulationSwitch({required this.simulation, super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: simulation,
    builder: (context, _) => SwitchListTile(
      title: const Text('Simulate pilot controls'),
      subtitle: const Text('On this device only. No commands sent.'),
      value: simulation.enabled,
      onChanged: (value) {
        if (value) {
          simulation.start();
        } else {
          simulation.stop();
        }
      },
    ),
  );
}

/// Keeps received readings visible unless simulation is explicitly enabled.
class PilotSimulationPane extends StatelessWidget {
  final PilotSimulation simulation;
  final Widget received;
  const PilotSimulationPane({required this.simulation, required this.received, super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: simulation,
    builder: (context, _) => Column(
      children: [
        Expanded(child: simulation.enabled ? PilotControls(simulation: simulation) : received),
        if (!simulation.enabled) PilotSimulationSwitch(simulation: simulation),
      ],
    ),
  );
}

class PilotLockButton extends StatelessWidget {
  final PilotSimulation simulation;
  const PilotLockButton({required this.simulation, super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: simulation,
    builder: (context, _) => IconButton(
      tooltip: simulation.locked ? 'Unlock Pilot controls' : 'Lock Pilot controls',
      onPressed: !simulation.enabled || !simulation.connected
          ? null
          : (simulation.locked ? simulation.unlock : simulation.lock),
      icon: Icon(simulation.locked ? Icons.lock : Icons.lock_open),
      color: simulation.locked ? Colors.grey : Colors.yellow,
    ),
  );
}

/// Shared by the Pilot page and slide-out panel. No live command interface exists.
class PilotControls extends StatelessWidget {
  final PilotSimulation simulation;
  final bool showSwitch;
  final bool showLock;
  const PilotControls({
    required this.simulation,
    this.showSwitch = true,
    this.showLock = true,
    super.key,
  });
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: simulation,
    builder: (context, _) {
      final s = simulation;
      ButtonStyle colouredButton(Color colour, Size size) =>
          OutlinedButton.styleFrom(
            minimumSize: size,
            foregroundColor: colour,
            backgroundColor: colour.withValues(alpha: 0.16),
            disabledForegroundColor: colour.withValues(alpha: 0.35),
            disabledBackgroundColor: colour.withValues(alpha: 0.04),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: colour.withValues(alpha: states.contains(WidgetState.disabled) ? 0.25 : 1),
              ),
            ),
          );
      Widget modeButton(SimulatedPilotMode mode) => Expanded(
        child: OutlinedButton(
          onPressed: s.canSelectMode(mode) ? () => s.requestMode(mode) : null,
          style: switch (mode) {
            SimulatedPilotMode.wind => colouredButton(Colors.lightBlueAccent, const Size(80, 48)),
            SimulatedPilotMode.auto => colouredButton(Colors.amberAccent, const Size(80, 48)),
            _ => OutlinedButton.styleFrom(minimumSize: const Size(80, 48)),
          },
          child: Text(mode.name.toUpperCase()),
        ),
      );
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!s.enabled)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Hardware controls are not enabled. Start simulation to test the Pilot interface.',
                  ),
                )
              else ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.connected
                                    ? 'Status • simulated pilot'
                                    : 'Last confirmed state • simulated connection lost',
                                textAlign: TextAlign.center,
                              ),
                            ),
                            if (showLock) PilotLockButton(simulation: s),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.mode.name.toUpperCase(),
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 30),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.mode == SimulatedPilotMode.wind
                              ? 'Target wind angle'
                              : 'Heading setpoint',
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            s.mode == SimulatedPilotMode.wind
                                ? '${s.windAngle.toStringAsFixed(0)}°'
                                : '${s.heading.toStringAsFixed(0)}°T',
                            style: Theme.of(
                              context,
                            ).textTheme.headlineLarge?.copyWith(fontSize: 48),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    modeButton(SimulatedPilotMode.standby),
                    const SizedBox(width: 12),
                    modeButton(SimulatedPilotMode.auto),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    modeButton(SimulatedPilotMode.wind),
                    const SizedBox(width: 12),
                    modeButton(SimulatedPilotMode.track),
                  ],
                ),
                const SizedBox(height: 8),
                for (final step in [1, 10]) ...[
                  Row(
                    children: [
                      for (final delta in [-step, step]) ...[
                        if (delta > 0) const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: s.canAdjust ? () => s.adjust(delta) : null,
                            style: colouredButton(
                              delta < 0 ? Colors.redAccent : Colors.greenAccent,
                              const Size(64, 48),
                            ),
                            child: Text('${delta > 0 ? '+' : ''}$delta°'),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (step == 1) const SizedBox(height: 8),
                ],
                const SizedBox(height: 8),
                if (s.pending != null) PilotPendingRequest(simulation: s),
                Text(s.status, textAlign: TextAlign.center),
                const SizedBox(height: 8),
              ],
              if (showSwitch && !s.enabled) PilotSimulationSwitch(simulation: s),
              if (s.enabled) ...[
                ExpansionTile(
                  title: const Text('Simulation scenarios'),
                  children: [
                    if (showSwitch) PilotSimulationSwitch(simulation: s),
                    const _SimulationBanner(),
                    const SizedBox(height: 8),
                    const Text(
                      'Start Auto before Wind or Track. Adjustments change heading in Auto and wind angle in Wind. Track follows the simulated leg.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      title: const Text('Auto-confirm simulated replies'),
                      value: s.autoConfirm,
                      onChanged: s.pending == null ? s.setAutoConfirm : null,
                    ),
                    OutlinedButton(
                      onPressed: s.canSimulateTurn ? s.simulateTurn : null,
                      child: const Text('Simulate turn request'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => s.setConnected(!s.connected),
                      child: Text(
                        s.connected ? 'Lose simulated connection' : 'Restore simulated connection',
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class PilotPendingRequest extends StatelessWidget {
  final PilotSimulation simulation;
  const PilotPendingRequest({required this.simulation, super.key});
  @override
  Widget build(BuildContext context) {
    final request = simulation.pending;
    if (request == null) {
      return const SizedBox.shrink();
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text('Requested: ${request.description}'),
            const Text('Awaiting simulated reply — confirmed state has not changed'),
            if (!simulation.autoConfirm)
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => simulation.confirm(request.id),
                    child: const Text('Confirm simulated reply'),
                  ),
                  TextButton(
                    onPressed: () => simulation.reject(request.id),
                    child: const Text('Reject simulated reply'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _SimulationBanner extends StatelessWidget {
  const _SimulationBanner();
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: Colors.amber),
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Padding(
      padding: EdgeInsets.all(10),
      child: Text(
        'SIMULATION — no commands sent',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold),
      ),
    ),
  );
}

/// Application-level owner of the simulated turn dialog and background lock.
class PilotSimulationHost extends StatefulWidget {
  final PilotSimulation simulation;
  final Widget child;
  const PilotSimulationHost({required this.simulation, required this.child, super.key});
  @override
  State<PilotSimulationHost> createState() => _PilotSimulationHostState();
}

class _PilotSimulationHostState extends State<PilotSimulationHost> with WidgetsBindingObserver {
  DialogRoute<void>? _route;
  bool _scheduled = false;
  int? _shownId;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.simulation.addListener(_changed);
    _changed();
  }

  @override
  void didUpdateWidget(PilotSimulationHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.simulation != widget.simulation) {
      oldWidget.simulation.removeListener(_changed);
      widget.simulation.addListener(_changed);
      _changed();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      widget.simulation.lock();
    }
  }

  void _changed() {
    if (_scheduled || !mounted) {
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) {
        return;
      }
      final turn = widget.simulation.turn;
      if (_route != null && (turn == null || _shownId != turn.id)) {
        final route = _route!;
        _route = null;
        _shownId = null;
        if (route.isActive) {
          route.navigator?.removeRoute(route);
        }
      }
      if (turn == null || _route != null) {
        return;
      }
      final route = DialogRoute<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _PilotTurnDialog(simulation: widget.simulation, turnId: turn.id),
      );
      _route = route;
      _shownId = turn.id;
      Navigator.of(context).push(route).whenComplete(() {
        if (_route == route) {
          _route = null;
          _shownId = null;
          widget.simulation.cancelTurn(turn.id);
        }
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    widget.simulation.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PilotTurnDialog extends StatelessWidget {
  final PilotSimulation simulation;
  final int turnId;
  const _PilotTurnDialog({required this.simulation, required this.turnId});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: simulation,
    builder: (context, _) {
      final turn = simulation.turn;
      return PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Simulated turn request'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(turn?.waypoint ?? 'Request cancelled'),
                if (turn != null) Text('New heading ${turn.heading.toStringAsFixed(0)}°T'),
                const Text('Confirmed heading changes only after a simulated acknowledgement.'),
                if (simulation.locked)
                  const Text('Unlock the simulation controls before accepting a turn.'),
                if (simulation.pending != null) PilotPendingRequest(simulation: simulation),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => simulation.requestMode(SimulatedPilotMode.standby),
              child: const Text('Standby'),
            ),
            TextButton(
              onPressed: () => simulation.cancelTurn(turnId),
              child: const Text('Cancel turn'),
            ),
            FilledButton(
              onPressed: simulation.canAcceptTurn && turn?.id == turnId
                  ? () => simulation.acceptTurn(turnId)
                  : null,
              child: const Text('Accept turn'),
            ),
          ],
        ),
      );
    },
  );
}
