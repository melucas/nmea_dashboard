// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/pilot_panel.dart';
import 'package:nmea_dashboard/state/pilot_simulation.dart';
import 'package:nmea_dashboard/ui/instruments/pilot_panel.dart';
import 'package:nmea_dashboard/ui/instrument_page_view.dart';

void main() {
  testWidgets('pin keeps the overlay stationary while uncovered pages remain interactive', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final panel = PilotPanelState();
    final simulation = PilotSimulation();
    final pages = PageController();
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PilotPanelHost(
          panel: panel,
          simulation: simulation,
          child: InstrumentPageView(
            controller: pages,
            children: [
              for (final name in ['First page', 'Second page'])
                Scaffold(
                  body: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () {
                        taps++;
                      },
                      child: Text(name),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    expect(find.byTooltip('Close Pilot panel'), findsNothing);
    panel.open();
    await tester.pumpAndSettle();
    // An unpinned panel blocks the page, and an outside tap dismisses it.
    await tester.tap(find.text('First page'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(taps, 0);
    expect(panel.isOpen, isFalse);
    panel.open();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pin Pilot panel'));
    await tester.pumpAndSettle();
    final position = tester.getRect(find.byTooltip('Close Pilot panel'));
    await tester.tap(find.text('First page'));
    expect(taps, 1);
    await tester.dragFrom(const Offset(700, 350), const Offset(-650, 0));
    await tester.pumpAndSettle();
    expect(pages.page, 1);
    expect(panel.docked, isTrue);
    expect(tester.getRect(find.byTooltip('Close Pilot panel')), position);
    await tester.tap(find.text('Second page'));
    expect(taps, 2);
    // Swiping within the panel must not reach the page swiper.
    await tester.dragFrom(const Offset(1100, 200), const Offset(150, 0));
    await tester.pumpAndSettle();
    expect(pages.page, 1);
    await tester.tap(find.byTooltip('Unpin Pilot panel'));
    await tester.pumpAndSettle();
    expect(panel.docked, isFalse);
    expect(panel.isOpen, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(panel.isOpen, isFalse);
    panel.open();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pin Pilot panel'));
    await tester.pump();
    await tester.tap(find.byTooltip('Close Pilot panel'));
    await tester.pumpAndSettle();
    expect(panel.isOpen, isFalse);
    expect(panel.docked, isFalse);
    expect(simulation.enabled, isFalse);
    expect(PilotPanelState().isOpen, isFalse);
    await tester.pumpWidget(const SizedBox());
    pages.dispose();
    panel.dispose();
    simulation.dispose();
  });
}
