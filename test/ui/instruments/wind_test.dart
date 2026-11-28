// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/ui/instruments/wind.dart';

void main() {
  group('wind dial geometry', () {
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
