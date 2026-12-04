// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/pilot_simulation.dart';
import 'package:nmea_dashboard/ui/instruments/pilot_controls.dart';

void main() {
  Future<void> mount(WidgetTester tester, PilotSimulation s) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: PilotSimulationHost(
          simulation: s,
          child: Scaffold(
            appBar: AppBar(title: const Text('Pilot test')),
            body: PilotControls(simulation: s),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> finish(WidgetTester tester, PilotSimulation s) async {
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  }

  void track(PilotSimulation s) {
    s.start();
    s.unlock();
    s.setAutoConfirm(false);
    s.requestMode(SimulatedPilotMode.auto);
    s.confirm(s.pending!.id);
    s.requestMode(SimulatedPilotMode.track);
    s.confirm(s.pending!.id);
  }

  testWidgets('narrow landscape panel shows controls before simulation options', (tester) async {
    final s = PilotSimulation();
    s.start();
    s.unlock();
    await mount(tester, s);
    tester.view.physicalSize = const Size(300, 600);
    await tester.pumpAndSettle();
    for (final label in ['STANDBY', 'AUTO', 'WIND', 'TRACK', '-10°', '-1°', '+1°', '+10°']) {
      final button = find.widgetWithText(OutlinedButton, label);
      expect(button.hitTestable(), findsOneWidget);
      expect(tester.getBottomRight(button).dy, lessThan(600));
    }
    expect(find.byType(PilotSimulationSwitch), findsNothing);
    await tester.ensureVisible(find.text('Simulation scenarios'));
    await tester.tap(find.text('Simulation scenarios'));
    await tester.pumpAndSettle();
    expect(find.byType(PilotSimulationSwitch), findsOneWidget);
    await tester.ensureVisible(find.byType(PilotSimulationSwitch));
    await tester.tap(
      find.descendant(of: find.byType(PilotSimulationSwitch), matching: find.byType(Switch)),
    );
    await tester.pumpAndSettle();
    expect(s.enabled, isFalse);
    expect(tester.takeException(), isNull);
    await finish(tester, s);
  });

  testWidgets('requests and replies keep mode and adjustment buttons in place', (tester) async {
    final s = PilotSimulation();
    s.start();
    s.unlock();
    s.setAutoConfirm(false);
    await mount(tester, s);
    final auto = find.widgetWithText(OutlinedButton, 'AUTO');
    final adjust = find.widgetWithText(OutlinedButton, '+1°');
    final autoPosition = tester.getTopLeft(auto);
    final adjustPosition = tester.getTopLeft(adjust);
    await tester.tap(auto);
    await tester.pump();
    expect(tester.getTopLeft(auto), autoPosition);
    expect(tester.getTopLeft(adjust), adjustPosition);
    s.confirm(s.pending!.id);
    await tester.pump();
    expect(tester.getTopLeft(auto), autoPosition);
    expect(tester.getTopLeft(adjust), adjustPosition);
    await tester.tap(adjust);
    await tester.pump();
    expect(tester.getTopLeft(adjust), adjustPosition);
    s.reject(s.pending!.id);
    await tester.pump();
    expect(tester.getTopLeft(adjust), adjustPosition);
    await finish(tester, s);
  });

  testWidgets('explicit simulation switch, lock, pending and confirmed state are separate', (
    tester,
  ) async {
    final s = PilotSimulation();
    await mount(tester, s);
    expect(find.text('SIMULATION — no commands sent'), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(s.enabled, isTrue);
    expect(s.locked, isTrue);
    expect(
      tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'AUTO')).onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Unlock Pilot controls'));
    await tester.pump();
    s.setAutoConfirm(false);
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, 'AUTO'));
    await tester.pump();
    expect(s.mode, SimulatedPilotMode.standby);
    expect(find.text('Requested: Mode AUTO'), findsOneWidget);
    await tester.tap(find.text('Confirm simulated reply'));
    await tester.pump();
    expect(s.mode, SimulatedPilotMode.auto);
    await tester.tap(find.widgetWithText(OutlinedButton, '+1°'));
    await tester.pump();
    expect(s.heading, 180);
    await tester.tap(find.text('Reject simulated reply'));
    await tester.pump();
    expect(s.heading, 180);
    expect(s.pending, isNull);
    expect(find.textContaining('confirmed state unchanged'), findsOneWidget);
    await finish(tester, s);
  });

  testWidgets('simulated turn overlay accepts only after acknowledgement and cancels cleanly', (
    tester,
  ) async {
    final s = PilotSimulation();
    track(s);
    await mount(tester, s);
    s.simulateTurn();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Simulated turn request'), findsOneWidget);
    await tester.tap(find.text('Accept turn'));
    await tester.pump();
    expect(s.heading, 180);
    expect(s.pending, isNotNull);
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('Confirm simulated reply')),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    expect(s.heading, 215);
    expect(find.byType(AlertDialog), findsNothing);
    s.simulateTurn();
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel turn'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(s.heading, 215);
    expect(s.turn, isNull);
    expect(find.text('Pilot test'), findsOneWidget);
    await finish(tester, s);
  });

  testWidgets('background locks pending requests and removes an outstanding overlay', (
    tester,
  ) async {
    final s = PilotSimulation();
    track(s);
    await mount(tester, s);
    s.simulateTurn();
    await tester.pump();
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(s.locked, isTrue);
    expect(s.turn, isNull);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    s.unlock();
    s.requestMode(SimulatedPilotMode.auto);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(s.pending, isNull);
    expect(s.mode, SimulatedPilotMode.track);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await finish(tester, s);
  });

  testWidgets('turn expiry dismisses only its own dialog; manual replies time out', (tester) async {
    final s = PilotSimulation(turnLifetime: const Duration(seconds: 2));
    track(s);
    await mount(tester, s);
    s.simulateTurn();
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Pilot test'), findsOneWidget);
    expect(s.heading, 180);
    s.requestMode(SimulatedPilotMode.auto);
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    await tester.pump();
    expect(s.pending, isNull);
    expect(s.mode, SimulatedPilotMode.track);
    expect(find.textContaining('timed out'), findsOneWidget);
    await finish(tester, s);
  });
}
