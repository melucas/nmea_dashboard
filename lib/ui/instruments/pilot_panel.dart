// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/pilot_panel.dart';
import 'package:nmea_dashboard/state/pilot_simulation.dart';
import 'package:nmea_dashboard/ui/instruments/pilot_controls.dart';

/// Sits above the entire page swiper so a pinned panel never swipes with a page.
class PilotPanelHost extends StatelessWidget {
  final PilotPanelState panel;
  final PilotSimulation simulation;
  final Widget child;
  const PilotPanelHost({
    required this.panel,
    required this.simulation,
    required this.child,
    super.key,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: panel,
    builder: (context, _) => PopScope(
      canPop: !panel.isOpen || panel.docked,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && panel.isOpen && !panel.docked) {
          panel.close();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          if (panel.isOpen) ...[
            if (!panel.docked)
              ModalBarrier(
                color: Colors.black54,
                dismissible: true,
                onDismiss: panel.close,
                semanticsLabel: 'Dismiss Pilot panel',
              ),
            SafeArea(
              child: Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  width: MediaQuery.orientationOf(context) == Orientation.landscape
                      ? (MediaQuery.sizeOf(context).width -
                                MediaQuery.paddingOf(context).horizontal) *
                            3 /
                            11
                      : MediaQuery.sizeOf(context).width.clamp(0.0, 440.0).toDouble(),
                  child: Padding(
                    padding: const EdgeInsets.only(top: kToolbarHeight),
                    child: Material(
                      elevation: 16,
                      color: Theme.of(context).colorScheme.surface,
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const SizedBox(width: 12),
                              const Expanded(child: Text('Pilot')),
                              PilotLockButton(simulation: simulation),
                              IconButton(
                                tooltip: panel.docked ? 'Unpin Pilot panel' : 'Pin Pilot panel',
                                icon: Transform.rotate(
                                  angle: panel.docked ? 0 : -0.7853981633974483,
                                  child: Icon(
                                    Icons.push_pin,
                                    color: panel.docked ? Colors.yellow : Colors.grey,
                                  ),
                                ),
                                onPressed: panel.toggleDocked,
                              ),
                              IconButton(
                                tooltip: 'Close Pilot panel',
                                icon: const Icon(Icons.close),
                                onPressed: panel.close,
                              ),
                            ],
                          ),
                          Expanded(child: PilotControls(simulation: simulation, showLock: false)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
