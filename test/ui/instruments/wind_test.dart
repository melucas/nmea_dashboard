// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/ui/instruments/wind.dart';

void main() {
  testWidgets('wind damping smooths display only and clears missing readings immediately', (
    tester,
  ) async {
    Future<void> show(
      WindInstrument input, {
      Duration response = const Duration(seconds: 2),
      bool enabled = true,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TickerMode(
              enabled: enabled,
              child: DampedWindInstrument(instrument: input, response: response),
            ),
          ),
        ),
      );
    }

    WindInstrument displayed() => tester.widget<WindInstrument>(find.byType(WindInstrument));
    await show(WindInstrument(apparentSpeed: 10, apparentAngle: 179));
    expect(displayed().apparentSpeed, 10);
    final input = WindInstrument(
      apparentSpeed: 20,
      apparentAngle: -179,
      cogAngle: 40,
      waypointAngle: 50,
    );
    await show(input);
    await tester.pump(const Duration(seconds: 1));
    expect(displayed().apparentSpeed, inExclusiveRange(10, 20));
    expect(displayed().apparentAngle!.abs(), greaterThan(179));
    expect(input.apparentSpeed, 20);
    expect(displayed().cogAngle, 40);
    expect(displayed().waypointAngle, 50);
    await show(WindInstrument());
    expect(displayed().apparentSpeed, isNull);
    expect(displayed().apparentAngle, isNull);
    await show(WindInstrument(apparentSpeed: 30));
    expect(displayed().apparentSpeed, 30);
    await show(WindInstrument(apparentSpeed: 40), response: Duration.zero);
    expect(displayed().apparentSpeed, 40);
    await show(WindInstrument(apparentSpeed: 50), enabled: false);
    expect(displayed().apparentSpeed, 50);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing calculated wind source resets its display without blending sources', (
    tester,
  ) async {
    Future<void> show(WindInstrument input) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DampedWindInstrument(instrument: input, response: const Duration(seconds: 2)),
          ),
        ),
      );
    }

    await show(WindInstrument(trueSpeed: 10, trueAngle: 20));
    await show(
      WindInstrument(
        trueSpeed: 30,
        trueAngle: 60,
        trueSpeedCalculated: true,
        trueAngleCalculated: true,
      ),
    );
    final displayed = tester.widget<WindInstrument>(find.byType(WindInstrument));
    expect(displayed.trueSpeed, 30);
    expect(displayed.trueAngle, 60);
    expect(displayed.trueSpeedCalculated, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  test('cross-track display converts correction direction into drift for each protocol', () {
    expect(crossTrackDisplayDrift(20, NetworkStandard.nmea0183), -20);
    expect(crossTrackDisplayDrift(-20, NetworkStandard.nmea0183), 20);
    expect(crossTrackDisplayDrift(20, NetworkStandard.nmea2000), 20);
    expect(crossTrackDisplayDrift(-20, NetworkStandard.nmea2000), -20);
    expect(crossTrackDisplayDrift(double.nan, NetworkStandard.nmea0183), isNull);
  });

  testWidgets('port fill paints red to the left and starboard fill green to the right', (
    tester,
  ) async {
    for (final value in [-25.0, 25.0]) {
      final data = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final painter = NavigationStatusBarPainter(
          value: value,
          fullScale: 50,
          rudder: true,
          colors: ColorScheme.fromSeed(seedColor: Colors.blue),
        );
        painter.paint(Canvas(recorder), const Size(200, 40));
        final picture = recorder.endRecording();
        final image = await picture.toImage(200, 40);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        picture.dispose();
        return bytes!;
      });
      Color pixel(int x) {
        final offset = (5 * 200 + x) * 4;
        return Color.fromARGB(
          data!.getUint8(offset + 3),
          data.getUint8(offset),
          data.getUint8(offset + 1),
          data.getUint8(offset + 2),
        );
      }

      expect(
        pixel(value < 0 ? 70 : 130).toARGB32(),
        (value < 0 ? Colors.red : Colors.green).toARGB32(),
      );
      expect(
        pixel(value < 0 ? 130 : 70).toARGB32(),
        isNot((value < 0 ? Colors.red : Colors.green).toARGB32()),
      );
    }
  });

  test('status bar length scales from the centre and clamps at the edges', () {
    final colors = ColorScheme.fromSeed(seedColor: Colors.blue);
    NavigationStatusBarPainter painter(double? value) =>
        NavigationStatusBarPainter(value: value, fullScale: 50, rudder: false, colors: colors);
    expect(painter(-25).fraction, -0.5);
    expect(painter(10).fraction, 0.2);
    expect(painter(100).fraction, 1);
    expect(painter(-100).fraction, -1);
    expect(painter(null).fraction, isNull);
  });

  testWidgets('rudder works without a waypoint and XTE requires active fresh navigation', (
    tester,
  ) async {
    Future<void> show(NavigationStatusBar bar) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SizedBox(height: 64, child: bar)),
        ),
      );
    }

    NavigationStatusBarPainter painted() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<NavigationStatusBarPainter>()
        .single;
    await show(const NavigationStatusBar(rudder: true, value: -10));
    expect(find.text('Rudder 10\u00b0 Port'), findsOneWidget);
    expect(painted().fraction, -0.2);
    await show(const NavigationStatusBar(rudder: true));
    expect(find.text('Rudder n/a'), findsOneWidget);
    expect(painted().fraction, isNull);
    await show(const NavigationStatusBar(rudder: false, value: 20));
    expect(find.text('XTE: no active waypoint'), findsOneWidget);
    expect(painted().fraction, isNull);
    await show(const NavigationStatusBar(rudder: false, value: 20, activeNavigation: true));
    expect(find.text('XTE 20.0 m Starboard'), findsOneWidget);
    expect(painted().fraction, 0.4);
    await show(const NavigationStatusBar(rudder: false, activeNavigation: true));
    expect(find.text('XTE n/a'), findsOneWidget);
    expect(painted().fraction, isNull);
    expect(tester.takeException(), isNull);
  });

  group('wind dial geometry', () {
    test('relative navigation angles wrap and require valid true heading', () {
      expect(windRelativeBearing(5, 355), 10);
      expect(windRelativeBearing(355, 5), -10);
      expect(windRelativeBearing(0, 0), 0);
      expect(windRelativeBearing(180, 0), -180);
      expect(windRelativeBearing(45, null), isNull);
      expect(windRelativeBearing(double.nan, 0), isNull);
      expect(windRelativeBearing(45, double.infinity), isNull);
    });

    test('maps bow, starboard, stern and port without reversing sides', () {
      const center = Offset(100, 100);
      for (final (angle, expected) in [
        (0.0, const Offset(100, 50)),
        (90.0, const Offset(150, 100)),
        (180.0, const Offset(100, 150)),
        (-90.0, const Offset(50, 100)),
        (270.0, const Offset(50, 100)),
        (360.0, const Offset(100, 50)),
      ]) {
        final position = windDialPosition(center, 50, angle);
        expect(position.dx, closeTo(expected.dx, 0.0001));
        expect(position.dy, closeTo(expected.dy, 0.0001));
      }
    });
  });

  group('WindInstrument', () {
    Future<void> pumpInstrument(WidgetTester tester, WindInstrument instrument) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: instrument)));
    }

    testWidgets('formats live wind in knots and preserves port and starboard', (tester) async {
      await pumpInstrument(
        tester,
        WindInstrument(apparentSpeed: 10, apparentAngle: -45, trueSpeed: 5, trueAngle: 90),
      );
      expect(find.text('19.4'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.*angle 45° P.*')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.*angle 90° S.*')), findsOneWidget);
      expect(find.text('9.7'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('navigation overlays retain both coincident marker labels and wind pointers', (
      tester,
    ) async {
      await pumpInstrument(
        tester,
        WindInstrument(apparentAngle: 0, trueAngle: 0, cogAngle: 0, waypointAngle: 0),
      );
      final overlay = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<NavigationMarkersPainter>()
          .single;
      expect(overlay.cogAngle, 0);
      expect(overlay.waypointAngle, 0);
      expect(
        overlay.shouldRepaint(NavigationMarkersPainter(cogAngle: 10, waypointAngle: 0)),
        isTrue,
      );
      expect(find.bySemanticsLabel(RegExp('.*COG marker 0.*Waypoint marker 0.*')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await pumpInstrument(tester, WindInstrument());
      expect(
        tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .where((w) => w.painter is NavigationMarkersPainter),
        isEmpty,
      );
    });

    testWidgets('uses calculator icons instead of CALC text for true-wind speed and angle', (
      tester,
    ) async {
      await pumpInstrument(
        tester,
        WindInstrument(
          apparentSpeed: 10,
          trueSpeed: 5,
          showTrueSpeed: true,
          trueSpeedCalculated: true,
        ),
      );
      expect(find.text('TRUE WIND'), findsOneWidget);
      expect(find.byTooltip('Calculated true wind speed'), findsOneWidget);
      final icon = tester.getRect(find.byIcon(Icons.calculate_outlined));
      final units = tester.getRect(find.text('kt'));
      expect(icon.center.dy, closeTo(units.center.dy, 1));
      expect(icon.left, greaterThanOrEqualTo(units.right));
      expect(icon.top, greaterThan(tester.getRect(find.text('9.7')).bottom));
      expect(find.textContaining('CALC'), findsNothing);
      await pumpInstrument(
        tester,
        WindInstrument(apparentSpeed: 10, trueSpeed: 5, trueAngleCalculated: true),
      );
      expect(find.byTooltip('Calculated true wind angle'), findsOneWidget);
      expect(
        tester.getCenter(find.byIcon(Icons.calculate_outlined)).dy,
        closeTo(tester.getCenter(find.text('kt')).dy, 1),
      );
      expect(find.byTooltip('Calculated true wind speed'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('distinguishes zero wind from missing wind', (tester) async {
      await pumpInstrument(tester, WindInstrument(apparentSpeed: 0, apparentAngle: 0));
      expect(find.text('0.0'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.*angle 0°.*')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.*True wind speed -- kt.*')), findsOneWidget);
      expect(find.text('TRUE WIND'), findsNothing);
      await pumpInstrument(tester, WindInstrument());
      expect(find.text('--'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.*angle --.*')), findsOneWidget);
      final painters = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((widget) => widget.painter)
          .whereType<WindPointersPainter>();
      expect(painters.single.apparentAngle, isNull);
      expect(painters.single.trueAngle, isNull);
    });

    testWidgets('supports a supplied speed formatter and angle wraparound', (tester) async {
      await pumpInstrument(
        tester,
        WindInstrument(
          apparentSpeed: 10,
          apparentAngle: 315,
          trueAngle: -270,
          speedFormatter: formattersFor(Dimension.speed)['metersPerSec'],
        ),
      );
      expect(find.text('10.0'), findsOneWidget);
      expect(find.text('m/s'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.*angle 45° P.*')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.*angle 90° S.*')), findsOneWidget);
    });

    testWidgets('treats nonfinite data as unavailable', (tester) async {
      await pumpInstrument(
        tester,
        WindInstrument(
          apparentSpeed: double.nan,
          apparentAngle: double.infinity,
          trueAngle: double.nan,
        ),
      );
      expect(find.text('--'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.*angle --.*')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fits compact dual-panel and full landscape constraints', (tester) async {
      for (final size in [const Size(340, 280), const Size(1024, 540), const Size(280, 400)]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: size.width,
                  height: size.height,
                  child: WindInstrument(
                    apparentSpeed: 10,
                    apparentAngle: 30,
                    trueSpeed: 8,
                    trueAngle: -60,
                  ),
                ),
              ),
            ),
          ),
        );
        final face = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .where((widget) => widget.painter is WindPointersPainter)
            .single;
        final actual = tester.getSize(find.byWidget(face));
        expect(actual.width, actual.height);
        expect(actual.width, lessThanOrEqualTo(size.shortestSide));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('selects true speed without changing pointers or falling back to AWS', (
      tester,
    ) async {
      for (final speed in [5.0, null]) {
        await pumpInstrument(
          tester,
          WindInstrument(
            apparentSpeed: 10,
            trueSpeed: speed,
            apparentAngle: -45,
            trueAngle: -60,
            showTrueSpeed: true,
          ),
        );
        expect(find.text('TRUE WIND'), findsOneWidget);
        expect(find.text(speed == null ? '--' : '9.7'), findsOneWidget);
        expect(find.text('19.4'), findsNothing);
        final pointer = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((widget) => widget.painter)
            .whereType<WindPointersPainter>()
            .single;
        expect(pointer.apparentAngle, -45);
        expect(pointer.trueAngle, -60);
      }
    });

    testWidgets('does not consume the parent page swipe', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PageView(
              children: [
                WindInstrument(apparentAngle: 30),
                const Center(child: Text('Next page')),
              ],
            ),
          ),
        ),
      );
      await tester.drag(find.byType(WindInstrument), const Offset(-700, 0));
      await tester.pumpAndSettle();
      expect(find.text('Next page').hitTestable(), findsOneWidget);
    });
  });
}
